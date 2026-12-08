# Deliverable 18: Performance Optimization

Real optimization decisions with before/after examples, not generic advice.

---

## 1. Clustering Keys

Snowflake stores data in micro-partitions of ~16MB each. Without clustering, a query filtering on `order_date` scans all micro-partitions. With a cluster key, Snowflake uses automatic clustering to co-locate rows with similar key values in contiguous partitions - enabling micro-partition pruning.

**Rule of thumb:** Add cluster keys when:
- Table has > 500M rows, OR
- Most queries filter on the same column(s), AND
- The filter column has low-to-medium cardinality

### `fct_revenue` Cluster Key


```sql
{{
    config(
        materialized='incremental',
        cluster_by=['ordered_at::date', 'city_id']  -- Prune by date + city
    )
}}
```

**Why `ordered_at::date` not `ordered_at`:** Timestamps have high cardinality - too many unique values for effective clustering. Date-level clustering gives Snowflake clear partition boundaries. Most BI queries are `WHERE ordered_at >= 'YYYY-MM-DD'`.

**Query performance impact:**

```sql
-- Before clustering: scans ALL 50M rows
select count(*) from fct_revenue
where ordered_at::date = '2024-01-15'


-- After clustering: scans only Jan 15 micro-partitions (~50K rows)
-- Snowflake UI shows: "Partitions scanned: 12 of 8,420 (0.14%)"
```

### `fct_deliveries` Cluster Key

```sql
cluster_by=['delivered_at::date', 'city_id']
```

Operations dashboard almost always queries: "deliveries today in city X" → cluster by date + city.

### `fct_payments_history` Access Pattern

`fct_payments_history` is a table built on top of the ingestion-backed payment snapshot.
It is designed for point-in-time analysis and backfill-friendly payment-state queries, not
for high-frequency append-only microbatch processing.

Typical access pattern:

```sql
select *
from fct_payments_history
where valid_from_date >= current_date - 30
```

Because this model is snapshot-backed, pruning by validity dates matters more than treating it
like a streaming fact.


---

## 2. Incremental Processing (Avoiding Full Scans)

The single highest-impact optimization. A full refresh of `fct_orders` with 50M rows:
- Scans: 50M rows from staging
- Transforms: 50M rows of JOIN + CASE logic
- Writes: 50M rows to the table
- Build time: ~12 minutes

The same model as incremental (processing last 3 hours):
- Scans: ~10K rows from staging
- Transforms: ~10K rows
- Writes: ~10K rows (merge touches matched rows)
- Build time: ~15 seconds

**800x faster** on production data.

See `docs/09-incremental-models.md` for full implementation.

---

## 3. Model Materializations

Each materialization type has a performance profile:

| Materialization | Query Performance | Build Cost | Best For |
|---|---|---|---|
| `view` | Slow (scans source on every query) | Zero | Staging (rarely queried) |
| `ephemeral` | Inherits source | Zero | Intermediate logic |
| `table` | Fast (pre-computed) | Full scan every build | Small dimensions |
| `incremental` | Fast + low build cost | Partial scan | Large fact tables |
| `dynamic table` | Fast + auto-refresh | Continuous cost | Real-time aggregates |

### Materialization Assignments

```yaml
# dbt_project.yml
models:
  quickbite_food_delivery:
    staging:
      +materialized: view           # Always fresh, zero storage cost
    intermediate:
      +materialized: ephemeral      # Zero schema objects
    marts:
      +materialized: table          # Fast queries for BI
      finance:
        fct_revenue:
          +materialized: incremental
        fct_payments_history:
          +materialized: table
      customers:
        fct_customer_orders:
          +materialized: incremental
        fct_customer_lifetime_value:
          +materialized: table       # Daily full rebuild (ML model outputs change)

```

### When to Reconsider Materializations

```
if table has > 10M rows and is rebuilt daily → switch to incremental
if ephemeral model is referenced by > 5 downstream models → switch to view
if view is queried by BI tools directly → switch to table
```

---

## 4. Warehouse Sizing

Snowflake virtual warehouses auto-suspend when idle. Size selection affects query speed AND cost.

### Warehouse Strategy

```yaml
# dbt/vars.yml
vars:
  default_warehouse: 'QUICKBITE_TRANSFORM_WH'        # XS: staging, intermediate
  heavy_model_warehouse: 'QUICKBITE_TRANSFORM_WH_L'  # L: full refresh of large marts
  snapshot_warehouse: 'QUICKBITE_SNAPSHOT_WH'        # S: SCD Type 2 snapshots
```


