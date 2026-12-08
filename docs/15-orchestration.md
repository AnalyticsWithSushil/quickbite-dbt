# Deliverable 15: Orchestration

Comparing Airflow, dbt platform, and Snowflake Tasks - with a recommendation and full implementation.

---

## Tool Comparison

### Apache Airflow

**Strengths:**
- Extremely flexible - any DAG shape, any operator
- Python-native: conditionals, dynamic task generation, external API calls
- Huge ecosystem: S3, Kubernetes, Slack, Fivetran operators
- Self-hosted: full control over scheduling, secrets, compute

**Weaknesses:**
- High operational overhead: workers, scheduler, webserver, metadata DB all need management
- Python expertise required to write DAGs
- dbt integration is decent (DbtCloudRunJobOperator or Cosmos) but not native
- Overkill for teams whose primary workload is dbt

**Best fit for:** Large data teams (10+ engineers), complex multi-system pipelines, organizations with existing Airflow investment.

---

### Snowflake Tasks

**Strengths:**
- Native Snowflake: zero additional infrastructure
- Serverless execution on Snowflake compute
- Works well for SQL-only pipelines

**Weaknesses:**
- No dbt integration (can call stored procedures, not dbt models)
- Limited observability (no lineage, no test results)
- Task DAGs limited to simple chains, no complex fanout/merge
- Debugging failed tasks is painful (no rich logs)

**Best fit for:** Post-dbt steps that are pure SQL (e.g., table grants, materialized view refresh). Not a dbt orchestrator.

---

### dbt platform Jobs

**Strengths:**
- Native dbt integration: no extra tooling
- Built-in observability: model timing, test results, lineage
- Slim CI support built-in (deferred execution)
- Multi-environment support (dev, stage, preprod, prod) with separate credentials
- Job dependencies via `dbt build --select` selectors
- Webhooks for downstream notifications

**Weaknesses:**
- SaaS dependency (not self-hosted)
- Cost scales with users and jobs
- Less flexible than Airflow for cross-system dependencies
- No Python operators (dbt SQL only)

**Best fit for:** Teams whose primary workload is dbt. The right tool when dbt platform is already in the stack.

---

## Recommendation: dbt platform Jobs

**Reasoning:** 95% of the platform's scheduled work is dbt. The remaining 5% (Fivetran sync triggers, Slack alerts) can be handled via webhooks and GitHub Actions. The operational overhead of Airflow is not justified by the complexity of the workload.

**If this platform grew to include:** ML feature pipelines, real-time Kafka consumers, or complex multi-system ETL - re-evaluate Airflow (via Astronomer managed) or Prefect.

---

## Recommended environment model

- **Dev**: manual developer work in `DEV_DB`
- **Stage**: automated PR / Slim CI execution in `STAGE_DB`
- **Preprod / UAT**: merged-code validation and business sign-off in `PREPROD_DB`
- **Prod**: live serving layer in `PROD_DB`

In this repo specifically:
- GitHub Actions `ci.yml` runs against target `stage`
- GitHub Actions `cd.yml` deploys to `preprod` first, then to `prod`
- Production state artifacts are published from prod and consumed by Slim CI for deferral

---

## dbt platform Job Definitions

### Job 1: Source Freshness Check

```yaml
# dbt platform Job: "00 - Source Freshness Check"
# Schedule: 0 */3 * * *  (every 3 hours)
# Environment: preprod

steps:
  - dbt source freshness

notifications:
  on_failure:
    - channel: slack
      webhook_url: "{{ env('SLACK_DATA_ALERTS_WEBHOOK') }}"
      message: "🚨 Source freshness check FAILED - data may be stale!"
```

---

### Job 2: Preprod Build

```yaml
# dbt platform Job: "01 - Preprod Build"
# Schedule: 30 5 * * *
# Trigger: after Job 1 succeeds
# Environment: preprod

steps:
  - dbt build --select staging --exclude "tag:elementary-tests"
```

---

### Job 3: Production Publish

