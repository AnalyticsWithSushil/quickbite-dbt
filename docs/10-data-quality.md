# Deliverable 10: Data Quality Framework

---

## Philosophy

Data quality is not a separate step - it's baked into every model. Every column that can break a dashboard has a test. Every business rule that can produce wrong numbers has an assertion.

Our test pyramid:

```
          ▲
         /|\
        / | \
       /  |  \
      / Business\        ← Singular tests (complex SQL assertions)
     /  Rule Tests\         Few tests, high business value
    /──────────────\
   /  Data Contract  \   ← dbt-expectations (distributions, ranges, regex)
  /    Tests          \     Medium volume, catches data drift
 /────────────────────\
/   Generic Tests      \  ← not_null, unique, relationships, accepted_values
/────────────────────────\  Highest volume, automated, fast
```

## Synthetic data expectations

This project uses synthetic/demo data for development and documentation. That means some tests that would be hard contractual failures in production are intentionally softer here.

What stays strict:
- `not_null`
- `unique`
- key `relationships`
- core sanity checks like non-negative amounts and basic plausible ranges

What may be warning-level, opt-in, or profiling-oriented:
- subtotal and reconciliation assertions across independently generated source tables
- operational lifecycle/state-transition assumptions
- sparse enum coverage in support or delivery workflows

A good example is `assert_order_total_matches_items`. In a production-grade source system, that would usually be a meaningful reconciliation assertion. In this synthetic dataset, header-vs-line-item mismatches are widespread, so the test is disabled by default behind `enable_order_reconciliation_test` and should be run only when you explicitly want to inspect that issue.

When reviewing failures in this repo, separate:
1. modeling bugs introduced by dbt logic
2. intentional synthetic-data artifacts in the source layer

---

## Contracts and governed published models

This project now treats selected marts as governed interfaces rather than just convenient tables.

What that means in practice:
- published marts use explicit `group` / `access` settings
- key marts such as `fct_revenue`, `fct_deliveries`, and `fct_customer_orders` enforce model contracts
- numeric columns in contracted marts should use explicit precision/scale where practical

For reviewers, this changes the bar for acceptable edits:
- changing a contracted model's column list or data types is a breaking interface change
- adding a column to a contracted incremental model requires the SQL, YAML contract, and `on_schema_change` behavior to stay aligned
- business-facing history models built on snapshots, such as `fct_payments_history`, should be tested and documented like marts, not treated as temporary helper relations

---



---

## Layer 1: Generic Tests (Schema YAML)

Applied to every model via schema YAML files. These run on every `dbt build` and `dbt test`.

### Pattern: Staging Model Tests

```yaml
# dbt/models/staging/orders/stg_orders.yml
version: 2

models:
  - name: stg_orders
    description: >
      Staging model for raw order data from the QuickBite Transactional system.
      One row per order. Includes light type casting and column renaming only -
      no business logic.
    
    columns:
      - name: order_id
        description: Natural primary key from the source Orders API (UUID).
        data_tests:
          - not_null
          - unique

      - name: customer_id
        description: Foreign key to the Customers source system.
        data_tests:
          - not_null
          - relationships:
              arguments:
                to: ref('stg_customers')
                field: customer_id

      - name: restaurant_id
        description: Foreign key to the Restaurants source system.
        data_tests:
          - not_null
          - relationships:
              arguments:
                to: ref('stg_restaurants')
                field: restaurant_id

      - name: order_status
        description: Current lifecycle status of the order.
        data_tests:
          - not_null
          - accepted_values:
              arguments:
                values:
                  - pending
                  - accepted
                  - preparing
                  - out_for_delivery
                  - delivered
                  - cancelled
                  - refunded

      - name: total_amount
        description: Total order value in rupees including all fees and taxes.
        data_tests:
          - not_null
          - dbt_expectations.expect_column_values_to_be_between:
              arguments:
                min_value: 0
                max_value: 50000

      - name: ordered_at
        description: Timestamp when the customer placed the order (UTC).
        data_tests:
          - not_null

      - name: delivery_fee
        description: Fee charged to the customer for delivery in rupees.
        data_tests:
          - not_null
          - dbt_expectations.expect_column_values_to_be_between:
              arguments:
                min_value: 0
                max_value: 200
```

### Pattern: Mart Model Tests

