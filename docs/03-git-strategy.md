# Deliverable 3: Git Repository Structure & Strategy

---

## Repository Structure

```
quickbite-food-delivery-analytics/
│
├── .github/
│   ├── workflows/
│   │   ├── ci.yml                      # PR validation pipeline
│   │   └── cd.yml                      # Deployment pipeline
│   ├── pull_request_template.md        # Enforced PR format
│   └── CODEOWNERS                      # Auto-reviewer assignment
│
├── .pre-commit-config.yaml             # Repo-level commit hygiene hooks
│
├── dbt/                                # All dbt code lives here
│   ├── dbt_project.yml
│   ├── packages.yml
│   ├── profiles.yml.example            # Template - actual profiles in ~/.dbt/
│   │
│   ├── models/
│   │   ├── staging/                    # One subdirectory per source domain
│   │   │   ├── orders/
│   │   │   │   ├── _sources.yml        # Source declarations (ALWAYS starts with _)
│   │   │   │   ├── stg_orders.sql
│   │   │   │   └── stg_orders.yml      # Tests + descriptions
│   │   │   ├── customers/
│   │   │   ├── restaurants/
│   │   │   ├── delivery/
│   │   │   ├── payments/
│   │   │   ├── engagement/
│   │   │   ├── promotions/
│   │   │   ├── geography/
│   │   │   └── support/
│   │   │
│   │   ├── intermediate/
│   │   │   ├── int_orders_enriched.sql
│   │   │   ├── int_customer_order_history.sql
│   │   │   ├── int_restaurant_metrics.sql
│   │   │   ├── int_delivery_performance.sql
│   │   │   ├── int_payment_reconciliation.sql
│   │   │   └── schema.yml              # All intermediate docs in one file
│   │   │
│   │   ├── marts/
│   │   │   ├── finance/
│   │   │   │   ├── fct_revenue.sql
│   │   │   │   ├── fct_refunds.sql
│   │   │   │   ├── fct_payments_history.sql
│   │   │   │   ├── dim_payment_methods.sql
│   │   │   │   └── schema.yml
│   │   │   ├── customers/
│   │   │   │   ├── fct_customer_orders.sql
│   │   │   │   ├── fct_customer_lifetime_value.sql
│   │   │   │   ├── dim_customers.sql
│   │   │   │   └── schema.yml
│   │   │   ├── restaurants/
│   │   │   │   ├── fct_restaurant_revenue.sql
│   │   │   │   ├── dim_restaurants.sql
│   │   │   │   ├── dim_restaurant_health_py.py
│   │   │   │   └── schema.yml
│   │   │   └── operations/
│   │   │       ├── fct_deliveries.sql
│   │   │       ├── fct_delivery_sla.sql
│   │   │       ├── dim_delivery_partners.sql
│   │   │       └── schema.yml
│   │   │
│   │   └── semantic/
│   │       ├── sem_orders.yml
│   │       └── sem_python_metrics.yml

│   │
│   ├── macros/
│   │   ├── 01_surrogate_key/
│   │   │   └── generate_surrogate_key.sql
│   │   ├── 02_date_spine/
│   │   │   └── generate_date_spine.sql
│   │   ├── 03_audit_columns/
│   │   │   └── add_audit_columns.sql
│   │   ├── 04_dynamic_pivot/
│   │   │   └── dynamic_pivot.sql
│   │   ├── 05_quality_checks/
│   │   │   └── not_negative.sql
│   │   ├── 06_pii_masking/
│   │   │   └── mask_pii.sql
│   │   └── generate_schema_name.sql    # Schema routing macro
│   │
│   ├── tests/                          # Singular tests (business assertions)
│   │   ├── assert_order_total_matches_items.sql
│   │   ├── assert_delivery_time_reasonable.sql
│   │   └── assert_no_duplicate_payments.sql
│   │
│   ├── seeds/                          # Small reference datasets
│   │   ├── seed_city_tiers.csv
│   │   └── seed_cuisine_categories.csv
│   │
│   ├── snapshots/                      # SCD Type 2 definitions (centralized in YAML)
│   │   └── snapshots.yml
│   │
│   │
│   └── analyses/                       # Ad-hoc SQL (never deployed)
│       ├── cohort_retention_analysis.sql
│       └── promo_roi_deep_dive.sql
│
└── docs/                               # Project documentation
    ├── 01-business-requirements.md
    ├── 02-architecture.md
    ├── 03-git-strategy.md              ← you are here
    ├── 09-incremental-models.md
    ├── 10-data-quality.md
    ├── 11-macros.md
    ├── 12-documentation-strategy.md
    ├── 14-pull-request-workflow.md
    ├── 15-orchestration.md
    ├── 16-semantic-layer.md
    ├── 17-dashboards.md
    ├── 18-performance.md
    └── 19-security.md
```

