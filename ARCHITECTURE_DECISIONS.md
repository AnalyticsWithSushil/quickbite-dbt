# Architecture Decision Records (ADR)

A running log of non-obvious technical decisions, the context behind them, alternatives considered, and tradeoffs accepted. Every engineer on the project can understand why the system is built the way it is.

Format: decision ID, date, status, context, decision, alternatives, consequences.

---

## Index

| ID | Title | Status |
|---|---|---|
| ADR-01 | Single dbt project (not dbt Mesh) | Accepted |
| ADR-02 | Intermediate models as ephemeral | Accepted |
| ADR-03 | Merge strategy for order-level incremental models | Accepted |
| ADR-04 | Surrogate keys via SHA-256 hash | Accepted |
| ADR-05 | Source data in separate RAW database | Accepted |
| ADR-06 | PII masking at the staging layer | Accepted |
| ADR-07 | WAP (Write-Audit-Publish) for zero-downtime deployments | Accepted |
| ADR-08 | Slim CI with state:modified+ defer | Accepted |
| ADR-09 | MetricFlow semantic layer over raw mart queries | Accepted |
| ADR-10 | Elementary for observability (not Monte Carlo) | Accepted |
| ADR-11 | dbt platform for orchestration (not Airflow) | Accepted |
| ADR-12 | Microbatch strategy for high-volume payment events | Accepted |
| ADR-13 | Govern published marts with groups, access, and contracts | Accepted |
| ADR-14 | Modernize snapshots to YAML and add ingestion-backed payment history | Accepted |
| ADR-15 | Enable strict static analysis for column-level lineage | Accepted |


---

## ADR-01: Single dbt Project (not dbt Mesh)

**Date:** 2024-01-15  
**Status:** Accepted

### Context

dbt Mesh (multi-project architecture) allows splitting a dbt monorepo into producer/consumer projects with `cross-project ref()`. The existing Theme Park project uses this pattern.

For a food delivery platform, the question is whether the complexity of dbt Mesh is justified.

### Decision

Use a **single dbt project** (`quickbite_food_delivery`) for this platform.

### Alternatives Considered

1. **dbt Mesh (2 projects: platform + analytics)** - more realistic for a 20+ person team
2. **dbt Mesh (domain-per-project: finance, operations, customers)** - extreme isolation, high coordination overhead

### Rationale

- This is a portfolio/showcase project; the audience is small teams and educators, not enterprises with 50+ engineers
- A single project makes lineage, testing, and CI/CD dramatically simpler to understand
- The patterns demonstrated (incremental models, semantic layer, macros, testing) are the same regardless of project count
- dbt Mesh is documented separately in docs/02-architecture.md as "how this would scale"

### Consequences

- All models share a single `dbt_project.yml` and `packages.yml`
- No cross-project `ref()` needed
- Lineage is visible end-to-end in `dbt docs serve`
- If the project grows beyond ~200 models, re-evaluate splitting into domains

---

## ADR-02: Intermediate Models as Ephemeral

**Date:** 2024-01-16  
**Status:** Accepted

### Context

Intermediate models encapsulate business logic that feeds multiple downstream marts. They could be materialized as views, tables, or ephemeral (CTE-inlined at compile time).

### Decision

All intermediate models are materialized as **ephemeral**.

### Rationale

- Ephemeral models never create warehouse objects - zero schema clutter
- Business logic is encapsulated and reusable across marts
- Compile-time inlining means no additional query overhead vs. writing logic directly in marts
- Forces discipline: intermediate models should be pure logic, not queryable artifacts

### Consequences

- Intermediate models cannot be queried directly in Snowflake
- Cannot be targeted individually in CI with `dbt build --select int_orders_enriched`
- Debugging requires using `{{ ref('int_orders_enriched') }}` inside a mart and checking the compiled SQL
- If an intermediate model becomes very large and is referenced by many downstreams, consider materializing it as a view or incremental table

### When to Override

Override to `view` if:
- More than 5 downstream models reference the same intermediate
- The compiled SQL exceeds ~500 lines (readability degrades)
- Query optimization hints need to be applied at the intermediate level

---

## ADR-03: Merge Strategy for Order-Level Incremental Models

**Date:** 2024-01-20  
**Status:** Accepted

### Context

Orders can change state after creation (accepted → preparing → out_for_delivery → delivered or cancelled). A simple append strategy would create duplicate rows as orders are updated. Delete+insert would work but requires a full partition scan.

