# Deliverable 2: End-to-End Architecture

---

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────────────┐
│                          SOURCE SYSTEMS                                  │
│                                                                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌────────────┐  │
│  │  Orders API  │  │  Customer DB │  │Restaurant API│  │ Payment GW │  │
│  │  (REST/gRPC) │  │  (PostgreSQL)│  │   (MySQL)    │  │(Razorpay)  │  │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘  └─────┬──────┘  │
│  ┌──────┴───────┐  ┌──────┴───────┐  ┌──────┴───────┐  ┌─────┴──────┐  │
│  │ Delivery OS  │  │  Review API  │  │  Promos DB   │  │ Support CRM│  │
│  │  (MongoDB)   │  │   (Cassandra)│  │  (MySQL)     │  │(Salesforce)│  │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘  └─────┬──────┘  │
└─────────┼─────────────────┼──────────────────┼────────────────┼─────────┘
          │                 │    DATA INGESTION │                │
          └─────────────────┴──────────┬────────┴────────────────┘
                                       │
          ┌────────────────────────────┼─────────────────────────┐
          │                           │                           │
          ▼                           ▼                           ▼
   ┌─────────────┐           ┌───────────────┐           ┌──────────────┐
   │   Fivetran  │           │    Airbyte    │           │ Custom Kafka │
   │(Managed CDC)│           │ (Open-source) │           │  Consumer    │
   │Orders,Cust, │           │ Review API,   │           │ Payment      │
   │Restaurants  │           │ Salesforce CRM│           │ Events       │
   └──────┬──────┘           └───────┬───────┘           └──────┬───────┘
          │                         │                           │
          └─────────────────────────┼───────────────────────────┘
                                    │
                                    ▼
┌───────────────────────────────────────────────────────────────────────────┐
│                    SNOWFLAKE - RAW DATABASE                                │
│                                                                           │
│  RAW.QUICKBITE_TRANSACTIONAL   RAW.QUICKBITE_CUSTOMERS   RAW.QUICKBITE_RESTAURANTS │
│  • ORDERS                   • CUSTOMERS             • RESTAURANTS         │
│  • ORDER_ITEMS              • CUSTOMER_ADDRESSES    • MENU_ITEMS          │
│                                                                           │
│  RAW.QUICKBITE_DELIVERY        RAW.QUICKBITE_PAYMENTS     RAW.QUICKBITE_ENGAGEMENT │
│  • DELIVERY_PARTNERS        • PAYMENTS               • RATINGS            │
│  • DELIVERIES               • PAYMENT_METHODS        • REVIEWS            │
│                                                                           │
│  RAW.QUICKBITE_PROMOTIONS      RAW.QUICKBITE_GEOGRAPHY    RAW.QUICKBITE_SUPPORT    │
│  • PROMOTIONS               • CITIES                 • SUPPORT_TICKETS    │
│  • PROMO_REDEMPTIONS        • AREAS                  • TICKET_COMMENTS    │
└─────────────────────────────────┬─────────────────────────────────────────┘
                                  │
                                  │  dbt source freshness checks every 30 min
                                  ▼
┌───────────────────────────────────────────────────────────────────────────┐
│                 SNOWFLAKE - TRANSFORMED ENVIRONMENT LAYER                 │
│                                                                           │
│  PROD_DB.STAGING (views in prod)                                          │
│  PREPROD_DB.PREPROD_STAGING (views in preprod)                            │
│  STAGE_DB.CI_<run_id>_STAGING (views in CI)                               │
│  ├── STG_ORDERS              ├── STG_CUSTOMERS          ├── STG_CITIES    │
│  ├── STG_ORDER_ITEMS         ├── STG_RESTAURANTS        └── STG_SUPPORT   │
│  ├── STG_DELIVERIES          ├── STG_PAYMENTS                             │
│  ├── STG_DELIVERY_PARTNERS   ├── STG_RATINGS                              │
│  ├── STG_PROMOTIONS          └── STG_PROMO_REDEMPTIONS                    │
│                                                                           │
│  INTERMEDIATE (ephemeral - never materialized as schema objects)          │
│  ├── int_orders_enriched          ├── int_delivery_performance            │
│  ├── int_customer_order_history   ├── int_payment_reconciliation          │
│  └── int_restaurant_metrics                                               │
│                                                                           │
│  PROD_DB.MARTS_FINANCE / PREPROD_DB.PREPROD_MARTS_FINANCE                │
│  ├── FCT_REVENUE (incremental: merge)                                     │
│  ├── FCT_REFUNDS (incremental: delete+insert)                             │
│  ├── FCT_PAYMENTS_HISTORY (table, sourced from snapshot)                  │
│  └── DIM_PAYMENT_METHODS (table)                                          │
│                                                                           │
│  PROD_DB.MARTS_CUSTOMERS / PREPROD_DB.PREPROD_MARTS_CUSTOMERS            │
│  ├── FCT_CUSTOMER_ORDERS (incremental: merge)                             │
│  ├── FCT_CUSTOMER_LIFETIME_VALUE (table, daily full refresh)              │
│  └── DIM_CUSTOMERS (table, sourced from snapshot)                         │
│                                                                           │
│  PROD_DB.MARTS_RESTAURANTS / PREPROD_DB.PREPROD_MARTS_RESTAURANTS        │
│  ├── FCT_RESTAURANT_REVENUE (incremental: merge)                          │
│  ├── DIM_RESTAURANTS (table, sourced from snapshot)                       │
│  └── DIM_RESTAURANT_HEALTH_PY (table, Python model)                       │
│                                                                           │
│  PROD_DB.MARTS_OPERATIONS / PREPROD_DB.PREPROD_MARTS_OPERATIONS          │
│  ├── FCT_DELIVERIES (incremental: merge)                                  │
│  ├── FCT_DELIVERY_SLA (incremental: delete+insert by date)                │
│  └── DIM_DELIVERY_PARTNERS (table)                                        │