```yaml
# dbt platform Job: "02 - Production Publish"
# Trigger: manual approval after preprod sign-off
# Environment: production

steps:
  - dbt build --select marts --exclude "tag:elementary-tests"
```

---

## Notes on GitHub Actions vs dbt platform

This repository currently standardizes on GitHub Actions for CI/CD:

- `ci.yml` validates parse, compile, source freshness, and build execution in `STAGE_DB`
- `cd.yml` deploys merged code to `PREPROD_DB` and then promotes approved code to `PROD_DB`
- `docs_publish.yml` generates dbt v2 docs artifacts

If you later move more orchestration into dbt platform, keep the same environment model rather than reintroducing ambiguous `staging`/`ci` naming.


## CI/CD troubleshooting notes from this repo

These are repo-specific fixes that resolved real GitHub Actions deployment failures and are worth reusing if the same symptoms come back.

### 1. `fct_revenue.city_tier` accepted-values failure

**Symptom**
- CI / preprod failed on `accepted_values_fct_revenue_city_tier__tier_1__tier_2__tier_3`
- `fct_revenue.city_tier` contained `1` / `2` instead of `tier_1` / `tier_2`

**What fixed it**
- normalize `city_tier` defensively in `dbt/models/marts/finance/fct_revenue.sql`
- keep the mart output aligned to the staged city mapping even if upstream historical rows are inconsistent

**Pattern to reuse**
- if a dimension-like descriptive field has strict accepted values, normalize it in the final published mart when the cost is low and the business vocabulary is stable
- do not loosen the accepted-values test unless the business meaning actually changed

### 2. `fct_revenue` full refresh timing out under microbatch

**Symptom**
- `dbt build --select fct_revenue --full-refresh` exceeded the GitHub Actions timeout
- daily microbatching caused too many historical batches

**What fixed it**
- removed `full_refresh = false` from the model config so a real full refresh could happen
- changed microbatch settings in `dbt/models/marts/finance/fct_revenue.sql` to:

```jinja
incremental_strategy = 'microbatch'
event_time           = 'ordered_at'
begin                = '2020-01-01'
batch_size           = 'year'
lookback             = 1
```

**What did not work**
- `batch_size = 'day'` was too slow for historical refresh
- `batch_size = 'month'` was better, but still too slow once the full history window was included
- `begin = '2024-01-01'` incorrectly excluded all source data because the demo dataset ends in 2023

**Pattern to reuse**
- when a full-refreshing microbatch model is slow, reduce the number of batches before increasing warehouse size
- always verify `begin` against the actual source date range
- for this repo's historical order demo data, yearly batches are the practical default

### 3. `assert_fct_revenue_net_revenue_consistent` failures after rebuild

**Symptom**
- net revenue consistency test failed by exactly `±1` rupee on many rows

**Root cause**
- `fct_revenue` is contract-enforced
- schema YAML declared financial columns as bare `number`, which on Snowflake allowed integer-style coercion during storage
- that created rounding drift between stored values and test arithmetic

**What fixed it**
- calculate `net_revenue` from casted operands in SQL:

```sql
cast(o.total_amount as number(38, 6))
- cast(o.promo_discount_amount as number(38, 6)) as net_revenue
```

- align the contract in `dbt/models/marts/finance/schema.yml` to explicit Snowflake numeric types:

```yaml
number(38, 6)
number(38, 0)
```

**Pattern to reuse**
- for contract-enforced Snowflake marts, never leave finance columns as plain `number`
- declare explicit precision/scale in YAML to match the SQL projection

### 4. Preprod / prod deploys failing with `No active warehouse selected in the current session`

**Symptom**
- seeds or tests failed in CD with Snowflake error `000606 (57P03)`

**What we verified**
- `dbt/ci/profiles.yml` already specified warehouses for `preprod` and `prod`
- the failure was therefore not caused by missing dbt config in the repo