### Decision

Use **`incremental_strategy: merge`** with `unique_key: order_id` for order-level fact tables.

### Alternatives Considered

1. **append** - creates duplicates, requires deduplication downstream
2. **delete+insert** - simpler but inefficient for partial-partition updates
3. **full refresh** - correct but defeats the purpose of incremental processing

### Rationale

- Merge is the correct strategy when rows can be created and then updated in the source
- Snowflake's MERGE statement handles upserts efficiently
- `updated_at` watermark filters only rows changed since last run, minimizing data scanned
- Late-arriving data (orders updated hours after delivery confirmation) is handled by the merge

### Late-Arriving Data Handling

```sql
{% if is_incremental() %}
    where updated_at >= (
        select dateadd(hour, -3, max(updated_at))  -- 3-hour lookback buffer
        from {{ this }}
    )
{% endif %}
```

The 3-hour buffer accounts for source CDC latency and ensures late-arriving updates are captured.

### Consequences

- Merge requires scanning both the incremental filter in source and the existing table on `order_id`
- For tables with billions of rows, the merge step becomes expensive - mitigate with cluster key on `updated_at`
- Orders that are deleted in the source (rare in food delivery - most are soft-deleted) will not be removed; handle with a `deleted_at IS NOT NULL` filter if needed

---

## ADR-04: Surrogate Keys via SHA-256 Hash

**Date:** 2024-01-18  
**Status:** Accepted

### Context

Source systems use natural keys (UUIDs, auto-increment IDs) that may not be globally unique across systems. Fact tables often need composite keys (e.g., `order_id + item_id` for order items).

### Decision

Generate surrogate keys using `{{ dbt_utils.generate_surrogate_key([...]) }}` which applies an MD5 hash (or SHA-256 for newer dbt_utils versions) over the natural key components.

### Rationale

- Surrogate keys decouple mart primary keys from source system IDs
- Consistent key generation logic via a single macro
- Handles composite keys elegantly without concatenation bugs
- dbt_utils is already a dependency - no additional package needed

### Column Naming Convention

All surrogate keys follow the pattern: `{entity}_{model_suffix}_key`

Examples:
- `order_item_key` in `fct_order_items`
- `customer_key` in `dim_customers`
- `delivery_key` in `fct_deliveries`

### Consequences

- Surrogate keys are not human-readable - always keep the natural key as a separate column
- Key stability: if the input columns change (rare), all downstream keys change too
- Performance: MD5/SHA computation is negligible at modern data warehouse scale

---

## ADR-05: Source Data in Separate RAW Database

**Date:** 2024-01-15  
**Status:** Accepted

### Context

Source data loaded by Fivetran/Airbyte can land in the same Snowflake account as transformed data. The question is whether to use the same database or a separate one.

### Decision

Source data lands in a dedicated `RAW` database, separate from the `ANALYTICS` database where dbt creates all transformed objects.

### Architecture

```
RAW database:
  RAW.QUICKBITE_TRANSACTIONAL.ORDERS
  RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
  ...

ANALYTICS database (dbt writes here):
  ANALYTICS.STAGING.STG_ORDERS
  ANALYTICS.INTERMEDIATE.INT_ORDERS_ENRICHED   (ephemeral, never materialized)
  ANALYTICS.MARTS.FCT_REVENUE
  ...
```

### Rationale

- Clear separation of raw (loader-owned) and transformed (dbt-owned) data
- Simplifies access control: data loaders have WRITE on RAW, READONLY only
- dbt roles have READ on RAW and WRITE on ANALYTICS
- Zero risk of dbt accidentally overwriting raw data

### Consequences

- Source YAML files reference the `RAW` database explicitly via `database: RAW`
- Snowflake data sharing across databases requires proper grants
- Zero-copy cloning for CI must clone both databases

---

## ADR-06: PII Masking at the Staging Layer

**Date:** 2024-01-22  
**Status:** Accepted

### Context

Raw data contains PII: customer phone numbers, email addresses, delivery addresses. These must not be exposed to all users of mart data.

### Decision

Apply PII masking at the **staging layer** using a custom macro `{{ mask_pii(column_name) }}`. Masking is environment-aware - data is unmasked in production for authorized roles, masked everywhere else.

### Macro Behavior

```sql
{% macro mask_pii(column_name) %}
  {% if target.name == 'prod' %}
    {{ column_name }}       -- unmasked in prod (governed by Snowflake RBAC)
  {% else %}
    '***REDACTED***'        -- masked in dev, staging, CI
  {% endif %}
{% endmacro %}
```

