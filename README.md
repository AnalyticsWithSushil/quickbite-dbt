# QuickBite Food Delivery Analytics Platform: dbt Project

> **Learning with the YouTube series?** This is the project used in the free dbt hands-on classes on the
> [Analytics with Sushil YouTube channel](https://www.youtube.com/@AnalyticsWithSushil) ([analyticswithsushil.com](https://analyticswithsushil.com)).
> Start here: fork this repo, run the class setup SQL from
> [youtube-class-files](https://github.com/AnalyticsWithSushil/youtube-class-files), connect the dbt platform,
> then run `dbt build --vars '{use_seed_data: true}'` to build everything from the sample seed files.
> Daily practice: [DE Gym](https://analyticswithsushil.com/de-gym) · Jobs: [analyticswithsushil.com/jobs](https://analyticswithsushil.com/jobs)

A production-style **dbt + Snowflake** analytics project for a food delivery platform, built with layered modeling, governed marts, snapshots, semantic definitions, tests, and observability.

This repo is meant to feel like a real analytics engineering codebase, not a toy example. It combines operational domains such as orders, payments, restaurants, deliveries, promotions, and support into a single dbt project with clear layer boundaries and deployment guidance.

## Why this repo is interesting

- it models multiple operational domains in one coherent analytics project
- it uses the full dbt stack: staging, intermediate, marts, snapshots, semantic YAML, tests, and docs
- it demonstrates several incremental strategies in the same repo, each attached to the right grain
- it includes governed marts with contracts, access controls, and ownership metadata
- it covers both SQL and Python models
- it includes operational documentation for CI/CD, orchestration, security, and observability

The project serves two purposes:

1. **Production-style analytics platform**: a working dbt project with staging, intermediate, marts, snapshots, semantic definitions, tests, and observability
2. **Reference analytics engineering repo**: a realistic learning project demonstrating incremental models, contracts, Python models, semantic governance, CI/CD patterns, and operational runbooks

---

## Quick Start

> **Project root note:** the dbt project lives in `dbt/`, not at the repository root. In dbt Platform, set the **Project subdirectory** to `dbt`.

### dbt Platform

Run commands from the configured environment or job:

```bash
cd dbt

dbt deps

dbt build
```

Set environment-specific behavior through the Platform **Environment** and **Target Name** settings. This project expects target names like `stage`, `preprod`, and `prod` in Platform. You generally should not pass `--target` in Platform runs.

### Local dbt Core / dbt v2 CLI

For local runs, copy `dbt/profiles.yml.example` to your local dbt profile location and fill in your credentials:

```bash
cp dbt/profiles.yml.example ~/.dbt/profiles.yml
cd dbt

dbt deps
dbt parse --no-partial-parse
dbt build
```

Do not commit a real `profiles.yml` to the repository.

### Seed-backed local development

If you don’t have access to the real `RAW` schemas, this repo supports a seed-backed fallback mode:

```bash
cd dbt

dbt seed
dbt build --vars '{"use_seed_data": true}'
```


---

## Project Structure

```text
quickbite-food-delivery-analytics/
├── .github/                      # CI/CD workflows
├── data_generators/              # synthetic/raw development data generation
├── dbt/
│   ├── dbt_project.yml
│   ├── packages.yml
│   ├── vars.yml
│   ├── analyses/                 # ad hoc analysis SQL
│   ├── macros/                   # custom macros (audit, masking, zero-downtime, helpers)
│   ├── models/
│   │   ├── staging/              # source-cleaning layer by domain
│   │   ├── intermediate/         # reusable ephemeral business logic
│   │   ├── marts/
│   │   │   ├── finance/          # revenue, refunds, payment history
│   │   │   ├── customers/        # customer dimension and order/LTV marts
│   │   │   ├── restaurants/      # restaurant dimension and revenue marts
│   │   │   └── operations/       # deliveries, SLA, delivery events
│   │   ├── semantic/             # governed semantic layer YAML
│   │   ├── exposures.yml         # downstream dashboard/app exposures
│   │   └── _groups.yml           # ownership and access groups
│   ├── seeds/                    # source-like fallback CSVs + reference seeds
│   ├── snapshots/                # YAML-defined SCD Type-2 snapshots
│   ├── tests/                    # singular business-rule assertions
│   └── ci/                       # CI-specific dbt configuration
├── docs/                         # architecture, runbooks, orchestration, semantic docs
├── PROJECT_ARCHITECTURE.md       # source-to-target architecture reference
├── ARCHITECTURE_DECISIONS.md     # ADRs and design tradeoffs
└── README.md
```

---

## Project Summary

| Area | Implementation |
|---|---|
| **Warehouse** | Snowflake |
| **Transformation** | dbt v2 / dbt on Snowflake |
| **Loaders** | Fivetran + Airbyte |
| **Observability** | Elementary |
| **Semantic layer** | Governed semantic YAML over a narrower trusted surface |
| **Orchestration** | dbt platform jobs + GitHub Actions patterns documented in repo |
| **Modeling style** | staging → intermediate → marts |
| **Intermediate materialization** | Ephemeral by default |
| **Governance** | groups, access, contracts on selected marts |
| **Local fallback mode** | `use_seed_data: true` |

### Current inventory

| Resource | Count | Notes |
|---|---:|---|
| Project models | 37 | excludes Elementary package models |
| Staging models | 12 | source-aligned views across 8 domains |
| Intermediate models | 5 | reusable ephemeral business logic |
| Mart models | 18 | finance, customers, restaurants, operations |
| Utility models | 2 | date dimensions |
| Python models | 5 | customer, restaurant, delivery, and date marts |
| Snapshots | 6 | YAML-defined SCD Type-2 history surfaces |
| Seeds | 15 | 13 source-like fallback files + 2 reference seeds |
| Singular tests | 14 | custom SQL business-rule assertions in `dbt/tests/` |
| Semantic files | 2 | `sem_orders.yml`, `sem_python_metrics.yml` |
| Docs files | 32 | numbered source docs plus AI-friendly aliases and working agreements |


---

## Core Data Model

### Staging Layer

One model per source table, grouped by domain:

- `stg_orders`, `stg_order_items`
- `stg_customers`
- `stg_restaurants`
- `stg_deliveries`, `stg_delivery_partners`
- `stg_payments`
- `stg_ratings`
- `stg_promotions`, `stg_promo_redemptions`
- `stg_cities`
- `stg_support_tickets`

**Role:** rename, cast, mask PII, normalize values, and carry audit metadata forward.

### Intermediate Layer

Reusable business logic, intentionally materialized as **ephemeral**:

| Model | Purpose |
|---|---|
| `int_orders_enriched` | Core order enrichment joining orders, customers, restaurants, items, and cities |
| `int_customer_order_history` | Customer recency, frequency, monetary, and churn-risk aggregations |
| `int_delivery_performance` | Daily × city delivery SLA metrics and percentiles |
| `int_restaurant_metrics` | Daily restaurant order and revenue metrics |
| `int_payment_reconciliation` | Payment-to-order reconciliation logic |

### Mart Layer

#### Finance

| Model | Grain | Notes |
|---|---|---|
| `fct_revenue` | 1 row / order | primary finance mart, contract-enforced, microbatch incremental |
| `fct_refunds` | 1 row / (`refund_date`, `order_id`) | refund reporting, delete+insert incremental |
| `dim_payment_methods` | 1 row / payment method | payment method reference dimension |
| `fct_payments_history` | 1 row / payment snapshot version | payment history surface built on snapshots |

#### Customers

| Model | Grain | Notes |
|---|---|---|
| `dim_customers` | 1 row / customer | current-state customer dimension |
| `fct_customer_orders` | 1 row / order | customer-centric order mart, merge incremental |
| `fct_customer_lifetime_value` | 1 row / customer | realized + predicted LTV mart |
| `dim_customer_features_py` | 1 row / customer | Python-built customer feature mart |
| `fct_customer_retention_py` | cohort/time grain | Python-derived retention outputs |

#### Restaurants

| Model | Grain | Notes |
|---|---|---|
| `dim_restaurants` | 1 row / restaurant | current-state restaurant dimension |
| `fct_restaurant_revenue` | 1 row / (`order_date`, `restaurant_id`) | restaurant daily revenue mart |
| `dim_restaurant_health_py` | 1 row / restaurant | Python-built restaurant health mart |

#### Operations

| Model | Grain | Notes |
|---|---|---|
| `fct_deliveries` | 1 row / delivery | operational delivery fact, microbatch incremental |
| `fct_delivery_sla` | 1 row / (`delivery_date`, `city_id`) | daily SLA aggregate, delete+insert incremental |
| `fct_delivery_sla_hourly` | hourly bucket × city | insert_overwrite aggregate |
| `fct_delivery_event_log` | 1 row / delivery event | append-only event history |
| `dim_delivery_partners` | 1 row / delivery partner | current-state partner dimension |
| `fct_delivery_service_levels_py` | curated service-level outputs | Python-derived operations mart |

#### Utilities

| Model | Grain | Notes |
|---|---|---|
| `dim_dates` | 1 row / calendar day | SQL calendar dimension |
| `dim_dates_py` | 1 row / calendar day | Python-built calendar variant |

---

## Incremental Strategy Coverage

This repo intentionally demonstrates multiple incremental strategies, each attached to the right grain and update pattern.

| Model | Strategy |
|---|---|
| `fct_revenue` | `microbatch` |
| `fct_refunds` | `delete+insert` |
| `fct_customer_orders` | `merge` |
| `fct_deliveries` | `microbatch` |
| `fct_delivery_sla` | `delete+insert` |
| `fct_delivery_sla_hourly` | `insert_overwrite` |
| `fct_delivery_event_log` | `append` |

See [docs/09-incremental-models.md](docs/09-incremental-models.md) for the rationale behind each one.

---

## Snapshots (SCD Type-2)

The project uses YAML-defined snapshots to preserve change history for mutable entities.

| Snapshot | Tracks Changes To |
|---|---|
| `snp_customers` | customer profile changes |
| `snp_restaurants` | restaurant attribute changes |
| `snp_delivery_partners` | delivery partner lifecycle/state changes |
| `snp_payments_check` | business-state changes for payments |
| `snp_payments_ingestion_backfill` | ingestion-observed payment history backfill |
| `snp_support_tickets` | support ticket state changes |

---

## Semantic Layer

The semantic layer in this repo is intentionally narrower than the mart layer.

Current semantic files:

- `dbt/models/semantic/sem_orders.yml`
- `dbt/models/semantic/sem_python_metrics.yml`

### Core semantic metrics

| File | Metrics |
|---|---|
| `sem_orders.yml` | `gross_merchandise_value`, `total_orders`, `average_order_value`, `net_platform_revenue`, `promo_spend` |
| `sem_python_metrics.yml` | `repeat_customer_rate_py`, `customer_retention_90d_rate_py`, `average_customer_engagement_score_py`, `restaurants_needing_attention_rate_py`, `delivery_on_time_rate_py`, `average_restaurant_health_score_py` |

See [docs/16-semantic-layer.md](docs/16-semantic-layer.md) for scope and extension guidance.

---

## Core Business Questions

| Question | Primary marts |
|---|---|
| What is the daily GMV trend and net revenue margin? | `fct_revenue`, `dim_dates` |
| Which cities and restaurant tiers generate the most platform commission? | `fct_revenue` |
| What is the promo funding split between QuickBite and restaurants? | `fct_revenue`, `fct_restaurant_revenue` |
| How many delivered orders have payment reconciliation mismatches? | `fct_revenue` |
| What is the refund rate by city and cuisine type? | `fct_refunds`, `fct_revenue` |
| Which payment methods have the highest failure or refund exposure? | `fct_revenue`, `fct_refunds`, `dim_payment_methods` |
| How does revenue split across weekdays, weekends, and seasons? | `fct_revenue`, `dim_dates` |
| How many customers are at high churn risk and what LTV is at stake? | `dim_customers`, `fct_customer_lifetime_value` |
| What do 30/60/90-day retention curves look like by acquisition cohort? | `fct_customer_orders`, `fct_customer_retention_py` |
| Which acquisition channels produce the highest-LTV customers? | `dim_customers`, `fct_customer_lifetime_value` |
| Which restaurants are healthiest operationally and commercially? | `dim_restaurants`, `dim_restaurant_health_py`, `fct_restaurant_revenue` |
| Which cities, partners, or time buckets are breaching delivery SLA most often? | `fct_deliveries`, `fct_delivery_sla`, `fct_delivery_sla_hourly`, `fct_delivery_service_levels_py` |

See [docs/20-business-questions.md](docs/20-business-questions.md) for the broader mapped question set.

---

## Data Quality and Observability

This repo bakes quality checks into the DAG rather than treating them as an afterthought.

### Quality patterns used

- source tests
- generic tests (`not_null`, `unique`, `relationships`, `accepted_values`)
- `dbt-expectations`
- singular business-rule tests in `dbt/tests/`
- contracts on selected published marts
- Elementary metadata + alert models

### Repo-specific quality posture

- strict on keys, nullability, relationships, and core sanity checks
- more cautious with synthetic-data-sensitive assertions
- optional reconciliation checks can be enabled with vars when needed

Useful references:

- [docs/10-data-quality.md](docs/10-data-quality.md)
- [docs/25-elementary-runbook.md](docs/25-elementary-runbook.md)

---

## Orchestration & Deployment

This repo’s operational posture is split across **dbt platform for scheduled dbt-native runs** and **GitHub Actions for CI/CD and promotion workflows**.

### Recommended environment model

| Environment | Purpose |
|---|---|
| **Dev** | manual developer work |
| **Stage** | PR validation / slim CI |
| **Preprod / UAT** | merged-code validation and business sign-off |
| **Prod** | live serving layer |

### dbt platform job pattern

The docs define a lightweight dbt platform job setup centered on scheduled dbt work:

| Job | Purpose | Typical step |
|---|---|---|
| `00 - Source Freshness Check` | fail fast when source data is stale | `dbt source freshness` |
| `01 - Preprod Build` | staged validation build | `dbt build --select staging --exclude "tag:elementary-tests"` |
| `02 - Production Publish` | approved production build | `dbt build --select marts --exclude "tag:elementary-tests"` |

### GitHub Actions posture

This repository currently standardizes on GitHub Actions for CI/CD:

| Workflow | Purpose |
|---|---|
| `ci.yml` | parse, compile, source freshness, and build execution in `STAGE_DB` |
| `cd.yml` | deploy merged code to `PREPROD_DB`, promote approved code to `PROD_DB`, and publish production dbt Docs to GitHub Pages |
| `docs_publish.yml` | generate dbt v2 docs/search artifacts |

### Production dbt Docs on GitHub Pages

`cd.yml` generates and publishes the static site (`generate-prod-docs` → `deploy-prod-docs`) two ways:
- automatically, once a day at `03:00 UTC` (`schedule: cron '0 3 * * *'`), independent of any production deploy: this job only reads the already-deployed `prod` target (`dbt compile`/`dbt docs generate --target prod`), it does not deploy or modify anything
- immediately after a manual `deploy-prod` run succeeds from `main`

The docs job checks out the same commit that triggered the run, installs the same dbt v2 CLI and packages, and compiles with strict static analysis plus column-level lineage before exporting `site/`. The GitHub Pages deployment URL is available from the `deploy-prod-docs` job and the `github-pages` environment.

`cd.yml` is the **only** workflow that should deploy to the `github-pages` environment. A previous `static.yml` workflow also deployed to Pages on every push (uploading the raw repo root, which has no `index.html`) and intermittently raced with `cd.yml`, overwriting the built docs site with dead content and causing a persistent 404 despite `cd.yml` reporting success. `static.yml` was removed for this reason: do not re-add a second Pages-deploying workflow without routing it through `cd.yml`'s existing jobs.

Set **Settings → Pages → Build and deployment → Source** to **GitHub Actions**. This site contains model and compiled SQL, Snowflake database/schema/relation names, sources, descriptions, tests, and lineage.

> **Known gap:** as of this writing the repository is **public** and Pages visibility follows suit: this docs site (including schema/relation names and lineage) is publicly world-readable, not private as originally intended here. If that's unintended, either make the repository private (Pages then requires GitHub Enterprise for public access control) or restrict what the docs job exposes before relying on this section's "private" framing.

To republish on demand, run `dbt Project CD` manually from `main` with `environment: prod` (production-environment approvals and secrets `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_PROD_USER`, `SNOWFLAKE_PRIVATE_KEY_PROD`, `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE_PROD` still apply), or trigger `workflow_dispatch` and let the daily schedule pick it up within 24h.

If the site is missing or stale, first confirm that `generate-prod-docs` ran (via `schedule` or after `deploy-prod`) and succeeded, then inspect the static-site validation and Pages artifact/deployment logs, and confirm no other workflow in `.github/workflows/` is also deploying to the `github-pages` environment. `site/` is recreated for every run and is never committed. This dbt v2 workflow uses strict static analysis, so the published site includes column schemas and column-level lineage; a strict-analysis failure is treated as a project compatibility issue and blocks publication.

### CI posture


- **Slim CI** is the intended pattern when production-state artifacts are available
- CI runs against **stage** and uses deferral/state artifacts for faster validation
- `tag:elementary-tests` stays excluded from routine CI because anomaly tests are noisy in ephemeral environments

### Deployment posture

- preprod deploys stay **build-focused**
- production deploys use **WAP (Write-Audit-Publish)**
- docs/search artifact generation stays separate from deploy jobs
- production docs publication runs after an approved WAP deployment

### WAP summary

| Phase | Purpose |
|---|---|
| **Write** | build into a candidate schema/environment |
| **Audit** | run tests against the candidate build |
| **Publish** | swap/promote candidate to the live serving schema |
| **Rollback** | retain previous state for fast reversal if needed |

See [docs/15-orchestration.md](docs/15-orchestration.md) for the detailed orchestration guidance and deployment troubleshooting notes.

---

## Project Behavior Toggles

A couple of repo-level vars materially change local behavior:

| Var | Default | Purpose |
|---|---|---|
| `use_seed_data` | `false` | Use seeded `raw_*` fallback tables instead of real `source()` relations |
| `enable_order_reconciliation_test` | `false` | Enable the singular order-total reconciliation assertion |
| `churn_lookback_days` | `45` | Controls churn-risk classification in customer history models |

Examples:

```bash
cd dbt

# build against seed-backed source-like tables
dbt seed
dbt build --vars '{"use_seed_data": true}'

# run the optional reconciliation assertion
dbt test --select assert_order_total_matches_items --vars '{"enable_order_reconciliation_test": true}'
```

---

## Key Features

- **Layered dbt architecture**: staging → intermediate → marts with clear model roles
- **Ephemeral intermediate layer**: reusable logic without warehouse clutter
- **Governed marts**: contracts, access, and ownership metadata on selected published models
- **Multiple incremental patterns**: `merge`, `append`, `delete+insert`, `insert_overwrite`, `microbatch`
- **SCD Type-2 snapshots**: historical tracking for mutable entities
- **Python models**: customer, restaurant, delivery, and date feature marts
- **Semantic governance**: trusted top-line and curated derived metrics
- **Observability**: Elementary integrated into a dedicated environment-specific schema
- **Seed-backed local development**: fallback mode for lightweight local iteration
- **Operational documentation**: orchestration, CI/CD, RBAC, semantic layer, and runbooks in `docs/`

---

## Data Sources

The warehouse surface modeled by this repo spans multiple operational domains:

| Source | Schema | Typical Tables |
|---|---|---|
| `quickbite_transactional` | `RAW.QUICKBITE_TRANSACTIONAL` | `orders`, `order_items` |
| `quickbite_customers` | `RAW.QUICKBITE_CUSTOMERS` | `customers`, `customer_addresses` |
| `quickbite_payments` | `RAW.QUICKBITE_PAYMENTS` | `payments`, `payment_methods` |
| `quickbite_delivery` | `RAW.QUICKBITE_DELIVERY` | `deliveries`, `delivery_partners` |
| `quickbite_engagement` | `RAW.QUICKBITE_ENGAGEMENT` | `ratings`, `reviews` |
| `quickbite_restaurants` | `RAW.QUICKBITE_RESTAURANTS` | `restaurants`, `menu_items` |
| `quickbite_promotions` | `RAW.QUICKBITE_PROMOTIONS` | `promotions`, `promo_redemptions` |
| `quickbite_geography` | `RAW.QUICKBITE_GEOGRAPHY` | `cities`, `areas` |
| `quickbite_support` | `RAW.QUICKBITE_SUPPORT` | `support_tickets`, `ticket_comments` |
| Seed fallback tables | environment-specific `raw_*` schemas | source-like local development fixtures |

---

## Documentation Map

| File | Contents |
|---|---|
| [PROJECT_ARCHITECTURE.md](PROJECT_ARCHITECTURE.md) | architecture, lineage, source-to-target mapping |
| [ARCHITECTURE_DECISIONS.md](ARCHITECTURE_DECISIONS.md) | ADRs and design tradeoffs |
| [docs/09-incremental-models.md](docs/09-incremental-models.md) | incremental strategy rationale |
| [docs/10-data-quality.md](docs/10-data-quality.md) | data quality strategy and testing posture |
| [docs/15-orchestration.md](docs/15-orchestration.md) | dbt platform / CI-CD orchestration guidance |
| [docs/16-semantic-layer.md](docs/16-semantic-layer.md) | semantic layer scope and extension guidance |
| [docs/20-business-questions.md](docs/20-business-questions.md) | business questions mapped to marts |
| [docs/21-rbac-runbook.md](docs/21-rbac-runbook.md) | Snowflake access and RBAC runbook |
| [docs/25-elementary-runbook.md](docs/25-elementary-runbook.md) | Elementary usage and alerting guidance |

The dbt YAML files in `dbt/models/**/*.yml` remain the source of truth for model and column-level documentation.

---

## Build Status Snapshot

```text
Project models : 37
Staging        : 12
Intermediate   : 5
Marts          : 18
Utilities      : 2
Snapshots      : 6
Seeds          : 15
Singular tests : 14
Semantic files : 2
Python models  : 5
Warehouse      : Snowflake
Observability  : Elementary
```

---

## Resources

- [dbt Documentation](https://docs.getdbt.com/docs/introduction)
- [Snowflake Documentation](https://docs.snowflake.com/)
- [dbt Community Slack](https://www.getdbt.com/community/join-the-community)
- [Kimball Group: Dimensional Modeling Techniques](https://www.kimballgroup.com/data-warehouse-business-intelligence-resources/kimball-techniques/)
