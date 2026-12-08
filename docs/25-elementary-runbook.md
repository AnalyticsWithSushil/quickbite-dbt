# Elementary Runbook

This runbook documents what to do **after Elementary is installed** in this repo: how to run it, where the models land, what artifacts/tables to expect, how to work with anomaly tests, how to send alerts to Slack, and how to handle the current dbt v2 warning.

---

## Current repo posture

This project keeps **Elementary as the only observability package**.

Current setup:
- package declared in `dbt/packages.yml`
- lockfile recorded in `dbt/package-lock.yml`
- project schema routing configured in `dbt/dbt_project.yml`
- Elementary models routed to a dedicated `*_ELEMENTARY` schema per environment

Do **not** add a second overlapping observability package such as `dbt_observability` unless you are explicitly replacing Elementary.

---

## CI and preprod package posture

This repo uses a narrower package set in CI and preprod deployment workflows.

Why:
- installing the Elementary package activates package-owned on-run hooks
- those hooks are useful in stable observability contexts, but noisy or fragile in CI and non-prod deploy validation
- CI and preprod should validate project-owned dbt logic first

Current operating pattern:
- **prod** uses the full `packages.yml` including `elementary`
- **CI / preprod workflows** use `packages-ci.yml`, which excludes `elementary`

That means:
- no Elementary package hooks during CI or preprod CD
- no package-owned observability models during CI or preprod CD
- production observability remains enabled where it is actually needed

If you change package versions, keep `packages.yml` and `packages-ci.yml` intentionally aligned for the shared packages.

---

## Where Elementary lands

Elementary does **not** share schemas with marts, staging, or utilities.

With `models.elementary.+schema: elementary` and the project's `generate_schema_name.sql` macro, the package resolves to:

| Environment | Target | Elementary schema |
|---|---|---|
| Dev | non-prod local targets | `DEV_<DBT_USER>_ELEMENTARY` |
| CI / Stage | `stage` | `CI_<GITHUB_RUN_ID>_ELEMENTARY` |
| Preprod | `preprod` | `PREPROD_ELEMENTARY` |
| Prod | `prod` | `ELEMENTARY` |
| Prod candidate / WAP | `prod` with `var('wap_stage') = 'candidate'` | `ELEMENTARY_CANDIDATE` |

Keep this extra schema in every environment.

Why:
- keeps metadata and alerting tables out of business schemas
- makes grants cleaner
- makes CI cleanup safer
- makes it obvious which relations are package-owned

---

## What to run after installing Elementary

After changing `packages.yml`:

```bash
cd dbt
dbt deps
dbt parse --show-all-deprecations
```

That confirms:
- the package resolves and installs
- the lockfile is updated
- the project still parses with the package included
- any package-side dbt v2 warnings are visible immediately

If `dbt parse` passes, the next step is to decide whether you are:
1. just installing the package for future use
2. building Elementary metadata models now
3. enabling anomaly tests and alerting workflows

---

## How to build Elementary models

For a first build in a dev environment, run only the package models:

```bash
cd dbt
dbt build --select elementary
```

That is the cleanest way to materialize the package-owned metadata models without rebuilding the whole project.

If you want to rebuild only the observability layer after a package upgrade or config change:

```bash
cd dbt
dbt build --select elementary+
```

Use the wider selector only when you intentionally want any downstream package dependencies included.

---

## What to expect after a successful Elementary build

After `dbt build --select elementary`, expect relations in the environment-specific `*_ELEMENTARY` schema.

Typical categories include:
- dbt model metadata tables
- dbt test metadata tables
- dbt source metadata tables
- run result / invocation models
- alert-facing models/views
- package helper relations used to deduplicate and hash artifacts

Examples seen in this repo/runtime:
- `dbt_models`
- `dbt_artifacts_hashes`
- `model_run_results`
- `alerts_dbt_models`
- `alerts_dbt_tests`
- `alerts_dbt_source_freshness`
- `alerts_anomaly_detection`

