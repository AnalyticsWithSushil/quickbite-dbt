# Deliverable 16: Semantic Layer

The semantic layer in this project is intentionally narrower than the rest of the dbt DAG.

That’s the right design.

Not every mart needs to be exposed semantically. In the current project, the governed semantic surface is centered on revenue/order metrics plus a small set of Python-derived metrics that sit on top of already-modeled marts.

Current semantic files in the repo:

- `dbt/models/semantic/sem_orders.yml`
- `dbt/models/semantic/sem_python_metrics.yml`

---

## What is currently exposed

### 1. Revenue and order metrics

`sem_orders.yml` defines the core business metrics used across finance and top-line reporting:

- `gross_merchandise_value`
- `total_orders`
- `average_order_value`
- `net_platform_revenue`
- `promo_spend`

These metrics are anchored on the order/revenue semantic surface backed by `fct_revenue`.

### 2. Python-derived metrics

`sem_python_metrics.yml` defines higher-level ratio metrics built on Python marts that already exist in the warehouse:

- `repeat_customer_rate_py`
- `customer_retention_90d_rate_py`
- `average_customer_engagement_score_py`
- `restaurants_needing_attention_rate_py`
- `delivery_on_time_rate_py`
- `average_restaurant_health_score_py`

These are not replacements for the core finance metrics. They’re additive, analyst-facing metrics built on curated customer, restaurant, and delivery feature marts.

---

## What is not currently exposed

A few things are intentionally not modeled semantically yet:

- `fct_payments_history`
- `fct_refunds`
- `fct_customer_orders`
- `fct_delivery_sla`
- `fct_restaurant_revenue`

That doesn’t mean they’re low value. It just means the governed semantic contract is currently narrower than the full mart layer.

That’s usually the right call early on. A thin semantic layer is easier to trust than a broad one with half-governed definitions.

---

## Why this design works

Without a semantic layer, every consuming team invents its own metric SQL.

Typical drift looks like this:

```sql
-- Finance version
select sum(gross_revenue) from fct_revenue

-- Ops dashboard version
select sum(total_amount) from orders where order_status = 'delivered'

-- Ad hoc analyst version
select sum(net_revenue) + sum(delivery_fee) from some_export
```

All three can sound reasonable and still disagree.

The current semantic layer fixes that by publishing a small set of trusted definitions first, instead of trying to semantically model the whole warehouse in one shot.

---

## `sem_orders.yml`

This file currently contains metric definitions for the top-line order and revenue layer.

Current metrics in the file:

```yaml
metrics:
  - name: gross_merchandise_value
  - name: total_orders
  - name: average_order_value
  - name: net_platform_revenue
  - name: promo_spend
```

What this file is for:

- top-line revenue reporting
- order-volume reporting
- AOV analysis
- promotion-spend reporting
- keeping the core finance metric vocabulary consistent

What it is not trying to do yet:

- expose every revenue-adjacent dimension
- model payment-state history
- represent all customer or restaurant analytics semantically

That restraint is a good thing. Semantic sprawl creates more governance work than value.

---

## `sem_python_metrics.yml`

This file publishes ratio metrics derived from Python marts.

Current metrics in the file:

```yaml
metrics:
  - name: repeat_customer_rate_py
  - name: customer_retention_90d_rate_py
  - name: average_customer_engagement_score_py
  - name: restaurants_needing_attention_rate_py
  - name: delivery_on_time_rate_py
  - name: average_restaurant_health_score_py
```

These metrics sit on top of marts that are already modeled elsewhere in the project, including:

- customer retention outputs
- customer feature outputs
- restaurant health outputs
- delivery service-level outputs

This is a sensible pattern when the warehouse already contains curated outputs and you want to expose a small number of clean derived KPIs without over-modeling the underlying semantic graph.

---

## How to extend the semantic layer safely

If you add more semantic definitions, keep the bar high.

Add a new semantic metric only when:

- the underlying mart is already stable
- the grain is obvious
- the dimensions are well documented
- the metric is likely to be reused across teams
- there is real risk of business-definition drift without governance

Good candidates for future expansion:

- refund-rate metrics grounded in `fct_refunds`
- SLA trend metrics grounded in `fct_delivery_sla`
- restaurant performance metrics grounded in `fct_restaurant_revenue`
- customer lifecycle metrics grounded in `fct_customer_orders`

Weaker candidates:

- one-off operational calculations
- metrics used by a single dashboard only
- unstable fields still changing in marts

---

## Practical rules for this repo

A few rules are worth keeping explicit:

1. Put core reusable metrics in semantic YAML, not duplicated dashboard SQL.
2. Don’t expose a model semantically just because it exists.
3. Keep the semantic layer thinner than the mart layer.
4. If a metric is controversial, settle it in dbt first, then publish it semantically.
5. Prefer a few trusted metrics over a wide but inconsistent semantic surface.

---

## Validation workflow

When editing semantic-layer files in this repo:

```bash
cd dbt
dbt parse --no-partial-parse
```

If the semantic change depends on mart changes, validate the underlying marts too:

```bash
cd dbt
dbt build --select fct_revenue
```

For Python-derived semantic metrics, validate the source marts before trusting the metric layer.

---

## Current-state summary

Right now the project’s semantic layer is:

- real
- useful
- intentionally limited
- centered on top-line order/revenue metrics plus a few curated Python-derived ratios

That’s a healthier state than the old docs implied. The repo does **not** currently have a broad multi-domain semantic graph covering customers, restaurants, payments, and operations in parallel. It has a narrower governed semantic surface, and the docs should say exactly that.