│                                                                           │
│  PROD_DB.SNAPSHOTS / PREPROD_DB.PREPROD_SNAPSHOTS                        │
│  ├── SNP_CUSTOMERS (SCD Type 2)                                           │
│  ├── SNP_RESTAURANTS (SCD Type 2)                                         │
│  ├── SNP_DELIVERY_PARTNERS (SCD Type 2)                                   │
│  ├── SNP_PAYMENTS_CHECK (SCD Type 2, check strategy)                      │
│  └── SNP_PAYMENTS_INGESTION_BACKFILL (SCD Type 2, raw-ingestion timestamp)│
│                                                                           │
└─────────────────────────────────┬─────────────────────────────────────────┘

                                  │
                                  ▼
┌───────────────────────────────────────────────────────────────────────────┐
│                    SEMANTIC LAYER (MetricFlow / dbt platform)                 │
│                                                                           │
│  Metrics: GMV, AOV, Retention, OnTimeRate, AvgDeliveryTime               │
│  Dimensions: date, city, cuisine_type, customer_segment, restaurant_tier  │
│  Entities: order, customer, restaurant, delivery_partner                  │
│                                                                           │
│  API: dbt Semantic Layer JDBC / GraphQL endpoint                          │
└─────────────────────────────────┬─────────────────────────────────────────┘
                                  │
                      ┌───────────┼───────────┐
                      ▼           ▼           ▼
              ┌──────────┐ ┌──────────┐ ┌──────────┐
              │ Metabase │ │ Tableau  │ │ Lightdash│
              │(Ops team)│ │(Finance) │ │(self-svc)│
              └──────────┘ └──────────┘ └──────────┘
