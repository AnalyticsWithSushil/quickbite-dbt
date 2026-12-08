# CI/CD Incident Runbook

This runbook captures the repo-specific fixes that resolved real CI, preprod, and prod deployment failures in this project.

Use this file first when GitHub Actions deploys fail, appear stuck, or behave unexpectedly.

**Pipeline status as of 2026-08-25:** CI, preprod CD, prod WAP (write → audit → publish), and production dbt Docs publishing to GitHub Pages all passing end-to-end. Incidents A through N resolved.

---

## 1. Environment and workflow map

Current workflow targets:

- `ci.yml` runs against `stage`
- `cd.yml` deploys to `preprod`
- `cd.yml` promotes manually to `prod`
- `cd.yml` publishes production dbt Docs to GitHub Pages, either daily on schedule or after a manual prod deploy (see incident N) — `cd.yml` is the only workflow allowed to deploy to the `github-pages` environment
- `docs_publish.yml` generates dbt v2 docs/search artifacts (`manifest.json`, `catalog.json`, `target/index/`) as a build artifact only — it does not deploy to Pages

Current Snowflake target mapping from `dbt/ci/profiles.yml`:

- `stage` → database `STAGE_DB`, warehouse `QUICKBITE_CI_WH`
- `preprod` → database `PREPROD_DB`, warehouse `QUICKBITE_STG_WH`
- `prod` → database `PROD_DB`, warehouse `QUICKBITE_PROD_WH`

Current prod promotion pattern:

1. write candidate
2. audit candidate
3. publish candidate via `swap_schemas`

---

## 2. First-response checklist

When a workflow fails, check in this order:

1. **Was the right job actually supposed to run?**
   - prod is manual-only from `main`
   - preprod runs on push to `main` or manual `preprod`
2. **Did the Snowflake target resolve to the expected user / role / warehouse?**
3. **Did dbt fail on config, execution time, or data quality?**
4. **Did the workflow only look stuck after tests, or was it truly blocked?**
5. **If prod was skipped, was it because of the job graph rather than the branch?**

---

## 3. Known failure patterns and fixes

### A. `fct_revenue.city_tier` accepted-values failure

**Symptom**
- failing test: `accepted_values_fct_revenue_city_tier__tier_1__tier_2__tier_3`
- bad values looked like `1` / `2` instead of `tier_1` / `tier_2`

**Fix that worked**
- normalize `city_tier` in `dbt/models/marts/finance/fct_revenue.sql`
- do not weaken the accepted-values test

**Why**
- the business vocabulary is stable
- the mart should publish normalized descriptive attributes

---

### B. `fct_revenue` full refresh timing out

**Symptom**
- `dbt build --select fct_revenue --full-refresh` timed out under GitHub Actions

**What caused it**
- microbatch config used too many historical batches
- `full_refresh = false` prevented a real rebuild early in troubleshooting

**Fix that worked**
- remove `full_refresh = false`
- keep microbatch, but use yearly batches with a correct historical start date

```jinja
incremental_strategy = 'microbatch'
event_time           = 'ordered_at'
begin                = '2020-01-01'
batch_size           = 'year'
lookback             = 1
```

**What did not work**
- `batch_size = 'day'`
- `batch_size = 'month'` once the full historical window was included
- `begin = '2024-01-01'` because the demo orders end in 2023

**Rule to reuse**
- reduce batch count before scaling warehouse size
- always compare `begin` to actual source dates

---

### C. `assert_fct_revenue_net_revenue_consistent` failed by `±1`

**Symptom**
- singular net revenue test failed on many rows by exactly 1 rupee

**Root cause**
- `fct_revenue` contract was enforced
- schema YAML used bare `number`
- Snowflake storage coercion caused arithmetic drift

**Fix that worked**
1. calculate `net_revenue` from casted operands in SQL

```sql
cast(o.total_amount as number(38, 6))
- cast(o.promo_discount_amount as number(38, 6)) as net_revenue
```

2. make contract types explicit in `dbt/models/marts/finance/schema.yml`

```yaml
number(38, 6)
number(38, 0)
```

**Rule to reuse**
- for contract-enforced Snowflake marts, never leave finance columns as plain `number`

---

### D. `No active warehouse selected in the current session`

**Symptom**
- seeds or tests failed in preprod/prod with Snowflake error `000606 (57P03)`