Do not treat these as business marts. They are observability relations.

---

## What to do after the first successful run

After the first successful Elementary build, do this in order:

1. **Confirm the schema**
   - verify the package landed in the expected environment-specific `*_ELEMENTARY` schema
   - do not move the package into `utilities`, `marts`, or `staging`

2. **Confirm grants / visibility**
   - make sure the role used for observability queries can read the Elementary schema
   - do not automatically grant broad analyst access unless you want package metadata visible to analysts

3. **Decide how the team will use it**
   - metadata exploration only
   - anomaly tests + alerting
   - CI/CD monitoring and run forensics

4. **Keep CI conservative**
   - anomaly tests should stay excluded from CI unless you explicitly want historical-baseline checks in CI

5. **Document the operational path**
   - link this runbook from README / integration docs
   - make sure future contributors know Elementary is the single observability package in the repo

---

## Anomaly-test workflow in this repo

Elementary anomaly tests are useful, but they are not a great default for every environment.

Current repo guidance:
- use Elementary anomaly tests where historical volume or freshness baselines are meaningful
- avoid relying on them in tiny CI datasets or throwaway CI schemas
- keep CI builds conservative with exclusions like:

```bash
cd dbt
dbt build --exclude "tag:elementary-tests"
```

Why:
- anomaly tests need historical context
- CI schemas are ephemeral
- small demo or synthetic datasets produce noisy signals

Use anomaly tests primarily in stable dev, preprod, or prod-like environments where history exists.

---

## Slack alert flow

### Recommended rollout order

Use this rollout sequence:

1. **simple single-channel Slack alert flow**
2. **split-channel flow** if alert noise becomes real
3. keep the **same post-run query/aggregation design** underneath both

This repo should start simple and only split routing after the signal is proven.

### Single-channel Slack alert flow

Start with one Slack channel such as:

```text
#data-alerts
```

Use the Elementary alert relations as inputs:
- `alerts_dbt_models`
- `alerts_dbt_tests`
- `alerts_dbt_source_freshness`
- `alerts_anomaly_detection`

Do **not** dump raw rows directly to Slack. Send one summarized message per run with:
- environment
- run/invocation identifier
- counts by alert type
- top offending models/tests/sources/anomalies

Recommended first version:
- include model, test, and source freshness alerts immediately
- include anomaly alerts only after thresholds are tuned in a stable environment

### Split-channel Slack flow

If the single channel becomes noisy, split it like this:

```text
#data-alerts
```
for:
- `alerts_dbt_models`
- `alerts_dbt_tests`
- `alerts_dbt_source_freshness`

and

```text
#data-anomalies
```
for:
- `alerts_anomaly_detection`

Why this split works:
- model/test/freshness failures are operational and usually urgent
- anomaly alerts are useful, but often need tuning and have a different noise profile

### Slack message design

Each post-run Slack summary should include:
- target environment
- dbt invocation id or job run id
- total counts per alert category
- top few affected nodes
- optional link to the dbt job run if available in orchestration

Prefer one concise summary over multiple noisy messages.

---

## dbt job step design after each run

The core design should stay the same whether you use one Slack channel or two.

### Recommended flow

For deployed environments, use this sequence:

1. run the normal dbt project build/test steps
2. run Elementary models
3. query the alert relations in the environment-specific `*_ELEMENTARY` schema
4. aggregate non-empty results
5. send Slack only when there is something to report

Conceptually:

```text
dbt build
→ dbt build --select elementary
→ query Elementary alert relations
→ summarize results
→ post to Slack
```

### Why the Slack step comes last

The alert-facing relations are populated by the Elementary build. Querying them before `dbt build --select elementary` means you will alert on stale or incomplete metadata.

### Minimal alert query pattern

A good first query is an aggregate count by alert type:

```sql
select 'models' as alert_type, count(*) as alert_count from <ELEMENTARY_SCHEMA>.alerts_dbt_models
union all
select 'tests', count(*) from <ELEMENTARY_SCHEMA>.alerts_dbt_tests
union all
select 'source_freshness', count(*) from <ELEMENTARY_SCHEMA>.alerts_dbt_source_freshness
union all
select 'anomalies', count(*) from <ELEMENTARY_SCHEMA>.alerts_anomaly_detection
```

Then add a second query for a few sample rows so Slack shows useful context instead of just counts.

### Environment guidance

Recommended alerting posture by environment:
- **dev**: no Slack by default; inspect relations manually
- **CI / stage**: usually no Slack unless you explicitly want CI notifications
- **preprod**: useful for validating the alert format and channel routing
- **prod**: full alert flow belongs here

### Recommended production pattern

For production, the default pattern should be:

```text
1. dbt build
2. dbt build --select elementary
3. query ELEMENTARY alert relations
4. send one Slack summary to #data-alerts
5. later split anomaly alerts to #data-anomalies if needed
```

---

## Slack / alerting posture

This repo already documents a Slack pattern for Elementary-style alerting.

Expected posture:
- deploy alerts and data-quality alerts can be kept separate
- use a webhook secret, not a hard-coded URL
- do not document secrets in repo files
- treat the Elementary alert relations as the source of truth for post-run Slack notifications

If you later add full Elementary alerting config, keep it outside business-model docs and near orchestration/integration docs.

---

## Current dbt v2 warning and how to treat it

At the moment, `dbt parse --show-all-deprecations` surfaces a package-side warning from Elementary on dbt v2 preview:

```text
UnusedConfigKey (dbt1060): While parsing config: Ignored unexpected key "meta".
YAML path: meta.
--> dbt_packages/elementary/models/run_results.yml:139:5
```

Interpretation:
- this warning comes from the installed package under `dbt_packages/`
- it is not caused by project-owned models or YAML
- it currently does not block parsing or the Elementary build

What to do:
- keep the package installed
- do not edit files inside `dbt_packages/`
- watch for a newer Elementary release that resolves the warning
- upgrade the package rather than patching vendored files locally

What **not** to do:
- do not “fix” this by editing `dbt_packages/elementary/...`
- do not add a second observability package to work around it
- do not move Elementary into business schemas

---

## Upgrade / maintenance process

When revisiting Elementary later:

1. update the version range in `dbt/packages.yml`
2. run:

```bash
cd dbt
dbt deps
dbt parse --show-all-deprecations
```

3. if parse is clean enough to proceed, build the package models:

```bash
cd dbt
dbt build --select elementary
```

4. review whether any docs or alerting config need updates
5. if Slack alerting is enabled, validate the post-run summary still matches the current Elementary relations

---

## Recommended team process

Use this as the default workflow:

### Installing or upgrading Elementary

```bash
cd dbt
dbt deps
dbt parse --show-all-deprecations
```

### Materializing the observability layer

```bash
cd dbt
dbt build --select elementary
```

### Running normal project builds without anomaly noise

```bash
cd dbt
dbt build --exclude "tag:elementary-tests"
```

### Sending post-run Slack alerts

```text
Run project build
→ run Elementary build
→ query alert relations in *_ELEMENTARY schema
→ aggregate results
→ send one Slack summary
```

### Investigating package issues

- check whether the warning/error is in project code or `dbt_packages/`
- if it is in `dbt_packages/`, treat it as upstream unless proven otherwise
- prefer package upgrades over local edits

---

## Decision record

For this repo, the decision is:
- **keep Elementary only**
- **keep one extra dedicated Elementary schema per environment**
- **start with a simple single-channel Slack alert flow**
- **split anomaly alerts into a separate channel only if noise justifies it**
- **do not add `flexanalytics/dbt_observability` alongside it**

That keeps the observability story simple and avoids overlapping metadata frameworks.