---

## Naming Conventions

### Files

| File Type | Convention | Example |
|---|---|---|
| Source declarations | `_sources.yml` (leading underscore - sorts to top in IDE) | `_sources.yml` |
| Staging models | `stg_{entity}.sql` | `stg_orders.sql` |
| Staging schema YAML | `stg_{entity}.yml` | `stg_orders.yml` |
| Intermediate models | `int_{entity}_{verb}.sql` | `int_orders_enriched.sql` |
| Fact models | `fct_{process}.sql` | `fct_revenue.sql` |
| Dimension models | `dim_{entity}.sql` | `dim_customers.sql` |
| Snapshots | `snp_{entity}` in `snapshots.yml` | `snp_customers`, `snp_support_tickets` |
| Exposures | `snake_case` names in `models/exposures.yml` | `support_operations_console` |
| Seeds | `seed_{name}.csv` | `seed_city_tiers.csv` |
| Macros | `{descriptive_name}.sql` | `generate_surrogate_key.sql` |
| Singular tests | `assert_{condition}.sql` | `assert_order_total_matches_items.sql` |

### SQL Objects (Snowflake)

Objects in Snowflake follow the schema routing via `generate_schema_name.sql`:

| Environment | Database | Schema | Example |
|---|---|---|---|
| dev | `DEV_DB` | `DEV_<dev_user>_STAGING` | `DEV_DB.DEV_SUSHIL_STAGING.STG_ORDERS` |
| stage (CI) | `STAGE_DB` | `CI_<run_id>_STAGING` | `STAGE_DB.CI_12345_STAGING.STG_ORDERS` |
| preprod | `PREPROD_DB` | `PREPROD_STAGING` | `PREPROD_DB.PREPROD_STAGING.STG_ORDERS` |
| prod | `PROD_DB` | `STAGING` | `PROD_DB.STAGING.STG_ORDERS` |

### CI/CD environment model

- Pull requests run in **CI** against target `stage` in `STAGE_DB`
- Merge-to-main deploys first to **preprod** using target `preprod` in `PREPROD_DB`
- Approved release deploys to **prod** using target `prod` in `PROD_DB`
- Slim CI defers to the latest uploaded `production_state` artifact bundle from production

---

## Branching Strategy

### Branch Types

```
main (protected)
  └─ feature/  ← short-lived, merged via PR
  └─ fix/      ← bug fixes, merged via PR
  └─ chore/    ← maintenance, merged via PR
  └─ docs/     ← documentation only, merged via PR
  └─ ci/       ← CI/CD changes, merged via PR
```

### Rules

| Branch | Protected | Direct Push | Required Checks | Approvals |
|---|---|---|---|---|
| `main` | Yes | Never | CI pass | 1 approval |
| `feature/*` | No | Allowed | - | - |

### Branch Lifecycle

```bash
# 1. Start a new feature
git checkout main
git pull origin main
git checkout -b feature/add-restaurant-mart

# 2. Do work (small, focused commits)
git add dbt/models/marts/restaurants/
git commit -m "feat(restaurants): add dim_restaurants with SCD2 source"

git add dbt/models/marts/restaurants/fct_restaurant_revenue.sql
git commit -m "feat(restaurants): add fct_restaurant_revenue incremental model"

# 3. Stay current with main (rebase, not merge)
git fetch origin main
git rebase origin/main

# 4. Push and open PR
git push origin feature/add-restaurant-mart
gh pr create --title "feat(restaurants): add Restaurant mart" --body "$(cat .github/pull_request_template.md)"

# 5. After approval + CI pass: squash-merge
# (GitHub UI or gh CLI - squash merge only, keeps main history clean)

# 6. Delete branch
git push origin --delete feature/add-restaurant-mart
```

### Local commit hygiene

Install repo hooks once per clone:

```bash
pip install pre-commit
pre-commit install
```

Recommended before pushing a dbt change:

```bash
pre-commit run --all-files
cd dbt && dbt parse
```

Use `dbt build --select +<node_name>+` instead of project-wide validation when you touched a specific model, snapshot, or macro and want the smallest meaningful check.

### Why Squash Merge (Not Merge Commits or Rebase)?

- **Squash:** Main branch history = one commit per feature. Clean, easy to revert a feature.
- **Merge commit:** Creates noise in git log - WIP commits pollute main history.
- **Rebase merge:** Clean history but linear - hides that multiple commits came from one feature.

For a portfolio project: **squash merge** gives the cleanest public git history.

---
