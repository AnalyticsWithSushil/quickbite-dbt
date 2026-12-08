# Deliverable 9: Incremental Modeling

This project uses multiple incremental strategies, but the important part is that each one is attached to the right grain and update pattern.

Current incremental models in the repo:

- `fct_revenue` — `microbatch`
- `fct_refunds` — `delete+insert`
- `fct_customer_orders` — `merge`
- `fct_deliveries` — `microbatch`
- `fct_delivery_sla` — `delete+insert`
- `fct_delivery_sla_hourly` — `insert_overwrite`
- `fct_delivery_event_log` — `append`

Other marts like `dim_customers`, `dim_restaurants`, `dim_delivery_partners`, `dim_payment_methods`, `fct_customer_lifetime_value`, and `fct_restaurant_revenue` are materialized as tables because their current size/change pattern doesn’t justify incremental complexity.

---

## Why incremental modeling matters here

The raw transactional domains in this project keep changing after initial ingestion:

- order status progresses over time
- deliveries arrive late or get corrected
- refunds are backfilled after the original order date
- payment-state history is tracked separately from current-state revenue reporting

A full rebuild works for small marts, but it’s the wrong default for high-volume operational facts. The project uses incremental logic where it protects runtime and warehouse cost without making correctness brittle.

Good fit for incremental:

- large fact tables
- mutable rows
- event streams
- time-bucket aggregates that only need recent windows recomputed

Bad fit for incremental:

- small reference dimensions
- models where a daily full rebuild is cheap and simpler
- logic that needs full-history recomputation every run

---

## 1. `fct_revenue` — microbatch

**File:** `dbt/models/marts/finance/fct_revenue.sql`

`fct_revenue` is the primary financial mart in the project. It sits at order grain, carries most of the platform’s revenue reporting fields, and is the backbone for downstream finance and semantic metrics.

Why `microbatch` is the right fit:

- the table is large enough that full refreshes are expensive
- the natural event time is `ordered_at`
- finance queries overwhelmingly filter by date
- late-arriving order updates are expected, so recent windows need controlled reprocessing

This is the highest-value incremental model in the repo because it turns an expensive historical rebuild into bounded date batches while preserving order-level correctness.

Typical pattern in this project:

```sql
{{
    config(
        materialized='incremental',
        incremental_strategy='microbatch',
        event_time='ordered_at',
        begin='2020-01-01',
        batch_size='year',
        lookback=1,
        unique_key='order_id'
    )
}}
```

Why not `merge` here?

You could use `merge`, but at this scale the project benefits from explicit time-windowed processing. `microbatch` keeps rebuilds predictable and aligns with how the table is queried and clustered.

---

## 2. `fct_customer_orders` — merge

**File:** `dbt/models/marts/customers/fct_customer_orders.sql`

`fct_customer_orders` is still order-grain, but it’s a customer-centric mart rather than the core finance surface.

Why `merge` is the right fit:

- one row per `order_id`
- order attributes can change after creation
- the model needs upsert behavior, not append-only behavior
- the business key is stable and easy to merge on

This is the cleanest example in the repo of classic dbt incremental upsert logic: a stable unique key plus a mutable order lifecycle.

Typical shape:

```sql
{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='order_id'
    )
}}
```

Use `merge` when the row grain is stable and you need to replace old values with newer ones.

---

## 3. `fct_deliveries` — microbatch

**File:** `dbt/models/marts/operations/fct_deliveries.sql`

`fct_deliveries` is an operational fact table at delivery grain. It is both large and time-sensitive, and it supports near-realtime operational analysis.

Why `microbatch` is the right fit:

- delivery events are naturally time-series
- recent delivery windows are the only ones that tend to change
- operational reporting benefits from bounded daily recomputation
- the model uses `assigned_at` as the event clock

This is a good example of using `microbatch` outside finance: not because it’s trendy, but because the table is operationally hot and naturally partitionable by time.

---

## 4. `fct_delivery_event_log` — append

**File:** `dbt/models/marts/operations/fct_delivery_event_log.sql`

This model is explicitly append-only. It stores lifecycle events, not mutable current-state rows.

Why `append` is the right fit:

- event rows are additive
- older events should not be updated in place
- the model is designed as a log, not a current-state table
- append avoids unnecessary matching against existing history

This is where `append` actually makes sense. It would be the wrong strategy for orders or deliveries, but it’s a strong fit for event history.

Typical shape:

```sql
{{
    config(
        materialized='incremental',
        incremental_strategy='append'
    )
}}
```

Use append when the model represents immutable events and late corrections are handled as new rows, not rewrites.

---

## 5. `fct_delivery_sla` — delete+insert

**File:** `dbt/models/marts/operations/fct_delivery_sla.sql`

`fct_delivery_sla` is a daily aggregate. The grain is not a single delivery row — it’s one row per `(delivery_date, city_id)`.

Why `delete+insert` is the right fit:

- the model is an aggregate, not a transaction-level fact
- when late deliveries land, the whole day/city bucket needs recomputation
- replacing recent buckets is simpler and safer than trying to surgically update aggregate columns

This is the right mental model for `delete+insert`: recompute a bounded recent slice of an aggregate table and replace it cleanly.

---

## 6. `fct_delivery_sla_hourly` — insert_overwrite

**File:** `dbt/models/marts/operations/fct_delivery_sla_hourly.sql`

This model is the hourly version of the SLA aggregate and is used for tighter operational monitoring.

Why `insert_overwrite` is the right fit:

- the table is partition-like by recent hourly buckets
- recent buckets are routinely recomputed
- overwriting those buckets is operationally cleaner than row-by-row merging

This pattern works well for time-bucket marts where the unit of correction is the bucket, not the individual row.

---

## 7. `fct_refunds` — delete+insert

**File:** `dbt/models/marts/finance/fct_refunds.sql`

Refunds are modeled at `(refund_date, order_id)` grain and are naturally backfilled over recent days.

Why `delete+insert` is the right fit:

- finance only needs a recent refund window reprocessed
- refund rows are small enough that replacing the recent date slice is cheap
- it avoids overcomplicating the model with wider merge logic

This is a good example of choosing the simpler incremental strategy because the correction pattern is narrow and predictable.

---

## How to choose the strategy

Use this project’s rules of thumb:

| Pattern | Best strategy |
|---|---|
| Mutable row at stable business grain | `merge` |
| Immutable event log | `append` |
| Recent date window aggregate recompute | `delete+insert` |
| Time-bucket overwrite model | `insert_overwrite` |
| Large time-series fact with bounded backfill windows | `microbatch` |

---

## Operational guidance

A few practical points matter more than the strategy names themselves:

- Prefer `microbatch` for large order/delivery facts when event time is clean.
- Prefer `merge` when the row grain is stable and you need upserts.
- Don’t force incrementality onto small dimensions just because you can.
- For aggregate marts, favor replacing recent windows over clever partial math.
- Keep the incremental boundary aligned with actual business correction patterns.

---

## Commands

```bash
# Re-parse after config changes
cd dbt
/dbt parse --no-partial-parse

# Validate a finance incremental model
cd dbt
dbt build --select fct_revenue

# Rebuild a customer incremental mart from scratch
cd dbt
dbt build --select fct_customer_orders --full-refresh

# Validate operational incrementals together
cd dbt
dbt build --select fct_deliveries fct_delivery_sla fct_delivery_sla_hourly fct_delivery_event_log
```

The important thing in this repo isn’t that every incremental strategy appears somewhere. It’s that each one is attached to a model whose grain and correction pattern actually justify it.