**What we verified**
- the repo profile already had warehouses configured in `dbt/ci/profiles.yml`

**What that means**
- this is usually a Snowflake access problem, not a dbt model problem

**Likely causes**
- role cannot use the configured warehouse
- user does not have the intended role
- warehouse does not exist in the account/environment

**Fix path that worked**
- create required warehouses
- grant `USAGE` and `OPERATE` on those warehouses to `QUICKBITE_DBT_ROLE`
- ensure the CI / preprod / prod service users all have `QUICKBITE_DBT_ROLE`
- confirm public key auth is aligned with GitHub secrets
- for slim CI, grant the CI-executing role read access to the live prod schemas referenced by the prod manifest (especially `PROD_DB.STAGING` and the published marts)

**Exact bootstrap commands**
- see `docs/21-rbac-runbook.md` → **Snowflake bootstrap checklist for CI / preprod / prod service users**

**Rule to reuse**
- if a profile already contains a warehouse, debug grants first

---

### E. CD looked stuck after the last visible test line

**Symptom**
- workflow appeared frozen after final `Passed ... test ...` lines

**Fix that worked**
- remove `--write-catalog` and `--write-index` from deploy build steps
- add explicit progress markers around the prod WAP publish boundary

**Current markers**
- `Mark candidate build start`
- `Mark candidate build complete`
- `Mark candidate audit start`
- `Mark candidate audit complete`
- `Mark schema publish start`
- `Mark schema publish complete`

**How to interpret them**
- if logs stop before `Mark candidate audit complete`, the run is likely still inside the candidate `dbt test`
- if logs show `Mark schema publish start` but never reach `Mark schema publish complete`, focus on `swap_schemas`
- if both schema publish markers appear, the remaining delay is likely artifact upload or workflow cleanup rather than dbt execution

**Rule to reuse**
- keep deploy jobs deploy-focused
- keep docs/search artifact generation separate from deploy
- add explicit markers at every quiet WAP boundary, not just after test completion

---

### F. Manual prod dispatch was skipped from `main`

**Symptom**
- manual prod run said `This job was skipped`

**Root cause**
- `deploy-prod` depended on `deploy-preprod`
- but prod-only manual dispatch intentionally skips `deploy-preprod`

**Fix that worked**
- remove `needs: deploy-preprod` from prod job

**Rule to reuse**
- do not make manual promotion depend on a sibling job that is intentionally skipped in the same workflow mode

---

### G. Preprod deploy failed on Elementary package models with `PROD_DB.ELEMENTARY`

**Symptom**
- preprod CD failed inside package-owned Elementary models such as:
  - `snapshot_run_results`
  - `seed_run_results`
  - `alerts_dbt_source_freshness`
  - `model_run_results`
  - `dbt_artifacts_hashes`
- Snowflake error looked like:
  - `Schema 'PROD_DB.ELEMENTARY' does not exist or not authorized`

**What this means**
- this is not a project model failure
- the failure is inside package-owned observability models under `dbt_packages/elementary`
- preprod CD should not depend on package-owned observability models resolving cross-environment metadata correctly

**Fix that worked**
- exclude the Elementary package from preprod CD builds:

```bash
--exclude tag:elementary-tests package:elementary
```

**Why this is the right tradeoff in this repo**
- CI and preprod are for validating project-owned transformations
- production observability is already handled separately
- package-owned Elementary models are operational metadata, not part of the preprod business-serving surface

**Rule to reuse**
- if a preprod deploy fails inside package-owned observability models, keep preprod deploy focused on project models and move observability execution to dedicated jobs or prod-only post-deploy checks

---

### H. CI failed on Elementary package models with `PROD_DB.ELEMENTARY`

**Symptom**
- CI failed inside package-owned Elementary models such as:
  - `dbt_artifacts_hashes`
  - `snapshot_run_results`
  - `seed_run_results`
  - `model_run_results`
  - `alerts_dbt_source_freshness`
- Snowflake error looked like:
  - `Schema 'PROD_DB.ELEMENTARY' does not exist or not authorized`

**What this means**
- this is not a changed-node problem in project-owned models
- the failure is inside package-owned observability models under `dbt_packages/elementary`
- slim CI and fallback CI should validate the analytics project, not require package-owned observability relations to resolve cross-environment metadata correctly

