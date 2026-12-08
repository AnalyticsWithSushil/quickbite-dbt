# Deliverable 23: Documentation Change Summary

This file summarizes the repository changes completed in the current working session and the markdown files updated to reflect them.

---

## 1. Repo changes reflected in docs

### Snapshot changes

The snapshot layer was modernized and expanded:

- legacy SQL snapshot blocks were replaced with YAML-defined snapshots in `dbt/snapshots/snapshots.yml`
- existing snapshots retained and modernized:
  - `snp_customers`
  - `snp_restaurants`
- new timestamp snapshot added:
  - `snp_delivery_partners`
- new check-strategy snapshot added:
  - `snp_payments_check`
- new ingestion-backed backfill-friendly snapshot added:
  - `snp_payments_ingestion_backfill`

### Payment history modeling changes

A new analyst-facing finance mart was added:

- `fct_payments_history`

This model is built on top of `snp_payments_ingestion_backfill` and is intended to be the primary business-facing entry point for historical payment-state analysis.

### Governance and maintainability changes

The dbt project now includes stronger code-defined governance:

- dbt groups were added and documented
- internal layers and domain marts now use explicit `group` / `access` defaults
- published marts were identified more clearly
- contracts were enabled on selected published marts:
  - `fct_revenue`
  - `fct_deliveries`
  - `fct_customer_orders`
- contracted marts were tightened with explicit numeric precision/scale where needed

### Snapshot strategy guidance now reflected in docs

The repo now documents three distinct snapshot patterns:

1. **timestamp snapshots** for stable mutable dimensions with reliable `updated_at`
2. **check snapshots** for mutable state without a reliable update timestamp
3. **ingestion-backed timestamp snapshots** for backfill-friendly warehouse-observed history
### Point-in-time and current-state dimensional alignment

Mutable-dimension usage was reviewed and aligned more intentionally:

- point-in-time joins added where historical correctness matters:
  - `fct_deliveries` ← `snp_delivery_partners` as of `assigned_at`
  - `fct_restaurant_revenue` ← `snp_restaurants` as of `order_date`
- current-state models were aligned to current snapshot rows instead of latest staging rows:
  - `dim_customers`
  - `dim_restaurants`
  - `dim_delivery_partners`
  - `fct_customer_lifetime_value`

### CI/CD hardening and workflow troubleshooting changes


This session also produced repo-specific workflow and model fixes that are now documented for reuse:

- `fct_revenue.city_tier` output was normalized in the published mart to resolve accepted-values failures
- `fct_revenue` historical rebuild behavior was stabilized by using yearly microbatches with `begin = '2020-01-01'`
- `fct_revenue` financial contract types were tightened to explicit Snowflake numeric precision/scale
- deploy builds in `.github/workflows/cd.yml` no longer generate docs/search artifacts during deploy
- manual prod dispatch was fixed by removing the incompatible `needs: deploy-preprod` dependency
- progress markers were added around the prod WAP publish boundary so Actions logs are easier to interpret
- Snowflake `No active warehouse selected` deploy failures were documented as access/grant issues first, not dbt model issues
- the exact Snowflake bootstrap / grants commands used to unblock CI, preprod, and prod service users were captured in `docs/21-rbac-runbook.md`


---

## 2. Markdown files updated

The following markdown files were updated to align with the current repo state:

- `README.md`
- `CONTRIBUTING.md`
- `PROJECT_ARCHITECTURE.md`
- `ARCHITECTURE_DECISIONS.md`
- `docs/02-architecture.md`
- `docs/03-git-strategy.md`
- `docs/10-data-quality.md`
- `docs/12-documentation-strategy.md`
- `docs/15-orchestration.md`
- `docs/16-semantic-layer.md`
- `docs/17-dashboards.md`
- `docs/18-performance.md`
- `docs/20-business-questions.md`
- `docs/21-rbac-runbook.md`
- `docs/22-integrations-runbook.md`
- `docs/24-cicd-incident-runbook.md`


---

## 3. What changed in the docs

### Architecture docs

Updated to reflect:

- expanded snapshot layer
- `fct_payments_history` in the finance mart layer
- broader SCD usage beyond customers/restaurants

### Naming and contribution docs

Updated to reflect:

- YAML-defined snapshot conventions
- current snapshot examples
- current local validation guidance

### Data quality and governance docs

Updated to reflect:

- governed published marts
- contracts as enforced interfaces
- implications of changing contracted models

### Orchestration and integrations docs

Updated to reflect:

- snapshot layer as an explicit part of the workflow
- docs publishing via GitHub Actions
- Kafka landing called out explicitly for payment ingestion
- workflow troubleshooting guidance for CI, preprod, and prod deploys
- WAP-specific operational notes and prod promotion caveats

### Documentation strategy docs

Updated to reflect:

- how to document timestamp vs check vs ingestion-backed snapshots
- when to expose a downstream mart rather than asking analysts to query snapshots directly

---

## 4. Files intentionally not changed

The following markdown files were not updated in this pass because they did not show obvious drift from the repo changes made today, or because the changes would be editorial rather than structural:

- `docs/01-business-requirements.md`
- `docs/11-macros.md`
- `docs/14-pull-request-workflow.md`
- `docs/19-security.md`
- `data_generators/README.md`
- `.github/pull_request_template.md`

These may still benefit from a later editorial review, but they were not the highest-risk stale docs after the modeling and governance changes completed in this session.

---

## 5. Areas that may still want manual editorial polish

The docs are now structurally aligned with the repo, but a few areas may still benefit from human editorial cleanup:

- harmonize terminology between "payment history", "backfill-friendly snapshot", and "ingestion-backed history"
- decide whether architecture docs should reference snapshots directly or favor downstream marts wherever possible
- review dashboard docs for whether payment history should be surfaced in additional dashboard sections
- decide whether `docs/18-performance.md` should include more explicit guidance on snapshot-backed history tables vs incremental facts
- decide whether CI/CD operational notes should later move into a dedicated runbook rather than remaining embedded in orchestration docs

---

## 6. Recommended next documentation step

The next useful cleanup would be a lightweight editorial pass focused on consistency:

- standardize snapshot terminology across all docs
- remove any remaining references to old logical model names that no longer exist
- ensure example SQL and architecture diagrams prefer current marts and snapshots over historical placeholders
- optionally spin the CI/CD troubleshooting section into a dedicated deployment runbook if the workflow surface grows further