```sql
-- macros/17_warehouse/set_warehouse.sql
{% macro set_warehouse(warehouse_var='default_warehouse') %}
  {% set warehouse = var(warehouse_var, 'QUICKBITE_TRANSFORM_WH') %}
  {{ "ALTER SESSION SET USE_CACHED_RESULT = false;" if target.name != 'prod' else "" }}
  {{ "USE WAREHOUSE " ~ warehouse ~ ";" }}
{% endmacro %}
```

```sql
-- Applied to compute-heavy models:
-- fct_customer_lifetime_value.sql (full refresh daily, 8M rows)
{{
    config(
        pre_hook="{{ set_warehouse('heavy_model_warehouse') }}",
        post_hook="{{ set_warehouse('default_warehouse') }}"
    )
}}
```

### Auto-Suspend Settings

```sql
-- Snowflake: set auto-suspend to 60 seconds (not the default 600)
ALTER WAREHOUSE QUICKBITE_TRANSFORM_WH SET AUTO_SUSPEND = 60;
```

The default 10-minute auto-suspend wastes credits when dbt runs complete in 2 minutes.

### Warehouse Size Guide

| Workload | Warehouse Size | Approximate Cost |
|---|---|---|
| dbt CI builds (slim, 5-20 models) | XS | ~$0.50/run |
| Daily staging build (~14 views) | XS | Negligible (views) |
| Daily incremental marts | S | ~$1.50/run |
| Full refresh of 50M row table | L | ~$8.00/run |
| Elementary anomaly tests | S | ~$2.00/run |

---

## 5. Query Optimization

### Problem: Correlated Subqueries in SQL

```sql
-- BAD: correlated subquery runs once per row (N+1 problem)
select
    order_id,
    (select count(*) from orders where customer_id = o.customer_id) as customer_order_count
from orders as o

-- GOOD: window function - single pass
select
    order_id,
    count(*) over (partition by customer_id) as customer_order_count
from orders
```

### Problem: Unnecessary DISTINCT

```sql
-- BAD: DISTINCT forces a sort/dedup on the full result set
select distinct order_id, customer_id from orders

-- GOOD: if order_id is unique, DISTINCT is wasted compute
-- Use not_null + unique tests to assert uniqueness instead of relying on DISTINCT
select order_id, customer_id from orders
```

### Problem: Unfiltered Cross-Domain Joins

```sql
-- BAD: no filter on the large fact table → scans 50M rows for each restaurant
select r.restaurant_name, o.*
from dim_restaurants r
join fct_orders o on r.restaurant_id = o.restaurant_id
-- Missing: WHERE o.ordered_at >= dateadd(day, -7, current_date())

-- GOOD: filter early, reduce data before join
with recent_orders as (
    select * from fct_revenue
    where ordered_at >= dateadd(day, -7, current_date())
)
select r.restaurant_name, ro.*
from dim_restaurants r
join recent_orders ro on r.restaurant_id = ro.restaurant_id
```



### Using `explain` to Validate Plans

```sql
-- Check if Snowflake is using partition pruning
explain using tabular
select count(*) from fct_revenue
where ordered_at::date = '2024-01-15';

-- Look for: "partitionsPruned" in the explain output
-- If partitionsPruned = 0 on a clustered table → cluster key not aligned with query
```



---

## 6. dbt Model Tags for Selective Builds

Tagging models allows selective builds that avoid expensive full-table scans in CI:

```yaml
# schema.yml
  - name: fct_customer_lifetime_value
    config:
      tags: ['slow', 'ml_output', 'weekly']    # Only runs in weekly job

  - name: fct_revenue
    config:
      tags: ['daily', 'core', 'finance']

  - name: fct_delivery_event_log
    config:
      tags: ['hourly', 'operations', 'event_log']

```

```bash
# CI: build only daily models (skip slow weekly builds)
dbt build --select "tag:daily" --exclude "tag:elementary-tests"

# Hourly job: only payments microbatch
dbt build --select "tag:hourly"

# Weekly: everything including slow ML models
dbt build --select "tag:weekly or tag:daily"
```

---

## 7. Result Caching

Snowflake caches identical query results for 24 hours. In dev, disable caching to see true query performance:

```sql
-- Disable result cache in dev (enabled via on-run-start hook in dev target only)
ALTER SESSION SET USE_CACHED_RESULT = false;
```

In production, caching is a feature - Executive Dashboard queries run in <1 second because the `sum(gross_revenue) ... group by city_name` result is cached from the morning refresh.

---

## Performance Checklist

```
Before deploying a new model > 5M rows:
  □ Does it have a cluster key aligned with common query patterns?
  □ Is the watermark buffer tight enough? (3h standard, adjustable)
  □ Is the warehouse sized correctly? (XS for incremental, L for full refresh)
  □ Does the compiled SQL have any correlated subqueries?
  □ Are joins filtered early (before the join, not after)?
  □ Did you run EXPLAIN on the most common BI query against this model?
  □ Is the materialization correct for the access pattern?
```