**Likely cause**
- the target user + role could not activate the configured warehouse
- in practice, this means checking access for:
  - `SNOWFLAKE_STG_USER` / `QUICKBITE_STG_WH`
  - `SNOWFLAKE_PROD_USER` / `QUICKBITE_PROD_WH`
  - role `QUICKBITE_DBT_ROLE`

**Pattern to reuse**
- when dbt says `No active warehouse selected` but the profile already contains a warehouse, debug Snowflake grants first, not model SQL
- add `dbt debug --profiles-dir ci/ --target <env>` as a preflight step if warehouse access problems recur
**Keep handy:** the exact Snowflake service-user / warehouse bootstrap commands used to resolve these repo-specific CD warehouse-access failures are documented in `docs/21-rbac-runbook.md` under **Snowflake bootstrap checklist for CI / preprod / prod service users**.



### 5. CD deploys looked stuck after the last visible test line

**Symptom**
- preprod/prod Actions logs appeared to hang after the final `Passed ... test ...` lines

**What fixed it**
- removed `--write-catalog` and `--write-index` from deploy build steps in `.github/workflows/cd.yml`
- added explicit progress markers around the prod WAP publish step so logs show transitions between:
  - candidate audit complete
  - schema publish complete
  - artifact upload

**Pattern to reuse**
- keep deploy jobs deploy-focused
- generate docs/search artifacts in a separate workflow rather than inside deployment builds
- add explicit `echo` marker steps around quiet long-running workflow boundaries

### 6. Manual prod dispatch was skipped even when launched from `main`

**Symptom**
- `deploy-prod` showed `This job was skipped` on a manual prod run from `main`

**Root cause**
- `deploy-prod` had `needs: deploy-preprod`
- but on a manual `environment=prod` dispatch, `deploy-preprod` is intentionally skipped
- GitHub Actions therefore skipped `deploy-prod` because its dependency was skipped

**What fixed it**
- removed `needs: deploy-preprod` from the prod job in `.github/workflows/cd.yml`

**Pattern to reuse**
- do not make a manual prod promotion depend on a sibling job that is intentionally skipped in prod-only runs
- keep the prod `if:` guard, but avoid incompatible job dependency graphs

### Current recommended operational posture

For this repo specifically:
- CI uses stage + slim CI when production-state artifacts are available
- preprod deploy is build-focused and does not generate docs artifacts
- prod deploy uses WAP:
  1. write candidate
  2. audit candidate
  3. publish candidate via schema swap
- `fct_revenue` historical refreshes should keep yearly microbatching unless the underlying data volume changes materially


---

## Snowflake Task Example (post-dbt grants)

```sql
-- Snowflake Task: grant SELECT to BI role after dbt build completes
-- Called as an on-run-end hook, not a standalone orchestration tool

CREATE TASK grant_bi_access_task
    WAREHOUSE = QUICKBITE_ANALYTICS_WH
    SCHEDULE = 'USING CRON 0 7 * * * Asia/Kolkata'
AS
    CALL grant_bi_role_to_marts();

-- This is a legitimate use of Snowflake Tasks: a post-build SQL step.
-- It is NOT used to orchestrate dbt model execution.
```

---

## Monitoring & Alerting

```yaml
# dbt platform notifications (configured in dbt platform UI)
notifications:
  on_run_failure:
    - type: slack
      channel: "#data-alerts"
  on_run_cancellation:
    - type: email
      email: data-team@quickbite.com

# Elementary Slack integration (configured in elementary.yml)
elementary:
  slack:
    notification_webhook: "{{ env('ELEMENTARY_SLACK_WEBHOOK') }}"
    channel_name: "#data-quality-alerts"
    send_test_results: true
    send_anomaly_alerts: true
```

Elementary follows the same schema-routing strategy as the rest of the project, but it always lands in an environment-specific `*_ELEMENTARY` schema (`DEV_<user>_ELEMENTARY`, `CI_<run_id>_ELEMENTARY`, `PREPROD_ELEMENTARY`, `ELEMENTARY`). Keep that extra schema in each environment rather than folding package metadata into marts or utilities.