**Fix that worked**
- exclude the Elementary package from CI builds:

```bash
--exclude tag:elementary-tests package:elementary
```

Apply that to both:
- slim CI build
- fallback full CI build

**Why this is the right tradeoff in this repo**
- CI should focus on changed project-owned nodes and their dependencies
- observability execution is a separate concern from PR validation
- package-owned Elementary metadata models are not part of the stage/CI serving surface

**Rule to reuse**
- if CI fails inside package-owned observability models, keep CI focused on repo-owned dbt logic and run observability package workflows separately

---

### I. `fct_customer_orders` contract numeric type mismatch in preprod

**Symptom**
- preprod CD failed on `fct_customer_orders` with a dbt contract enforcement error
- columns `days_since_first_order`, `months_since_acquisition`, `customer_order_number` were declared as bare `number` in `dbt/models/marts/customers/schema.yml`
- Snowflake materializes integer arithmetic results as `NUMBER(38,0)`, which does not satisfy a bare `number` contract

**Fix that worked**
- change all integer-result columns in the enforced contract from `number` to `number(38, 0)`:

```yaml
- name: days_since_first_order
  data_type: number(38, 0)
- name: months_since_acquisition
  data_type: number(38, 0)
- name: customer_order_number
  data_type: number(38, 0)
```

**Why**
- Snowflake stores `number` and `number(38,0)` identically at rest, but dbt contract enforcement compares the declared type string against the Snowflake column DDL type string exactly
- CI (stage) never caught this because the stage table is rebuilt fresh each run with no prior DDL to conflict against
- preprod has a persistent schema - the existing table's column DDL was compared against the new contract and rejected

**Rule to reuse**
- for every contract-enforced model in Snowflake, never use bare `number` - always use `number(38,0)` for integers or `number(38,6)` for decimals (see also incident C for `fct_revenue`)
- if CI passes but preprod contract-enforced models fail, check whether the existing preprod table DDL was built under a looser contract declaration

---

### J. Preprod CD: `package:elementary` selector fails when Elementary is not installed

**Symptom**
- preprod CD exited with error on the `dbt build` step
- error was from the `--exclude package:elementary` selector, not from a model
- Elementary was not installed in preprod because `packages-ci.yml` was copied over `packages.yml` before `dbt deps`

**Root cause**
- CI `build` job does not copy `packages-ci.yml`, so Elementary is installed and `package:elementary` resolves
- preprod `deploy-preprod` job copies `packages-ci.yml` before `dbt deps`, stripping Elementary from the install
- dbt cannot resolve a package selector for a package that is not installed

**Fix that worked**
- remove `package:elementary` from the `--exclude` flag in the preprod build step; `tag:elementary-tests` alone is sufficient:

```bash
--exclude tag:elementary-tests
```

**Rule to reuse**
- `package:<name>` selectors only work when the package is installed; if a package is conditionally excluded from `packages.yml` for a given environment, remove its package selector from `--exclude` in that environment's build step

---

### K. Preprod CD: `UnusedResourceConfigPath` and `InvalidConfig` warnings causing dbt exit 1

**Symptom**
- preprod CD execution summary showed `2 warnings and 1 error`
- warnings were `UnusedResourceConfigPath (dbt1097)` for `models.elementary` and `InvalidConfig (dbt1005)` for dbt platform credentials

**Root cause**
- `dbt_project.yml` had a top-level `models.elementary: +schema: elementary` block; with Elementary not installed in preprod this config path matched no nodes
- `dbt_project.yml` had a `dbt-cloud: project-id:` block; dbt v2 tries to load cloud credentials for semantic manifest validation and raises `InvalidConfig` when no `dbt_cloud.yml` exists in CI

**Fix that worked**
- remove the `models.elementary` block from `dbt_project.yml`; Elementary self-configures its schema via its own package internals when installed in prod
- remove the `dbt-cloud: project-id:` block from `dbt_project.yml`; it is not used for CI/preprod/prod automation in this repo

**Rule to reuse**
- do not carry package-owned config blocks in `dbt_project.yml` if the package is conditionally excluded from some environments
- do not keep `dbt-cloud:` project-id blocks in `dbt_project.yml` unless dbt platform job orchestration is actively in use; it creates warning noise in self-hosted CI