```yaml
# dbt/models/marts/finance/schema.yml
version: 2

models:
  - name: fct_revenue
    description: >
      Financial fact table: one row per delivered order with all revenue components.
      Grain: order_id. Incremental (merge) on order_id.
    
    config:
      contract:
        enforced: true

    columns:
      - name: order_id
        data_type: varchar
        data_tests:
          - not_null
          - unique

      - name: gross_revenue
        data_type: number
        description: Total order value before any deductions (GMV component).
        data_tests:
          - not_null
          - dbt_expectations.expect_column_values_to_be_between:
              arguments:
                min_value: 0
                strictly: true

      - name: platform_commission
        data_type: number
        description: Revenue earned by QuickBite (percentage of order value).
        data_tests:
          - not_null
          - dbt_expectations.expect_column_values_to_be_between:
              arguments:
                min_value: 0
                max_value: 10000

      - name: order_date
        data_type: date
        data_tests:
          - not_null
```



---

## Layer 2: dbt-expectations Tests (Data Contract Tests)

These tests validate statistical properties, regex patterns, and distributions - things that generic tests can't express.

### Distribution Tests

```yaml
# Validate rating distribution (a sudden shift signals data quality issue)
- name: overall_rating
  data_tests:
    - dbt_expectations.expect_column_mean_to_be_between:
        min_value: 3.5          # Ratings shouldn't average below 3.5
        max_value: 5.0
    - dbt_expectations.expect_column_stdev_to_be_between:
        min_value: 0.5          # Some variance expected
        max_value: 2.0

# Validate delivery time distribution
- name: total_delivery_minutes
  data_tests:
    - dbt_expectations.expect_column_quantile_values_to_be_between:
        quantile: 0.95
        min_value: 20           # 95th percentile should be between 20-120 min
        max_value: 120
        row_condition: "order_status = 'delivered'"
```

### Row Count Tests

```yaml
# Model-level test: validate row count is reasonable
models:
  - name: fct_revenue
    data_tests:
      - dbt_expectations.expect_table_row_count_to_be_between:
          min_value: 100000
      - dbt_expectations.expect_table_row_count_to_equal_other_table:
          compare_model: ref('stg_orders')
          compare_row_condition: "order_status != 'test_order'"
          row_condition: "order_status != 'test_order'"

```

### Column Value Tests

```yaml
# Phone numbers should match Indian format
- name: customer_phone
  data_tests:
    - dbt_expectations.expect_column_values_to_match_regex:
        regex: '^(\+91)?[6-9]\d{9}$'
        row_condition: "customer_phone is not null"

# Email format validation
- name: customer_email
  data_tests:
    - dbt_expectations.expect_column_values_to_match_regex:
        regex: '^[^@]+@[^@]+\.[^@]+$'
        row_condition: "customer_email is not null"
```

### Freshness as a Data Quality Test

```yaml
# Composite test: table must be recent AND have positive row count
models:
  - name: fct_revenue
    data_tests:
      - dbt_expectations.expect_table_row_count_to_be_between:
          min_value: 1
          config:
            where: "ordered_at >= current_date() - 1"
            severity: error
            error_if: ">= 1"
```



---

## Layer 3: Singular Tests (Business Rule Assertions)

These are SQL files in `dbt/tests/` that assert specific business rules. They return rows that violate the rule. If the query returns any rows, the test fails.

### Test 1: Order Total Reconciliation

```sql
-- dbt/tests/assert_order_total_matches_items.sql
-- Business rule: the sum of order item prices must equal the order subtotal
-- (within ±1 rupee tolerance for rounding differences)
-- Fails if any order has a discrepancy > ₹1

select
    o.order_id,
    o.subtotal_amount         as header_subtotal,
    sum(oi.item_subtotal)     as computed_subtotal,
    abs(o.subtotal_amount - sum(oi.item_subtotal)) as discrepancy_amount
from {{ ref('stg_orders') }} as o
inner join {{ ref('stg_order_items') }} as oi
    on o.order_id = oi.order_id
where o.order_status not in ('cancelled', 'test_order')
group by 1, 2
having abs(o.subtotal_amount - sum(oi.item_subtotal)) > 1.0
```

### Test 2: Delivery Time Plausibility

```sql
-- dbt/tests/assert_delivery_time_reasonable.sql
-- Business rule: delivered orders must have delivery time between 1 and 180 minutes
-- Catches data entry errors, timestamp timezone bugs, and CDC ordering issues

select
    order_id,
    ordered_at,
    delivered_at,
    datediff('minute', ordered_at, delivered_at) as delivery_minutes
from {{ ref('stg_orders') }}
where order_status = 'delivered'
  and delivered_at is not null
  and ordered_at is not null
  and (
    datediff('minute', ordered_at, delivered_at) < 1      -- delivered before order placed?
    or datediff('minute', ordered_at, delivered_at) > 180 -- over 3 hours?
  )
```