### Why Staging (Not Marts)

- Masking in staging creates a clean, safe foundation - downstream models never need to worry about PII
- A single point of enforcement - easier to audit
- Prevents accidental PII exposure in intermediate CTEs

### Consequences

- Developers working locally always see masked data - expected and intentional
- Production access to unmasked PII governed by Snowflake row-access policies + RBAC
- Integration tests using production data snapshots must use anonymized fixtures

---

## ADR-07: WAP (Write-Audit-Publish) for Zero-Downtime Deployments

**Date:** 2024-02-01  
**Status:** Accepted

### Context

Production mart tables are queried by BI dashboards 24/7. A deployment that rebuilds `fct_revenue` takes 15-30 minutes - during which the table is unavailable or partially built.

### Decision

Use the **Write-Audit-Publish (WAP)** pattern for production deployments:

```
1. WRITE: dbt build into a new schema (MARTS_CANDIDATE)
2. AUDIT: run all tests against MARTS_CANDIDATE
3. PUBLISH: swap MARTS_CANDIDATE → MARTS atomically
4. BACKUP: keep previous MARTS as MARTS_PREVIOUS for 24h rollback
```

### Implementation

```bash
# CD pipeline stages:
dbt build --target candidate    # writes to MARTS_CANDIDATE
dbt test  --target candidate    # audits MARTS_CANDIDATE
{{ swap_schemas('MARTS_CANDIDATE', 'MARTS') }}  # atomic swap via custom macro
```

### Consequences

- Zero downtime: dashboards query `MARTS` which always has complete data
- Rollback in seconds: swap `MARTS_PREVIOUS` back to `MARTS`
- Doubles storage cost during the swap window (~30 minutes)
- Requires a `swap_schemas` macro (see `macros/07_zero_downtime/swap_schemas.sql`)

---

---

## ADR-13: Govern Published Marts with Groups, Access, and Contracts

**Date:** 2026-06-20  
**Status:** Accepted

### Context

As the project matured, key marts became shared interfaces for BI, exposures, and semantic definitions. Relying on folder structure alone was no longer enough to communicate ownership or prevent accidental interface drift.

### Decision

Use dbt groups and access configs to distinguish internal platform layers from published domain marts, and enforce contracts on selected published marts.

### Rationale

- `group` and `access` configs make ownership and intended reuse explicit in the DAG
- contracts on published marts catch breaking schema/type changes before deployment
- governed marts raise the quality bar without forcing every internal model to behave like a public interface

### Consequences

- `staging`, `intermediate`, and `utilities` remain reusable inside the project but are not treated as public interfaces
- selected marts such as `fct_revenue`, `fct_deliveries`, and `fct_customer_orders` now behave like governed interfaces
- reviewers must treat contract changes as breaking changes, not routine refactors

---

## ADR-14: Modernize Snapshots to YAML and Add Ingestion-Backed Payment History

**Date:** 2026-06-20  
**Status:** Accepted

### Context

The project originally used legacy SQL snapshot blocks and only tracked customer and restaurant history. Payments lacked a reliable business `updated_at`, but the raw landed source did include `_loaded_at`, which could be used as an ingestion-observed change clock.

### Decision

Move snapshots to YAML definitions in `dbt/snapshots/snapshots.yml`, add `snp_delivery_partners`, keep `snp_payments_check` for business-level state tracking without `updated_at`, and add `snp_payments_ingestion_backfill` plus `fct_payments_history` for backfill-friendly historical analysis.

### Rationale

- YAML-defined snapshots are the current dbt-recommended pattern
- `timestamp` remains the preferred strategy where reliable update columns exist
- `check` is still useful for mutable state without trustworthy update timestamps
- ingestion-backed payment history is the closest valid backfill path available from the current raw source design

### Consequences

- analysts now have an explicit history mart (`fct_payments_history`) instead of querying payment snapshots directly
- payment history semantics are split intentionally: business-state tracking via `snp_payments_check`, ingestion-observed backfill via `snp_payments_ingestion_backfill`
- snapshot docs and architecture docs must describe the difference clearly to avoid misuse


## ADR-08: Slim CI with state:modified+ Defer

**Date:** 2024-02-05  
**Status:** Accepted

### Context

