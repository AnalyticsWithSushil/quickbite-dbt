"""
Demo: designing a DAG so backfilling historical data is safe.

Key choices that make backfills safe here:

  1. catchup=True + a real start_date -- so `airflow dags backfill` (or a
     scheduler catchup) actually has a defined range of logical dates to
     fill in, instead of silently skipping to "now" (contrast with
     quickbite_dbt_daily.py, which deliberately sets catchup=False because it
     only ever wants "latest").
  2. The task is parameterized by {{ ds }} (the logical date), never by
     "today"/datetime.now() -- so a backfill run for 2026-01-05 processes
     2026-01-05's partition even if it physically executes today.
  3. The write is partition-scoped (DELETE+INSERT / MERGE keyed on the
     partition date), so re-running the same logical date is idempotent
     and concurrent/out-of-order backfill runs for *different* dates can't
     clobber each other.
  4. max_active_runs caps how many backfill runs hit the warehouse at once.
  5. depends_on_past=True is what you'd flip on if a day's output truly
     depends on the prior day's (e.g. cumulative/SCD tables) so backfills
     execute strictly in date order instead of in parallel.

Note: an ad-hoc "manual" trigger with no logical date supplied will fail
with "'ds' is undefined" -- this is intentional, not a bug. A
date-partitioned pipeline should refuse to run ambiguously rather than
silently default {{ ds }} to "today" and overwrite the wrong partition.
To run this DAG ad-hoc for a specific day, trigger it with an explicit
logical date (e.g. `airflow dags trigger demo_6_safe_backfill -e
2026-01-05` in Airflow 2, or set the logical date via the UI's trigger
dialog / `airflow dags backfill` in Airflow 3), not a bare manual trigger.

CAUTION: because catchup=True + start_date=2026-01-01, *unpausing* this
DAG makes the scheduler immediately create one DagRun per day from
2026-01-01 to today -- that's ~250+ runs. That's the backfill mechanism
working as designed, not a malfunction, but keep this DAG paused unless
you actually intend to run that full backfill.
"""
from datetime import datetime, timedelta

from airflow import DAG
from airflow.providers.standard.operators.bash import BashOperator

default_args = {
    "owner": "insightstack",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
    "depends_on_past": False,  # set True if a day's output depends on the prior day's
}

with DAG(
    dag_id="demo_6_safe_backfill",
    description="Shows the DAG-design choices that make backfilling historical data safe",
    start_date=datetime(2026, 1, 1),
    schedule="0 3 * * *",
    catchup=True,  # backfills are expected/allowed for this DAG
    max_active_runs=3,  # cap concurrent backfill runs hitting the warehouse
    default_args=default_args,
    tags=["demo", "concept:backfill"],
) as dag:
    # {{ ds }} is the logical date (YYYY-MM-DD) of *this* run, not "today" --
    # this is what makes the task correct whether it runs on schedule or
    # as part of a backfill for a date months in the past
    rebuild_partition = BashOperator(
        task_id="rebuild_partition_for_logical_date",
        bash_command=(
            "echo 'DELETE FROM fct_orders WHERE order_date = {{ ds }}; "
            "INSERT INTO fct_orders SELECT * FROM staging_orders "
            "WHERE order_date = {{ ds }};'"
        ),
    )
