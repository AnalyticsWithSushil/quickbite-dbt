# Contributing Guide

This document defines the engineering standards for the QuickBite Food Delivery Analytics Platform. All contributors - including the maintainer - follow these standards to keep the codebase consistent and production-ready.

---

## Table of Contents

1. [Git Workflow](#git-workflow)
2. [Commit Standards](#commit-standards)
3. [Branch Naming](#branch-naming)
4. [Pull Request Process](#pull-request-process)
5. [Model Naming Conventions](#model-naming-conventions)
6. [SQL Style Guide](#sql-style-guide)
7. [Testing Requirements](#testing-requirements)
8. [Documentation Requirements](#documentation-requirements)
9. [Review Checklist](#review-checklist)

---

## Git Workflow

We use **trunk-based development** with short-lived feature branches:

```
1. Create a feature branch from main
2. Make small, focused commits
3. Open a PR against main
4. Pass CI (automated)
5. Get 1 approval (code review)
6. Squash-merge into main
7. Delete the feature branch
```

**Never commit directly to `main`.** Branch protection rules enforce this.

---

## Commit Standards

We use [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<optional-scope>): <short description>

<optional body>

<optional footer>
```

### Types

| Type | When to use |
|---|---|
| `feat` | New model, macro, test, or feature |
| `fix` | Fixing incorrect logic, broken test, data quality issue |
| `chore` | Dependency updates, config changes, non-production files |
| `docs` | Documentation only changes |
| `refactor` | Restructuring without changing behavior |
| `test` | Adding missing tests |
| `ci` | CI/CD workflow changes |
| `perf` | Performance improvements (clustering, materialization changes) |

### Examples

```bash
# Good
git commit -m "feat(finance): add fct_revenue incremental model"
git commit -m "fix(stg_orders): cast order_total to decimal(18,2)"
git commit -m "test(customers): add not_null test on customer_id"
git commit -m "docs(restaurants): add column descriptions for dim_restaurants"
git commit -m "ci: add slim CI with state:modified+ defer"
git commit -m "perf(fct_deliveries): add cluster key on delivered_at"

# Bad - too vague
git commit -m "update model"
git commit -m "fix bug"
git commit -m "WIP"
```

### Local Commit Hygiene

Install and enable `pre-commit` once per clone:

```bash
pip install pre-commit
pre-commit install
```

What runs automatically on every commit:
- trim trailing whitespace
- ensure files end with a newline
- validate YAML syntax
- block accidental large files
- catch merge-conflict markers
- normalize line endings to LF

Before pushing a dbt change, run the smallest meaningful validation for what you touched:

```bash
# model / macro / snapshot changes
cd dbt && dbt build --select +<node_name>+

# schema or project config changes
cd dbt && dbt parse
```

If you want to clean up the whole branch before opening a PR:

```bash
pre-commit run --all-files
```

---

## Branch Naming

Format: `<type>/<ticket-or-description>`

```bash
feature/add-restaurant-mart
feature/JIRA-123-incremental-orders
fix/ltv-calculation-off-by-one
fix/JIRA-456-null-delivery-partner
chore/upgrade-dbt-1.8
docs/add-semantic-layer-docs
ci/add-cd-pipeline
refactor/split-int-orders-enriched
```

---

## Pull Request Process

### Before Opening a PR

- [ ] Validate the path you actually changed:
  - against lightweight fallback data: `dbt build --vars '{"use_seed_data": true}' --exclude source:*`
  - or, preferred for realistic local validation, load generator-backed dev data with `data_generators/orchestrate.py --step dev` and run `dbt build`
- [ ] Run targeted tests for modified nodes and confirm failures are understood
- [ ] If you changed source-facing logic, confirm whether the issue reproduces against generated RAW data or only against small CSV fallback data
- [ ] Verify `dbt docs generate` produces no errors
- [ ] Self-review the diff - would you approve this?


### PR Title

Use the same format as commit messages:

```
feat(finance): add fct_revenue incremental model with merge strategy
fix(stg_orders): handle NULL delivery_partner_id on cancelled orders
```

### PR Description

Use the PR template (`.github/pull_request_template.md`). Fill every section.

### PR Size

- **Ideal:** < 300 lines changed
- **Acceptable:** < 600 lines changed
- **Requires justification:** > 600 lines changed (split if possible)

Single responsibility - one PR solves one problem.

### Review SLA

- Reviewer responds within **1 business day**
- Author addresses comments within **1 business day**
- PRs older than 5 business days without activity are flagged for closure

---

## Model Naming Conventions

### Staging (`stg_`)

```
stg_{source_system}__{entity}
```

Examples:
- `stg_quickbite_transactional__orders`
- `stg_quickbite_customers__customers`

> Note: Double underscore `__` separates source system from entity. This prevents ambiguity when source names contain underscores.

In this project we shorten to `stg_{entity}` since all sources are QuickBite systems, but the double-underscore convention is documented for team awareness.

### Intermediate (`int_`)

```
int_{entity}_{verb}
```

Examples:
- `int_orders_enriched`
- `int_customer_order_history`
- `int_delivery_performance`

The verb describes what the model does to the entity.

### Fact Tables (`fct_`)

```
fct_{business_process}
```

Examples:
- `fct_orders`
- `fct_deliveries`
- `fct_revenue`
- `fct_refunds`

Fact tables contain measurable events and their foreign keys.

### Dimension Tables (`dim_`)

```
dim_{entity}
```

Examples:
- `dim_customers`
- `dim_restaurants`
- `dim_delivery_partners`

Dimension tables contain descriptive attributes used for filtering and grouping.

### Snapshots (`snp_`)

```
snp_{entity}
```
Examples:
- `snp_customers`
- `snp_restaurants`
- `snp_delivery_partners`
- `snp_payments_check`
- `snp_payments_ingestion_backfill`

### Seeds (`seed_`)

```
seed_{reference_data_name}
```

Examples:
- `seed_city_tiers`
- `seed_cuisine_categories`

---

## SQL Style Guide

### General

- Lowercase SQL keywords: `select`, `from`, `where`, `join`
- One column per line in `select` lists
- Trailing commas on the LAST column (Snowflake compatible, avoids Git diff noise on inserts)
- Use CTEs over subqueries - name them semantically
- Never use `select *` in production models (except staging which is aliased immediately)

### CTE Pattern

```sql
with
    -- source CTEs first
    source as (
        select * from {{ source('quickbite_transactional', 'orders') }}
    ),

    -- transformation CTEs
    renamed as (
        select
            order_id,
            customer_id,
            ...
        from source
    ),

    -- final CTE
    final as (
        select
            *,
            current_timestamp() as _dbt_loaded_at
        from renamed
    )

select * from final
```

### Formatting Rules

```sql
-- Joins: explicit join type, table on new line, condition indented
left join {{ ref('stg_restaurants') }} as restaurants
    on orders.restaurant_id = restaurants.restaurant_id

-- Aggregations: function on same line as column
select
    restaurant_id,
    count(distinct order_id) as total_orders,
    sum(total_amount) as gross_revenue,
    avg(delivery_time_minutes) as avg_delivery_time

-- Case statements: each when on its own line
case
    when delivery_time_minutes <= 30 then 'fast'
    when delivery_time_minutes <= 60 then 'standard'
    else 'delayed'
end as delivery_speed_category

-- Date functions: prefer dbt_utils where available
{{ dbt_utils.date_trunc('month', 'ordered_at') }} as order_month
```

### Forbidden Patterns

```sql
-- Never: SELECT * in marts
select * from orders  -- BAD

-- Never: subqueries (use CTEs)
select * from (select * from orders where status = 'delivered')  -- BAD

-- Never: implicit joins
from orders, restaurants where orders.restaurant_id = restaurants.restaurant_id  -- BAD

-- Never: ambiguous column references
select order_id, customer_id from orders join customers using (customer_id)  -- use explicit table prefix
```

---

## Testing Requirements

Every model must have tests. Minimum coverage:

| Test Type | Minimum Requirement |
|---|---|
| `not_null` | All primary keys, all foreign keys |
| `unique` | All primary keys, all surrogate keys |
| `accepted_values` | All status/type/category columns |
| `relationships` | All foreign keys back to their dimension |

### Staging Models

```yaml
columns:
  - name: order_id
    tests:
      - not_null
      - unique
  - name: order_status
    tests:
      - not_null
      - accepted_values:
          values: ['pending', 'accepted', 'preparing', 'out_for_delivery', 'delivered', 'cancelled']
  - name: customer_id
    tests:
      - not_null
      - relationships:
          to: ref('stg_customers')
          field: customer_id
```

### Mart Models

Add business-rule tests using dbt-expectations:

```yaml
- name: total_amount
  tests:
    - dbt_expectations.expect_column_values_to_be_between:
        min_value: 0
        max_value: 100000
        strictly: false
```

### Singular Tests

For complex business rules that can't be expressed as generic tests, use singular SQL tests in `tests/`:

```sql
-- tests/assert_order_total_matches_items.sql
-- Orders where the total doesn't reconcile with line items (tolerance: ±1 rupee)
select
    o.order_id,
    o.total_amount,
    sum(oi.item_subtotal) as computed_total
from {{ ref('stg_orders') }} as o
join {{ ref('stg_order_items') }} as oi on o.order_id = oi.order_id
group by 1, 2
having abs(o.total_amount - sum(oi.item_subtotal)) > 1
```

---

## Documentation Requirements

Every model and column must have a `description`. No exceptions.

### Model Description Format

```yaml
models:
  - name: fct_revenue
    description: >
      One row per order containing all revenue components. 
      This is the primary fact table for the Finance mart and the source of 
      truth for GMV, platform fees, and delivery fee calculations.
      
      Grain: one row per order_id.
      
      Incremental strategy: merge on order_id, updated daily via dbt platform job.
    
    columns:
      - name: order_id
        description: Surrogate primary key - SHA-256 hash of raw order_id from the transactional source.
```

### Column Description Standards

- Explain WHAT the column means in business terms (not technical terms)
- Note any transformations applied (e.g., "converted from paise to rupees")
- Document NULLability semantics ("NULL when order was cancelled before assignment")
- Reference related columns or models where relevant

---

## Review Checklist

When reviewing a PR, verify all of the following:

### SQL Quality
- [ ] No `select *` in production models
- [ ] All CTEs are semantically named
- [ ] No subqueries - CTEs only
- [ ] Joins are explicit (no implicit cross joins)
- [ ] Column references are unambiguous

### dbt Patterns
- [ ] Staging models are views, marts are tables, intermediate is ephemeral
- [ ] `{{ source() }}` used only in staging, `{{ ref() }}` everywhere else
- [ ] Incremental models have correct `unique_key` and `updated_at` logic
- [ ] No hardcoded schema or database names - use `{{ target.schema }}`

### Testing
- [ ] Primary keys have `not_null` + `unique`
- [ ] Foreign keys have `relationships` tests
- [ ] Status/type columns have `accepted_values`
- [ ] New marts have at least one singular test

### Documentation
- [ ] Model has a `description` in schema.yml
- [ ] All columns have descriptions
- [ ] Business logic comments in SQL for non-obvious transformations

### Performance
- [ ] Incremental models have appropriate `cluster_by` if row count > 10M
- [ ] No cartesian joins (verified by explain plan or row count assertions)
- [ ] Ephemeral models are not used as sources of truth by multiple downstreams

### Security
- [ ] PII columns use the `{{ mask_pii() }}` macro
- [ ] No hardcoded credentials, passwords, or API keys
- [ ] Sensitive seeds are not committed with actual PII data