### Test 3: No Duplicate Payments

```sql
-- dbt/tests/assert_no_duplicate_payments.sql
-- Business rule: each order should have exactly one successful payment
-- Multiple successful payments for the same order = billing bug

select
    order_id,
    count(*) as payment_count,
    sum(payment_amount) as total_charged
from {{ ref('stg_payments') }}
where payment_status = 'success'
group by 1
having count(*) > 1
```

### Test 4: No Orphan Order Items

```sql
-- dbt/tests/assert_no_orphan_order_items.sql
-- Business rule: every order_item must belong to an existing order
-- Orphan items indicate CDC ordering issues or referential integrity failures

select
    oi.order_item_id,
    oi.order_id
from {{ ref('stg_order_items') }} as oi
left join {{ ref('stg_orders') }} as o
    on oi.order_id = o.order_id
where o.order_id is null
```

### Test 5: Revenue Positive for Delivered Orders

```sql
-- dbt/tests/assert_delivered_orders_have_positive_revenue.sql
-- Business rule: delivered orders must have positive total_amount
-- Zero or negative amounts on delivered orders = pricing or refund bug

select
    order_id,
    total_amount,
    order_status
from {{ ref('fct_revenue') }}
where order_status = 'delivered'
  and total_amount <= 0
```

---

## Custom Generic Test: `not_negative`

```sql
-- dbt/macros/05_quality_checks/not_negative.sql
-- Usage in schema.yml:
--   data_tests:
--     - not_negative
-- Fails if any value in the column is < 0

{% test not_negative(model, column_name) %}

select
    {{ column_name }},
    count(*) as failing_rows
from {{ model }}
where {{ column_name }} < 0
group by 1
having count(*) > 0

{% endtest %}
```

---

## Source Freshness Tests

Defined in `_sources.yml` files. These alert when source data is stale.

```yaml
# dbt/models/staging/orders/_sources.yml
sources:
  - name: quickbite_transactional
    freshness:
      warn_after:  { count: 4, period: hour }     # Warn if no new data in 4h
      error_after: { count: 12, period: hour }    # Error if no new data in 12h
    loaded_at_field: _loaded_at                   # Fivetran's load timestamp

    tables:
      - name: orders
        freshness:
          warn_after:  { count: 1, period: hour } # Orders: expect new data every hour
          error_after: { count: 3, period: hour }

      - name: order_items
        # Inherits source-level freshness
```

Run freshness check:
```bash
dbt source freshness
# Output shows status for each source table: PASS / WARN / ERROR
```

---

## Test Severity Levels

```yaml
data_tests:
  - not_null:
      severity: error      # Build fails - this column must never be null
  
  - relationships:
      severity: warn        # Build succeeds but we're notified - orphan rows alert
  
  - dbt_expectations.expect_column_mean_to_be_between:
      severity: warn        # Statistical drift warning (doesn't block deployment)
      warn_if: ">= 1"
      error_if: ">= 100"   # Error only on mass failure
```

---

## Test Execution Strategy

```bash
# Run all tests in CI
dbt test

# Run only data-contract tests (fast - schema YAML tests only)
dbt test --select tag:staging

# Run only business-rule singular tests
dbt test --select test_type:singular

# Run tests for a specific mart
dbt test --select marts.finance

# Run tests excluding slow statistical tests
dbt test --exclude "tag:statistical"

# Source freshness (separate command)
dbt source freshness
```

---

## Elementary Anomaly Detection

```yaml
# Installed via packages.yml (elementary-data/elementary)
# Add to schema.yml for automated anomaly detection

models:
  - name: fct_revenue
    data_tests:
      - elementary.volume_anomalies:
          sensitivity: 3
          time_bucket:
            period: day
            count: 1

      - elementary.freshness_anomalies:
          max_allowed_delay_in_minutes: 90

      - elementary.column_anomalies:
          column_anomalies:
            - total_amount
            - total_delivery_minutes
```

**Note:** Elementary anomaly tests are excluded from CI builds (`--exclude "tag:elementary-tests"`) because they need historical data to establish baselines and produce false positives on small CI datasets. They run only in scheduled preprod/prod builds.