A full `dbt build` across all models takes 45-90 minutes. Running this on every PR is slow, expensive, and frustrating for developers.

### Decision

PR CI uses **slim CI**: only build and test models that have changed (`state:modified+`) by deferring unmodified models to the production manifest.

### Implementation

```yaml
# CI step in GitHub Actions
- name: dbt build (slim CI)
  run: |
    dbt build \
      --select state:modified+ \
      --defer \
      --state ./production-manifest/ \
      --exclude "tag:elementary-tests"
```

### How it Works

1. Download the production manifest artifact from the last successful main build
2. Compare the PR's compiled state against production manifest
3. Build only models where the compiled SQL has changed
4. Defer unmodified upstream models to production - CI references prod data for unchanged tables

### Consequences

- PR CI runs in 5-15 minutes (vs. 45-90 minutes for full build)
- Requires uploading the production manifest as a GitHub Actions artifact after every main push
- CI can miss issues if an unchanged model is affected by an upstream data change (acceptable risk - caught in post-merge tests)
- Developers must not break the production manifest upload - failure means next CI has no state to defer against (falls back to full build)

---

## ADR-09: MetricFlow Semantic Layer

**Date:** 2024-02-10  
**Status:** Accepted

### Context

Without a semantic layer, every BI tool or analyst writes their own `sum(total_amount)` SQL. Metric definitions drift: the Finance team calculates GMV differently than Operations.

### Decision

Define all business metrics in **MetricFlow semantic models** (YAML). BI tools query metrics via the dbt Semantic Layer API - no custom SQL in dashboards.

### Core Metrics Defined

- `gross_merchandise_value` - total order value before discounts
- `net_revenue` - GMV minus refunds, platform promotions
- `average_order_value` - GMV / total orders
- `customer_retention_rate` - cohort-based 30-day retention
- `on_time_delivery_rate` - deliveries within promised window
- `restaurant_acceptance_rate` - orders accepted / orders received

### Consequences

- Single source of truth for all metrics across all BI tools
- Requires dbt platform (MetricFlow server) or self-hosted equivalent
- BI tools need to support the dbt Semantic Layer integration (Tableau, Metabase, Lightdash do)
- Metric changes go through code review like any other dbt change

---

## ADR-10: Elementary for Observability

**Date:** 2024-02-12  
**Status:** Accepted

### Context

Observability options evaluated: Monte Carlo, Acceldata, Soda, dbt platform monitors, Elementary Data.

### Decision

Use **Elementary Data** (open-source) for data observability.

### Why Elementary (Not Monte Carlo/Soda)

| Criterion | Monte Carlo | Soda | Elementary |
|---|---|---|---|
| **Cost** | $$$$ (per-table pricing) | $$ (per-test pricing) | Free (open-source) |
| **dbt Integration** | Good | Good | Native (dbt package) |
| **Snowflake Support** | Yes | Yes | Yes |
| **Anomaly Detection** | ML-based | Rule-based | Statistical |
| **Setup Complexity** | High | Medium | Low |

Elementary is a dbt package - it installs alongside dbt-utils and runs as part of every build. No separate SaaS to configure.

### Consequences

