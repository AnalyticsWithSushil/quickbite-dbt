# Deliverable 14: Pull Request Process - Real Company Workflow

A realistic end-to-end PR lifecycle for a data engineering team, including the feature branch, PR description, reviewer comments, requested changes, and final approval.

---

## Scenario: Adding the Finance Mart (fct_revenue)

### Step 1: Create the Feature Branch

```bash
$ git checkout main
$ git pull origin main
$ git checkout -b feature/QUICKBITE-142-add-finance-mart

# Work begins...
$ git add dbt/models/marts/finance/fct_revenue.sql
$ git commit -m "feat(finance): add fct_revenue incremental model with merge strategy"

$ git add dbt/models/marts/finance/schema.yml
$ git commit -m "test(finance): add not_null, unique, dbt-expectations tests for fct_revenue"

$ git add docs/finance-mart-runbook.md
$ git commit -m "docs(finance): add fct_revenue runbook with incremental strategy explanation"

$ git push origin feature/QUICKBITE-142-add-finance-mart
```

---

### Step 2: Open the Pull Request

**PR Title:**
```
feat(finance): add fct_revenue incremental mart for revenue reporting
```

**PR Description** (using the template):

```markdown
## What does this PR do?

Adds `fct_revenue`, the primary fact table for the Finance mart. This is the
source of truth for GMV, platform commission, delivery fee revenue, and net
revenue calculations.

Related ticket: QUICKBITE-142

## Why is this change needed?

The Finance team currently calculates GMV from two different sources:
1. A manual Looker extract that double-counts cancelled orders
2. A Python script that doesn't include promotional discounts

This model provides a single, tested, version-controlled definition.

## Changes made

- `dbt/models/marts/finance/fct_revenue.sql` - new incremental model (merge on order_id)
- `dbt/models/marts/finance/schema.yml` - data tests: not_null, unique, dbt-expectations range checks

- `dbt/models/marts/finance/dim_payment_methods.sql` - supporting dimension
- `docs/finance-mart-runbook.md` - operational guide for the Finance team

## How to test

```bash
# Full refresh to verify correctness on historical data
dbt build --select fct_revenue --full-refresh

# Incremental run to verify watermark logic
dbt build --select fct_revenue

# Compare results to Finance team's manual extract (expected: ±0.5% variance)
dbt run-operation compare_revenue_sources
```

## Model statistics (from my dev run)

- Row count: 4.2M orders (full refresh)
- Build time: 38 seconds (full refresh), 4 seconds (incremental)
- Test results: 12/12 tests passing

## Checklist

- [x] `dbt build --select fct_revenue` passes locally
- [x] `dbt test --select fct_revenue` passes with 0 failures
- [x] Incremental logic tested (built twice, row count stable on second run)
- [x] All new columns have descriptions in schema.yml
- [x] PII columns are masked via `{{ mask_pii() }}`
- [x] Cluster key added: `cluster_by = ['order_date', 'city_id']`
- [x] ARCHITECTURE_DECISIONS.md updated (ADR-03: Merge strategy)

## Lineage

stg_orders ──┐
              ├── int_orders_enriched ──→ fct_revenue
stg_payments ─┘
```

---

### Step 3: Automated CI Runs

CI kicks off immediately after the PR is opened:

```yaml
# GitHub Actions output (from ci.yml):

✅ dbt-ci / dbt-parse        (2s)  - PASSED
✅ dbt-ci / dbt-compile      (12s) - PASSED
✅ dbt-ci / dbt-build        (48s) - PASSED (state:modified+ - built 3 models)
✅ dbt-ci / dbt-test         (22s) - PASSED (12 tests, 0 failures)
✅ dbt-ci / source-freshness (8s)  - PASSED
```

---

### Step 4: Reviewer Comments

**Reviewer: Priya (Senior Analytics Engineer)**

---

**Comment on `fct_revenue.sql`, line 47:**

```sql
-- Original code:
where updated_at >= (
    select max(updated_at) from {{ this }}
)
```

> **Priya:** The watermark here doesn't have a buffer. If a Fivetran sync completes at 11:58 PM and the dbt run starts at 11:59 PM, the order updated at 11:57 PM might not be included in either the previous run (already past watermark) or this run (just outside watermark due to clock skew). We got burned by this on the Theme Park project - I'd recommend adding a 3-hour buffer.
>
> ADR-03 documents the reason. See the existing `fct_deliveries` model for the pattern.

---

**Comment on `schema.yml`, line 23:**

```yaml
# Original:
- name: gross_revenue
  description: Order revenue.
```