---

### L. `fct_restaurant_revenue` unique combination test failed - duplicate rows from fan-out join

**Symptom**
- preprod CD failed on test `dbt_utils.unique_combination_of_columns` on `fct_restaurant_revenue` (schema.yml:143)
- 1 error, 21 skipped (`fct_restaurant_revenue` tests + `dim_restaurant_health_py` + its tests)
- CI passed; preprod failed

**Root cause - data, not logic**
- a refactor of `int_restaurant_metrics` moved city/restaurant attributes from the `GROUP BY` in `daily_restaurant_orders` into a separate `restaurant_attrs` CTE joined on `restaurant_id`
- in preprod, `stg_cities` had duplicate `city_id` rows from the real source data
- the LEFT JOIN `stg_restaurants → stg_cities` in `restaurant_attrs` fanned out: one restaurant matched multiple city rows → multiple `restaurant_attrs` rows per `restaurant_id`
- joining `daily_restaurant_orders` (unique per `(order_date, restaurant_id)`) to a fanned-out `restaurant_attrs` produced duplicate output rows
- CI seed data was clean so the fan-out never occurred there

**Diagnostic query that confirmed it**

```sql
SELECT order_date, restaurant_id, COUNT(*) AS cnt
FROM PREPROD_DB.PREPROD_MARTS_RESTAURANTS.FCT_RESTAURANT_REVENUE
GROUP BY 1, 2
HAVING COUNT(*) > 1
ORDER BY cnt DESC
LIMIT 100;
```

If this returns rows, duplicates exist. To inspect a specific duplicate:

```sql
SELECT *
FROM PREPROD_DB.PREPROD_MARTS_RESTAURANTS.FCT_RESTAURANT_REVENUE
WHERE order_date = '<date from above>'
  AND restaurant_id = '<restaurant_id from above>'
ORDER BY _dbt_loaded_at NULLS LAST;
```

**Fix that worked**
- add `QUALIFY row_number() over (partition by r.restaurant_id order by r.restaurant_id) = 1` to `restaurant_attrs` in `dbt/models/intermediate/int_restaurant_metrics.sql`
- this guarantees exactly one row per `restaurant_id` regardless of duplicate `city_id` values in the source

```sql
restaurant_attrs as (
    select
        r.restaurant_id,
        r.city_id,
        c.city_name,
        r.cuisine_type,
        r.restaurant_tier,
        r.commission_rate
    from {{ ref('stg_restaurants') }} as r
    left join {{ ref('stg_cities') }} as c
        on r.city_id = c.city_id
    qualify row_number() over (partition by r.restaurant_id order by r.restaurant_id) = 1
),
```

**Rule to reuse**
- any CTE that does a dimension lookup join (many-to-one intent) must be guarded with `QUALIFY` or a pre-deduped source if there is any chance of duplicate keys in the referenced table
- CI seed data is clean; preprod real source data may not be - a test that passes CI but fails preprod on a uniqueness check almost always means fan-out from a join, not a model logic error
- when a uniqueness test fails, run the duplicate-detection query above first to confirm before changing model logic

---

### M. Prod WAP stuck at `WAP write candidate schemas` - Elementary models hanging

**Symptom**
- prod WAP deploy appeared to hang indefinitely at the `WAP write candidate schemas` step
- `Mark candidate build start` had fired but `Mark candidate build complete` never appeared
- no dbt error in logs; process was still running inside the build step

**Root cause**
- the prod WAP build used `--exclude tag:elementary-tests` which only excludes dbt *tests* tagged with that label
- Elementary *models* (artifact ingestion, run result collection, metadata tables) were still included in the candidate build
- candidate schemas (`*_CANDIDATE`) are fresh with no prior dbt run history; Elementary models query previous run artifacts that do not exist in candidate context and can block indefinitely
- removing `models.elementary: +schema: elementary` from `dbt_project.yml` (incident K fix) compounded this by leaving Elementary models without a stable schema target during the WAP build

**Fix that worked**
- add `package:elementary` to both the WAP candidate build and the WAP audit exclude:

```bash
# WAP write candidate schemas
--exclude tag:elementary-tests package:elementary

# WAP audit candidate schemas
--exclude tag:elementary-tests tag:slow package:elementary
```