- Elementary schema is created in Snowflake alongside mart schemas
- `elementary.on_run_end()` hook uploads test results after every build
- Column-level anomaly tests excluded from CI builds (they're expensive and produce false positives on small CI datasets)

---

## ADR-11: dbt platform for Orchestration

**Date:** 2024-02-15  
**Status:** Accepted

### Context

Orchestration options: Apache Airflow (self-managed), Astronomer (managed Airflow), dbt platform Jobs, Prefect, Dagster.

### Decision

Use **dbt platform Jobs** for production orchestration.

### Rationale

| Criterion | Airflow | dbt platform |
|---|---|---|
| **Setup** | High (k8s/docker infra) | Zero (SaaS) |
| **dbt Integration** | Via dbt CLI operator | Native |
| **Lineage** | Custom DAG | Built-in from dbt DAG |
| **Observability** | Grafana + custom | Built-in job run history |
| **Cost** | Infra cost + engineer time | Subscription |
| **Fit for small teams** | Overkill | Right-sized |

Airflow would be the right choice for a 10+ person data team with complex inter-system dependencies. For a food delivery analytics platform with primarily dbt workloads, dbt platform Jobs is the right-sized solution.

### Schedule

```
6:00 AM IST  → source freshness check
6:30 AM IST  → staging + intermediate build
7:00 AM IST  → marts build (finance, customers)
7:30 AM IST  → marts build (restaurants, operations)
8:00 AM IST  → elementary anomaly checks
```

---

## ADR-12: Microbatch Strategy for High-Volume Payment Events

**Date:** 2024-02-20  
**Status:** Accepted

### Context

The payments table receives ~500K events per day. A merge strategy on this table (joining by `payment_id`) requires scanning the entire table on each run, which is expensive at scale.

### Decision

Use **microbatch incremental strategy** for `fct_payments`, processing data in hourly batches keyed on `paid_at`.

### Implementation

```yaml
-- dbt_project.yml
models:
  quickbite_food_delivery:
    marts:
      finance:
        fct_payments:
          +materialized: incremental
          +incremental_strategy: microbatch
          +event_time: paid_at
          +begin: '2024-01-01'
          +batch_size: hour
```

### Why Microbatch (Not Merge)

- Snowflake partition pruning on `paid_at` limits data scanned to a single hour's partition
- Payments are immutable after settlement - no need to merge existing rows
- Microbatch provides natural parallelism: hourly batches can run in parallel
- Built-in retry: if the 2 AM batch fails, dbt platform retries only that batch

### Consequences

- Requires dbt 1.9+ (microbatch is GA in 1.9)
- `paid_at` must be a reliable event timestamp (not the load timestamp)
- Late-arriving payments (delayed settlement confirmations) may miss their batch - add a 6-hour lookback window

---

## ADR-15: Enable Strict Static Analysis for Column-Level Lineage

**Date:** 2026-06-28
**Status:** Accepted

### Context

dbt v2 introduced `static_analysis` as a model-level config that controls whether the dbt v2 engine performs SQL analysis before execution. The dbt Power User VS Code extension uses this to render column-level lineage in the LINEAGE tab. Without it, the extension shows node-level lineage only and displays a warning: "Column level lineage is only available for nodes with `static_analysis: strict`."

### Decision

Enable `static_analysis: strict` project-wide by setting it under the `models:` block in `dbt_project.yml`:

```yaml
models:
  quickbite_food_delivery:
    +static_analysis: strict
```

### What This Is Not

`static_analysis` is **not** a `flags:` entry. It is a model config, the same as `+materialized` or `+tags`. Placing it under `flags:` has no effect on column lineage.

### Consequences for SQL Authoring

Strict static analysis requires that all column references be statically resolvable at parse time. Two patterns block lineage:

**1. `select *` in CTEs that feed a ref()**

dbt v2 cannot trace which columns flow through a wildcard into a downstream CTE. Replace with explicit column lists.

```sql
-- before (lineage blocked)
payment_methods as (
    select * from {{ ref('stg_payments') }}
)

-- after (lineage resolved)
payment_methods as (
    select payment_method, payment_id, payment_status,
           payment_amount, gateway_fee, paid_at
    from {{ ref('stg_payments') }}
)
```

**2. `select *, {{ macro }}` in the final SELECT**

When a macro expands the SELECT list (like `add_audit_columns`), dbt v2 cannot enumerate the output columns of the model. This causes "No columns found" in the lineage view. The fix is to enumerate all non-audit columns explicitly before the macro call.

```sql
-- before (output columns unknown — "No columns found")
select
    *,
    {{ add_audit_columns(hash_columns=['customer_id']) }}
from renamed

-- after (all 9 audit columns + business columns are statically known)
select
    customer_id,
    customer_name,
    -- ... all columns from renamed ...
    {{ add_audit_columns(hash_columns=['customer_id']) }}
from renamed
```

This pattern was applied to all 11 staging models and `fct_payments_history` when `static_analysis: strict` was enabled project-wide. Any new model using `add_audit_columns` must follow the explicit-column pattern.

### Cloud Enrichment Warning

The dbt Power User extension may show "Cloud enrichment unavailable: could not match manifest project to a dbt platform project." This is separate from static analysis. It means the extension cannot pull run results and column descriptions from a linked dbt platform project. Local column lineage (derived from the manifest) still works. To enable cloud enrichment, set `dbt.dbtCloudProjectId` in VS Code settings to the numeric project ID from the dbt platform URL.

### Valid Values

| Value | Behavior |
|---|---|
| `baseline` (default) | Catches most errors; allows some unresolvable references |
| `strict` | Full parse before execution; all references must resolve |
| `off` | Skip SQL analysis; use only if dbt v2 cannot parse valid SQL |