```

---

## Layer-by-Layer Explanation

### Layer 1: Source Systems

**What:** The operational databases and APIs that QuickBite's engineering team maintains. These are write-optimized for application performance, not analytical queries.

**Why separate from analytics:** Source systems should never be queried directly for analytics - joins across normalized tables kill OLTP performance and expose analytics to source schema changes.

**Types:**
- **Transactional RDBMS** (PostgreSQL, MySQL): Orders, Customers, Restaurants - structured, high-write
- **NoSQL** (MongoDB, Cassandra): Delivery tracking, Reviews - semi-structured, high-volume
- **3rd-party SaaS** (Razorpay, Salesforce): Payments, CRM - external APIs

---

### Layer 2: Data Ingestion

**What:** Tools that extract data from source systems and load it into Snowflake's RAW database.

**Technology Choices:**

| Tool | Use Case | Why |
|---|---|---|
| **Fivetran** | RDBMS sources (PostgreSQL, MySQL) | Managed CDC, handles schema changes automatically, 200+ connectors |
| **Airbyte** | Semi-structured and SaaS sources | Open-source, flexible, self-hosted for cost control |
| **Custom Kafka Consumer** | Real-time payment events | Low-latency requirement (payment confirmations must update immediately) |

**Tradeoff:** Fivetran is expensive but saves engineering time. Airbyte requires more maintenance but is free. The hybrid approach optimizes cost vs. reliability.

**Landing strategy:** All data lands in `RAW` database in the original source schema. No transformations in the ingestion layer - raw is raw.

### Synthetic/demo and local validation modes

This project supports two local development modes:

1. **Lightweight CSV fallback** via `use_seed_data: true`
   - staging models read from `dbt/seeds/raw_*.csv`
   - good for quick iteration when `RAW.*` is unavailable
   - intentionally small, so some operational or reconciliation checks are not representative

2. **Generator-backed dev RAW data** via `data_generators/orchestrate.py --step dev`
   - creates FK-consistent development data directly in `RAW.*`
   - preferred for realistic local `dbt build` validation
   - keeps `use_seed_data: false`, matching the normal project path more closely

When documenting or validating the architecture, treat the generator-backed dev load as the realistic local path and the CSV seeds as a fallback convenience only.

---


### Layer 3: RAW Database (Snowflake)

**What:** Immutable copy of source data. dbt never writes here.

**Design principles:**
- One schema per source system: `QUICKBITE_TRANSACTIONAL`, `QUICKBITE_CUSTOMERS`, etc.
- Tables mirror source schema as closely as possible
- `_loaded_at` and `_source_file` audit columns added by ingestion tool
- No deletion of raw data - retention policy set at storage level (7 years)

**Why a separate database:** dbt roles have `READ ONLY` on RAW. Data loaders have `WRITE` on RAW and no access to ANALYTICS. Zero risk of dbt overwriting source data.

---

### Layer 4: Staging Layer (dbt views)

**What:** Thin transformation layer - rename columns, cast types, add surrogate keys. One model per source table. No business logic.

**Materialization: view** - No storage cost, always reflects the latest raw data.

**What happens here:**
- Column renaming to snake_case with semantic names
- Type casting (VARCHAR → NUMBER, VARCHAR → TIMESTAMP_NTZ)
- Null coalescing for known nullable fields
- Surrogate key generation
- PII masking
- Audit column standardization (`_loaded_at`, `_source`)

**What does NOT happen here:**
- Joins across tables
- Business logic (is this a "high-value customer"?)
- Aggregations
- Filtering rows

---

### Layer 5: Intermediate Layer (dbt ephemeral)

**What:** Business logic CTEs that feed multiple downstream mart models.

**Materialization: ephemeral** - Compiled as CTEs into downstream models at query time. Zero schema objects created.

**What happens here:**
- Multi-table joins to build enriched datasets
- Derived business fields (order_age_minutes, is_late_delivery)
- Aggregations scoped to a specific business process
- Deduplication logic

**Rule:** If the same join or aggregation would appear in 2+ mart models, it belongs in intermediate.

---

### Layer 6: Mart Layer (dbt tables)

**What:** Business-facing, wide tables optimized for BI consumption. Organized by business domain.

**Materialization: table** - Queried by dashboards. Pre-materialized for fast response times.

**Design principles:**
- Fact tables: one row per business event (order, delivery, payment)
- Dimension tables: one row per entity (customer, restaurant, delivery partner)
- Wide over normalized: BI users shouldn't need to join tables
- Cluster keys on the most common filter columns (date, city, status)
- Where historical dimensional correctness matters, marts join to snapshots point-in-time instead of using latest-state staging rows
- Where the business question is explicitly current-state (for example customer scoring or prioritization), marts should read from the current snapshot-backed dimension rather than directly from staging


---

### Layer 7: Semantic Layer (MetricFlow)

**What:** YAML-defined metrics, dimensions, and measures. BI tools query this layer via API - no raw SQL in dashboards.

**Why:** Without a semantic layer, every team defines GMV differently. The semantic layer is the contractual definition of every metric. Change the metric definition in one place, it updates everywhere.

**Consumed by:** Metabase, Tableau, Lightdash, dbt platform Explore.

---

### Layer 8: BI Dashboards

**What:** Visualization layer. Reads from semantic layer via JDBC or direct Snowflake queries.

**Tools:**
- **Metabase** - Ops team, real-time operational monitoring
- **Tableau** - Finance team, complex reports, board-ready visualizations
- **Lightdash** - Self-service analytics for product and marketing

---

## Technology Selection Rationale

### Why Snowflake (Not BigQuery or Redshift)?

| Criterion | Snowflake | BigQuery | Redshift |
|---|---|---|---|
| **Semi-structured data** | VARIANT type (native JSON) | JSON_EXTRACT functions | SUPER type (limited) |
| **Zero-copy cloning** | Native (WAP, CI databases) | Not available | Not available |
| **Automatic clustering** | ACS (auto-clustering service) | Partitioning (manual) | Sort keys (manual) |
| **Separation of compute/storage** | Virtual warehouses | Slots (project-level) | Cluster nodes |
| **dbt integration** | Best-in-class adapter | Good | Good |
| **India region** | ap-south-1 (Mumbai) | asia-south1 (Mumbai) | ap-south-1 |

**Decision:** Snowflake wins on zero-copy cloning (critical for WAP deployments) and native semi-structured data handling (delivery tracking, review JSON).

### Why dbt Core (Not dbt platform IDE or Spark)?

dbt Core gives us SQL-first transformations with version control, testing, and documentation built in. The entire team writes SQL - no Spark/Python expertise required. dbt platform is used for orchestration but dbt Core runs locally and in CI.

---

## How this Architecture Scales (dbt Mesh Path)

When the team grows beyond 10 engineers and models exceed ~300, split into a dbt Mesh:

```
Platform Project (producer):
  - Staging models (all source domains)
  - Core intermediate models
  - Shared dimensions (dim_customers, dim_restaurants, dim_cities)
  - Public contracts: { access: public, contract: { enforced: true } }

Finance Project (consumer):
  - ref('platform', 'dim_customers')  ← cross-project ref
  - Finance-specific marts

Operations Project (consumer):
  - ref('platform', 'dim_delivery_partners')
  - Operations-specific marts
```

The patterns in this project are identical regardless - the split is an organizational decision, not a technical one.