- Elementary observability is handled separately by the `post-deploy-observability` job which runs `--select tag:elementary-tests` after publish completes

**Why this is the right boundary**
- WAP candidate build is for project-owned business logic
- Elementary models depend on existing run artifacts to function correctly; candidate schemas have none
- `post-deploy-observability` runs against live prod schemas after publish where artifacts do exist

**Rule to reuse**
- `--exclude tag:elementary-tests` is not sufficient to remove Elementary from a build; it only removes tests with that tag, not the package models
- always pair `tag:elementary-tests` with `package:elementary` in any build step where Elementary should be fully absent
- if a WAP build appears stuck with no error, check whether package-owned observability models are running in a context where they have no prior artifacts to reference

**Confirmed resolved:** prod WAP (write → audit → publish) completed successfully on 2026-06-28 after applying this fix.

---

### N. Production dbt Docs site 404 despite `deploy-prod-docs` reporting success

**Symptom**
- `https://<user>.github.io/<repo>/` returned GitHub Pages' generic "404 — File not found" for every path, including `index.html`, `manifest.json`, and `assets/`
- the `deploy-prod-docs` job in `cd.yml` consistently reported `Reported success!` with the correct `environment_url`
- GitHub Deployments API (`/deployments?environment=github-pages`) showed `state: success` for the matching commit

