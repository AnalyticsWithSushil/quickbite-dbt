# Airflow DAGs

This directory is version-controlled here and symlinked into `AIRFLOW_HOME/dags`
(`~/airflow/dags/`) on the local Airflow instance, so edits here are picked up
automatically by the scheduler/dag-processor without any manual sync step.

Airflow itself is installed in a dedicated virtualenv, not the system Python:

```
~/venvs/airflow_3.1.8/bin/airflow
```

To run any `airflow` CLI command:

```bash
export AIRFLOW_HOME=/home/insightstack/airflow
export PATH=/home/insightstack/venvs/airflow_3.1.8/bin:$PATH
airflow dags list
```

The UI runs at http://localhost:8080 (started via `airflow standalone`).

---

## quickbite_dbt_daily.py

**Purpose:** production pipeline — daily dbt build for this project's Snowflake warehouse.

| | |
|---|---|
| Schedule | `0 3 * * *` (daily at 03:00) |
| Catchup | `False` — always runs "latest," never backfills missed days |
| `max_active_runs` | 1 — never two builds against the warehouse concurrently |

**Tasks:**
1. `dbt_deps` — `dbt deps --profile quickbite_food_delivery --target dev` (installs `dbt_utils`, `dbt_expectations`, `audit_helper`, `elementary`)
2. `dbt_build` — `dbt build --fail-fast --profile quickbite_food_delivery --target dev` (runs + tests every model)

`dbt_deps >> dbt_build`. Also wires a `Dataset`-based producer/consumer relationship
between the two (`quickbite://dbt/packages` → `quickbite://events/build_complete`) in
addition to the plain task dependency, so other DAGs could react to
`DBT_WAREHOUSE_DATASET` being updated if needed later.

Credentials come from `~/.dbt/profiles.yml` (outside this repo, gitignored) via
`DBT_PROFILES_DIR`. **Known issue:** that file currently stores a plaintext
Snowflake password rather than pulling from an env var — worth rotating/moving
to env vars if that credential is sensitive.

---

## demo_1_schedule_vs_execution.py

**Concept:** the difference between a DAG's `logical_date` and when it actually executes.

