# Deliverable 12: Documentation Strategy

Documentation in dbt is code - it's version-controlled, reviewed in PRs, and serves multiple audiences simultaneously.

---

## Documentation Levels

### 1. Model-Level Descriptions (schema YAML)

Every model has a business-context description. The format is standardized:

```yaml
models:
  - name: fct_revenue
    description: >
      [What it is - one sentence business definition]

      [Grain - explicit statement of what one row represents]

      [Incremental strategy - if applicable]

      [Key notes - gotchas, relationships, limitations]
```

**Example (fct_revenue):**
```yaml
description: >
  Primary financial fact table. One row per order with all revenue components.
  This is the source of truth for GMV, net revenue, platform commission,
  and delivery fee revenue calculations.

  Grain: one row per order_id.

  Incremental strategy: merge on order_id. Updated daily by dbt platform job.

  Note: promotional discounts from restaurant-funded promos are NOT deducted
  from net_revenue here - they appear in the restaurant's commission line.
```

### 2. Column-Level Descriptions

Every column must have a description. Standard requirements:

- **What it means in business terms** (not SQL terms)
- **Units** if numeric ("in rupees", "in minutes")
- **Nullability semantics** ("NULL when order was cancelled before assignment")
- **Transformations applied** ("converted from paise to rupees at source")
- **Related fields** ("see promo_discount_amount for the deducted value")

```yaml
columns:
  - name: platform_commission
    description: >
      QuickBite's commission earned from the restaurant for this order.
      Calculated as total_amount × restaurant.commission_rate.
      Commission rate varies by restaurant tier: Platinum=18%, Gold=20%, Silver=22%, Bronze=25%.
      NULL for cancelled orders where commission was never earned.
```

### 3. Source-Level Descriptions

Every source block includes:
- What system it comes from
- Who owns it (Fivetran, Airbyte, custom)
- Data quality notes (known issues, caveats)
- Freshness SLA

```yaml
sources:
  - name: quickbite_payments
    description: >
      Payment events from Razorpay gateway, consumed via Kafka.
      High-volume: ~500K events/day. Payment confirmations can arrive 4-6 hours
      late for UPI and net banking methods - handled by 6-hour lookback in fct_payments.
      Contains financial data governed by RBI payment data retention rules (5 years).
```

## Local data modes in docs

When writing setup or workflow documentation for this repo, distinguish between the two supported local data paths:

- **CSV seed fallback**
  - uses `dbt seed` plus `--vars '{"use_seed_data": true}'`
  - good for quick demos or when `RAW.*` is unavailable
  - small and intentionally not the primary realism path

- **Generator-backed dev RAW data**
  - uses `data_generators/orchestrate.py --step dev`
  - preferred for realistic local validation because it populates `RAW.*` with FK-consistent development data
  - run dbt normally afterward with `use_seed_data: false`

Docs should not imply that manually enlarging `dbt/seeds/raw_*.csv` is the preferred way to simulate production-like scale.

## Snapshot and historical-state documentation

When documenting snapshots in this repo, distinguish between three patterns:

- **Timestamp snapshots over stable mutable dimensions**
  - examples: `snp_customers`, `snp_restaurants`, `snp_delivery_partners`, `snp_support_tickets`
  - use when the staging model exposes a reliable `updated_at`

- **Check snapshots over mutable state without a reliable update timestamp**
  - example: `snp_payments_check`
  - use explicit `check_cols`; never use `check_cols: all`

- **Backfill-friendly ingestion snapshots**
  - example: `snp_payments_ingestion_backfill`
  - source directly from the raw landed table and use the ingestion timestamp as the change clock
  - document clearly that this captures history as observed in warehouse landing, not pre-landing source history

When a snapshot becomes part of the analyst-facing surface area, prefer documenting a downstream model on top of it rather than asking analysts to query snapshot internals directly. In this repo, `fct_deliveries`, `fct_restaurant_revenue`, and current-state dimensions already do this. `snp_support_tickets` is a valid exception for operational investigation because point-in-time ticket state is itself part of the workflow being documented.

Also distinguish between two downstream modeling patterns:

- **point-in-time marts**
  - use snapshot validity windows to select the dimension row valid at the business event timestamp
  - examples in this repo: `fct_deliveries` with `snp_delivery_partners`, `fct_restaurant_revenue` with `snp_restaurants`

- **current-state marts**
  - use the current snapshot row when the business meaning is explicitly "what is true now?"
  - examples in this repo: `dim_customers`, `dim_restaurants`, `dim_delivery_partners`, `fct_customer_lifetime_value`


---


---

## Exposures


Exposures document downstream consumers of dbt models - dashboards, ML pipelines, and reports.

```yaml
# dbt/models/exposures.yml

version: 2

exposures:
  - name: executive_dashboard
    label: Executive Dashboard
    type: dashboard
    maturity: high
    url: "https://metabase.quickbite-analytics.internal/dashboard/1"
    description: >
      Board-level dashboard showing GMV, revenue, MAU, retention, and city breakdown.
      Refreshed daily at 8 AM IST. Consumed by CEO, CFO, and investors.
    owner:
      name: Sushil
      email: sushil@quickbite-analytics.internal
    depends_on:
      - ref('fct_revenue')
      - ref('fct_customer_orders')
      - ref('fct_delivery_sla')

  - name: support_operations_console
    label: Support Operations Console
    type: application
    maturity: medium
    url: "https://metabase.quickbite-analytics.internal/applications/support-operations"
    description: >
      Internal CX operations workflow for monitoring ticket backlog, assignment,
      response and resolution SLA, and historical ticket state during escalations.
    owner:
      name: Sushil
      email: sushil@quickbite-analytics.internal
    depends_on:
      - ref('stg_support_tickets')
      - ref('snp_support_tickets')

  - name: churn_ml_pipeline
    label: Customer Churn Prediction Pipeline
    type: ml
    maturity: medium
    description: >
      Snowpark ML pipeline that trains a churn prediction model on customer order history.
      Reads from fct_customer_lifetime_value and writes predicted scores back to Snowflake.
    owner:
      name: DS Team
      email: data-science@quickbite-analytics.internal
    depends_on:
      - ref('fct_customer_lifetime_value')
      - ref('fct_customer_orders')
```

### Exposure guidance for this repo

- Prefer exposing **business-facing marts** when they exist.
- It is acceptable for an exposure to depend on a staging model plus snapshot when the workflow is genuinely operational and point-in-time history is the product surface.
- Keep exposure names in `snake_case`, use a human-readable `label`, and include `owner` plus `depends_on` every time.
- Use `application` for internal tools and operational consoles, not just dashboards.

---

## Commit-hygiene documentation

Repo workflow docs should assume lightweight local enforcement via `pre-commit`.

```bash
pip install pre-commit
pre-commit install
pre-commit run --all-files
```

Document the hook behavior in process docs, not dbt config docs:
- trailing whitespace cleanup
- end-of-file newline enforcement
- YAML validation
- merge-conflict marker detection
- large-file guard
- line-ending normalization

---

## dbt Docs Serve

Run locally to explore lineage, model descriptions, and test coverage:

```bash
cd dbt
dbt docs generate    # Builds catalog.json + manifest.json
dbt docs serve       # Opens http://localhost:8080
```

What you get:
- **DAG viewer** - click any model to see its lineage
- **Model page** - description, columns, test results
- **Source freshness** - last loaded time for every source
- **Exposure map** - which dashboards and applications depend on which models
- **Snapshot history context** - historical lineage for mutable entities documented in the graph

---