> **Priya:** The description needs to be more precise. "Order revenue" doesn't tell me: does this include promos? Delivery fees? Cancellation fees? This column drives the board-level GMV calculation - the description should leave zero ambiguity.
>
> Suggest:
> ```yaml
> description: >
>   Total order value before any deductions, equal to the sum of item prices
>   plus the delivery fee and platform fee. Does NOT include promotional discounts
>   (see net_revenue for discount-adjusted figure). Equal to GMV at the order level.
> ```

---

**Comment on `fct_revenue.sql`, line 89:**

```sql
-- Original:
left join dim_payment_methods as pm
    on orders.payment_method_id = pm.payment_method_id
```

> **Priya:** `dim_payment_methods` is a small lookup table - do we need a full join here? If a new payment method appears in orders that isn't in `dim_payment_methods` yet, this left join silently produces NULLs in the payment method name. Can we add a `relationships` test on `payment_method_id` to catch this?

---

**Comment on `schema.yml` (model level):**

> **Priya:** Missing a `grain` statement in the model description. Best practice is to explicitly state the grain so future readers don't have to reverse-engineer it from the unique key.
>
> Add: `Grain: one row per order_id.`

---

### Step 5: Author Addresses Comments

**Commit: `fix(finance): address PR review comments from Priya`**

Changes:
1. Added 3-hour watermark buffer (`dateadd(hour, -3, max(updated_at))`)
2. Updated `gross_revenue` column description with full business definition
3. Added `relationships` test for `payment_method_id` → `dim_payment_methods`
4. Added grain statement to model description

Reply to Priya:

> @Priya - all four comments addressed. On the payment method join: I've kept the LEFT JOIN (there are ~200 orders where payment_method_id is NULL because the payment failed before gateway assignment), but added the `relationships` test with `severity: warn` so we're alerted if new unmatched IDs appear. Let me know if that's sufficient or if you'd prefer `severity: error`.

---

### Step 6: Follow-up Review

**Priya responds:**

> ✅ Watermark buffer - looks good. The 3-hour window matches the pattern used in fct_deliveries.
>
> ✅ Description - much clearer. The "Does NOT include promotional discounts" is exactly the kind of thing that prevents Finance team confusion.
>
> ✅ Relationships test - `severity: warn` is the right call given the known NULLs. Leave a note in the column description: "NULL for orders where payment failed before gateway assignment."
>
> ✅ Grain statement - perfect.
>
> One small thing before I approve: the `cluster_by` in the config uses `order_date` but the column in the model is `ordered_at::date`. These need to match or Snowflake will silently create a non-clustered table. Either alias `ordered_at::date as order_date` in the model, or change the cluster key to `ordered_at::date`.

---

### Step 7: Final Fix + Approval

**Commit: `fix(finance): align cluster key with column alias`**

```sql
-- Fixed: added explicit alias that matches cluster_by
ordered_at::date as order_date,
```

---

**Priya approves:**

> ✅ **Approved.** Great work. The incremental logic is solid, tests are comprehensive, and the descriptions are production-quality. The Finance team is going to love having this as a single source of truth.
>
> One note for future PRs: the runbook in docs/ is excellent - please do the same for the Customer mart when you build it.

---

### Step 8: Merge

```bash
# GitHub: Squash and merge (squash into single commit)
# Commit message: "feat(finance): add fct_revenue incremental mart for revenue reporting (#47)"

# Branch automatically deleted after merge
```

**Post-merge:**
- CD pipeline triggers (requires manual approval in GitHub)
- dbt build runs in the preprod environment
- After preprod validation, the Finance team demos the new mart
- Production deployment is approved and promoted separately

---

## PR Review Checklist Template

```markdown
## Reviewer Checklist

### SQL Quality
- [ ] No SELECT * in production models
- [ ] Joins are explicit with aliases
- [ ] CTEs are semantically named
- [ ] No subqueries - CTEs only

### dbt Patterns
- [ ] Staging uses source(), marts use ref()
- [ ] Materialization matches layer (view/ephemeral/table)
- [ ] Incremental unique_key is correct
- [ ] Watermark has a buffer (not just max())

### Testing
- [ ] Primary keys: not_null + unique
- [ ] Foreign keys: relationships test
- [ ] Status columns: accepted_values
- [ ] Business rules: at least one singular test

### Documentation
- [ ] Model has grain in description
- [ ] All columns have descriptions
- [ ] PII columns noted as such
- [ ] ADR updated if architectural decision made

### Performance
- [ ] Cluster key added for tables > 10M rows
- [ ] No cartesian joins
- [ ] Incremental builds faster than full refresh on dev data
```