Airflow schedules by *interval*, not clock time — a `schedule="0 3 * * *"` run
doesn't fire "for today at 3am"; it waits for the interval `[3am day N, 3am day
N+1)` to fully elapse, then runs with `logical_date` = 3am day N even though it
physically executes at 3am day N+1 (or later).

Single task `print_schedule_vs_execution` prints `logical_date`,
`data_interval_start/end`, `run_after`, and the actual wall-clock time, so you
can see the gap directly in the task log.

**Gotcha found during testing:** a manually-triggered run with no explicit
logical date has **no `logical_date` key in context at all** (not even
`None`) — `context["logical_date"]` raises `KeyError`. Fixed by using
`context.get("logical_date")` and handling the `None` case explicitly (prints
"no logical_date" instead of crashing). This is Airflow-3-specific behavior;
older Airflow always populated `logical_date` (defaulting to "now") on manual
triggers.

Schedule: `0 3 * * *`, `catchup=False`.

---

## demo_2_retries_and_failures.py

**Concept:** task failure handling — retries, retry callbacks, and trigger rules.

| Task | Behavior |
|---|---|
| `flaky_task` | Deterministically fails on attempts 1 and 2 (checks `try_number` in context), succeeds on attempt 3 |
| `always_notify` | `trigger_rule="all_done"` — runs regardless of whether `flaky_task` succeeded or failed upstream |

`default_args` sets `retries=2`, `retry_delay=30s`, plus `on_retry_callback` /
`on_failure_callback` hooks (just `print()` here — this is where you'd wire
Slack/PagerDuty in a real pipeline).

Schedule: `None` (manual-trigger only). Tested — both tasks reach `success`.

---

## demo_3_taskgroup_vs_subdag.py

**Concept:** `TaskGroup` as the modern replacement for the deprecated/removed `SubDagOperator`.

A `TaskGroup` is purely a **UI grouping** — every task inside it is still a
normal task in the same DAG and DagRun, run by the same scheduler/executor.
Old-style SubDAGs got their own nested DagRun and were prone to deadlocking
the scheduler (the parent task held a worker slot waiting on the subdag's own
scheduling cycle).

**Structure:**
- `TaskGroup("extract_and_load")` containing 3 parallel extract→load pairs (customers, orders, deliveries)
- `build_marts` runs after the whole group completes

Schedule: `None` (manual-trigger only). Tested — all 7 tasks reach `success`.
Expand the group in the Graph view to see the grouped tasks.

---

## demo_4_dbt_trigger_considerations.py

**Concept:** what a DAG needs to account for when triggering dbt, spelled out explicitly
(mirrors `quickbite_dbt_daily.py`, but split by layer with comments on each concern).

| Concern | How it's handled here |
|---|---|
| Environment isolation | Explicit `DBT_PROFILES_DIR`, `PATH`, `--target` |
| Deps freshness | `dbt deps` always runs before `build` |
| Idempotency | DAG can't fix a non-idempotent model, but avoids concurrent builds (`max_active_runs=1`) that could fight the model |
| Failure granularity | Split into `dbt_build_staging` → `dbt_build_intermediate` → `dbt_build_marts` instead of one giant `dbt build`, so a failure is scoped to a layer |
| Concurrency/warehouse load | `max_active_runs=1` + `threads` set in `profiles.yml` |
| Secrets | Pulled from `DBT_PROFILES_DIR`'s `profiles.yml`, never hardcoded here |

Schedule: `None` (manual-trigger only). Tested — real `dbt deps` +
layered `dbt build` against Snowflake, all 4 tasks succeeded.

---

## demo_5_sensor_risk.py

**Concept:** what a Sensor is for, and the risk of using too many.

A Sensor polls for a condition before letting downstream tasks proceed. In
default `mode="poke"`, it **holds a worker slot for the entire wait** —
dozens of slow sensors can starve the worker pool and stall unrelated tasks
across the whole Airflow instance. `mode="reschedule"` releases the slot
between pokes instead.

| Task | Mode |
|---|---|
| `wait_poke_mode` | `poke` — occupies a worker slot the whole time |
| `wait_reschedule_mode` | `reschedule` — releases the slot between checks |

Both check for `/tmp/demo_sensor_marker` (`touch` it to let them pass), and
both use `soft_fail=True` + a 60s timeout so a missing marker file results in
`skipped`, not `failed`. Tested — both correctly `skipped` after timing out
with no marker file present.

Schedule: `None` (manual-trigger only).

---

## demo_6_safe_backfill.py

**Concept:** designing a DAG so backfilling historical data is safe.

| Choice | Why |
|---|---|
| `catchup=True` + `start_date=2026-01-01` | So a backfill actually has a defined range of logical dates to fill, instead of silently skipping to "now" |
| `{{ ds }}` (logical date), never `datetime.now()` | A backfill run for `2026-01-05` must process `2026-01-05`'s partition even if it physically executes today |
| Partition-scoped `DELETE`+`INSERT` | Idempotent re-runs; concurrent/out-of-order backfill runs for different dates can't clobber each other |
| `max_active_runs=3` | Caps concurrent backfill runs hitting the warehouse |
| `depends_on_past` (currently `False`) | Flip to `True` if a day's output truly depends on the prior day's (e.g. cumulative/SCD tables), forcing strict date order |

**⚠️ CAUTION — confirmed by testing:** because this DAG has `catchup=True`
and `start_date=2026-01-01`, **unpausing it makes the scheduler immediately
create one DagRun per day from 2026-01-01 to today** (~250+ runs on this
project). That's the backfill mechanism working exactly as designed, not a
bug — but keep this DAG **paused** unless you actually intend to run that
full backfill. (It was left paused after testing for this reason.)

**Also confirmed:** an ad-hoc manual trigger with no logical date fails with
`'ds' is undefined`. This is intentional, not a bug — a date-partitioned
pipeline should refuse to run ambiguously rather than silently default
`{{ ds }}` to "today" and overwrite the wrong partition. To run this DAG for
a specific day, trigger it with an explicit logical date (via the UI's
trigger dialog, or `airflow dags backfill` for a range) rather than a bare
manual trigger.

Schedule: `0 3 * * *`.

---

## Quick reference: running/testing a DAG

```bash
export AIRFLOW_HOME=/home/insightstack/airflow
export PATH=/home/insightstack/venvs/airflow_3.1.8/bin:$PATH

airflow dags unpause <dag_id>          # required before a trigger will actually run (new DAGs are paused by default)
airflow dags trigger <dag_id>
airflow dags list-runs <dag_id> -o plain
airflow tasks states-for-dag-run <dag_id> <run_id> -o plain
```