**Root cause**
- a second workflow, `.github/workflows/static.yml`, was added independently and also deployed to the same `github-pages` Pages environment on every push to `main`, uploading the entire raw repo root (`actions/upload-pages-artifact@v3` with `path: '.'`)
- the repo root has no `index.html` (the real docs `index.html` only exists inside the generated `site/` output during `cd.yml`'s `generate-prod-docs` job, and is never committed)
- Pages only serves the most recently deployed artifact regardless of which workflow produced it; `static.yml` frequently deployed *after* `cd.yml`'s correct docs deployment and silently overwrote it with content that has no root `index.html`
- a separate, unrelated GitHub-managed "pages build and deployment" legacy Jekyll auto-builder was also observed firing on pushes to `main` and failing (`Liquid syntax error ... Unknown tag 'macro'` while trying to render `ARCHITECTURE_DECISIONS.md`, which contains dbt/Jinja `{% macro %}` syntax, not valid Jekyll Liquid) — this one fails before any deploy step runs, so it is noisy but not the cause of the 404

**Fix that worked**
- delete `.github/workflows/static.yml` entirely, leaving `cd.yml`'s `generate-prod-docs` → `deploy-prod-docs` as the sole deployer of the `github-pages` environment
- separately, add a daily `schedule: cron '0 3 * * *'` trigger to `cd.yml` so the docs site refreshes even when no one has manually run a production deploy recently (see `README.md` → "Production dbt Docs on GitHub Pages")

**Why this is the right boundary**
- only one workflow should ever own a given Pages `environment:` target; two independent deployers racing for the same environment will nondeterministically clobber each other with no error surfaced by either
- `deploy-pages@v4` reporting success only means the artifact it was given was accepted and made live — it says nothing about whether a *different* workflow's artifact will replace it moments later

**Rule to reuse**
- before debugging Pages content issues, grep `.github/workflows/*.yml` for every `uses: actions/deploy-pages@` / `uses: actions/upload-pages-artifact@` occurrence — if there is more than one, that is almost certainly the bug, not the artifact content itself
- a "success" deployment status is not proof the *right* content is live; check the artifact's actual contents (or, easier, just confirm exactly one workflow can ever touch the `github-pages` environment)
- GitHub's legacy Jekyll auto-builder ("pages build and deployment") can still appear in the Actions tab and fail even when the repo's Pages `build_type` is `workflow` (Actions-based); a failing run there is cosmetic noise as long as it never reaches a successful deploy step, but keep Jekyll-incompatible Liquid-like syntax (e.g. dbt/Jinja `{% macro %}`) out of root-level `.md` files if you want to silence it

**Confirmed resolved:** merged in PR #50 (`fix/pages-404-remove-static-workflow`); site verified live afterward once `generate-prod-docs` ran again.

---

## 4. WAP behavior in this repo

Prod uses a WAP pattern:

1. build candidate objects with:

```bash
--vars '{"wap_stage": "candidate"}'
```

2. test those candidate objects
3. publish by running:

```bash
dbt run-operation swap_schemas --args '{"keep_backup": true}'
```

### Current prod diagnostics before candidate build

The production workflow now logs the deploy inputs and runs a prod preflight before the candidate build starts:
- logs the effective selector
- logs whether `full_refresh` is enabled
- runs `dbt debug --profiles-dir ci/ --target prod`
- rejects partial prod selectors before WAP candidate build starts

If a prod deploy later appears stuck in `WAP write candidate schemas`, use those preflight lines to distinguish:
- target/profile/warehouse connectivity issues caught before build
- unexpectedly broad deploy scope
- full-refresh-driven runtime spikes
- a prod dispatch that should have failed earlier because it attempted partial publish scope

### Current prod WAP safety rules

The production workflow now enforces two important safety rules:

1. **No partial selector-based prod publish**
   - manual prod dispatches may not pass `models:` selectors
2. **Candidate schema preflight before publish**
   - `swap_schemas` now verifies that every required `*_CANDIDATE` schema exists before mutating any live schema
   - if any required candidate schema is missing, publish aborts before renaming live schemas

This prevents the most dangerous WAP failure mode in this repo:
- renaming live schemas away while one or more candidate schemas do not exist

### How to interpret quiet phases

The workflow includes explicit markers around the WAP boundaries:
- `Mark candidate build start`
- `Mark candidate build complete`
- `Mark candidate audit start`
- `Mark candidate audit complete`
- `Mark schema publish start`
- `Mark schema publish complete`

Interpretation:
- if logs stop before `Mark candidate audit complete`, the run is still inside candidate testing
- if logs show `Mark schema publish start` and then fail, focus on `swap_schemas`
- if publish fails immediately with a missing-candidate error, the candidate surface was incomplete and the new preflight did its job

### Important implication

Candidate data is expected to differ from current prod when the deploy includes real changes.

When publish runs, candidate becomes the new prod truth.

So the real question before publish is not:
- "does candidate differ from prod?"

It is:
- "are the candidate differences intentional and validated?"

---

## 5. Snowflake bootstrap and verification checklist

Use the exact commands in:
- `docs/21-rbac-runbook.md`

That section includes:
- database creation
- service-user creation
- RSA public-key setup pattern
- warehouse creation
- warehouse grants
- database grants
- verification commands

That checklist was the working fix path for CI / preprod / prod access issues in this repo.

---

## 6. Quick commands / checks to keep handy

### Validate dbt connection for a target

```bash
dbt debug --profiles-dir ci/ --target stage
dbt debug --profiles-dir ci/ --target preprod
dbt debug --profiles-dir ci/ --target prod
```

### Validate project structure only

```bash
dbt parse
```

### Rebuild the problem mart

```bash
dbt build --select fct_revenue --full-refresh
```

### Check prod/preprod warehouse grants in Snowflake

```sql
show warehouses like 'QUICKBITE_STG_WH';
show warehouses like 'QUICKBITE_PROD_WH';
show grants on warehouse QUICKBITE_STG_WH;
show grants on warehouse QUICKBITE_PROD_WH;
show grants to role QUICKBITE_DBT_ROLE;
```

---

## 7. Current recommended operating pattern

- CI uses slim CI when production-state artifacts are available
- deploy jobs do not generate docs/search artifacts
- prod promotion is manual-only from `main`
- prod uses WAP candidate → audit → publish
- prod WAP publish is full-surface only; partial selector-based promotion is intentionally blocked
- `swap_schemas` must confirm all required candidate schemas before mutating live schemas
- `fct_revenue` keeps yearly microbatching unless data volume changes materially
- Snowflake warehouse/session failures should be treated as access issues before SQL/model issues
- CI and preprod use `packages-ci.yml` (no Elementary); prod uses the full `packages.yml`
- contract-enforced Snowflake mart columns must always use explicit numeric types (`number(38,0)` or `number(38,6)`), never bare `number`
- if CI passes but preprod fails on an incremental model, check for schema drift and run with `--full-refresh` to reset the preprod table
- Elementary must be excluded with `package:elementary` (not just `tag:elementary-tests`) from any build step where it should be fully absent; WAP candidate build and audit always exclude it

---

## 8. Source docs

For deeper detail, see:
- `docs/15-orchestration.md`
- `docs/21-rbac-runbook.md`
- `README.md`
