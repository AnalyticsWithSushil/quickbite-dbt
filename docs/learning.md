# Learning Notes — dbt MCP, dbt/file tools, and project fixes

This document captures the practical lessons from the working session in this repo.

It covers:
- what `mcp__dbt_index__node`, `mcp__dbt_index__status`, and `mcp__dbt_index__search` are typically used for
- what tools are actually available in this workspace
- how to translate common `dbt_index` workflows into dbt CLI + file-tool workflows
- what was changed in this project and why
- validation patterns that worked well

---

## 1. What `mcp__dbt_index__node/status/search` are for

These are usually **dbt project index / metadata lookup tools**.

### `mcp__dbt_index__status`
Use this for a **project snapshot**.

Typical use cases:
- confirm the project is indexed
- get counts of models, tests, sources, macros
- see whether the index is fresh or stale
- get a quick inventory of what exists in the project

Mental model:
- **status = what is in the project?**

### `mcp__dbt_index__node`
Use this for **one dbt node at a time**.

Typical use cases:
- inspect one model, source, seed, snapshot, or test
- retrieve node metadata
- inspect parents / children
- look at path, docs, config, columns, lineage, resource type

Mental model:
- **node = tell me about this one thing**

### `mcp__dbt_index__search`
Use this to **find resources in the index**.

Typical use cases:
- search by model name
- search for tests tied to a model
- find nodes by path or metadata
- answer questions like “where is this defined?” or “what matches this pattern?”

Mental model:
- **search = help me find the thing**

---

## 2. What tools are available here instead

In this workspace, the `mcp__dbt_index__*` tools were not available.

The reliable replacement stack was:

### dbt tools
These execute dbt or dbt-related workflows.

- `invoke_dbt`
- `run_autofix`

Typical uses:
- `dbt ls`
- `dbt build`
- `dbt test`
- `dbt show`
- `dbt compile`
- `dbt deps`
- `dbt parse`
- `dbt-autofix`

### file tools
These inspect or modify the repo directly.

- `read_file`
- `grep`
- `find_files`
- `list_directory`
- `edit_file`
- `delete_file`

Typical uses:
- read SQL, YAML, and macro files
- find `ref()` usage
- find model docs in schema YAML
- inspect package pins or project config
- edit models/tests/docs directly

### shorthand definition
When we said **“dbt/file tools”**, we meant:
- **dbt execution tools** for inventory and validation
- **file inspection/edit tools** for exact repo content

---

## 3. `dbt_index` workflow → replacement workflow in this repo

| Goal | `dbt_index` style | Replacement here |
|---|---|---|
| Project snapshot | `status` | `dbt ls --resource-type model`, `dbt ls --resource-type test` |
| Find one resource | `search` | `dbt ls --select ...`, `grep`, `find_files` |
| Inspect a node | `node` | `read_file` on SQL + YAML, sometimes `dbt compile --select ...` |
| Find tests for a model | `node` / `search` | inspect schema YAML with `grep` / `read_file`, or run `dbt test --select model_name` |
| Find downstream refs | `search` | `grep("ref\\(['\"]model['\"]\\)", "dbt")` |
| Check if a model builds | not ideal in index tools | `dbt build --select model_name` |
| Preview model output | not index tooling | `dbt show --select model_name` |

### Example replacements

#### Find all models
```bash
dbt ls --resource-type model
```

#### Find all tests
```bash
dbt ls --resource-type test
```

#### Find where a model is documented
```text
grep "name:\\s+my_model\\b" dbt/models
```

#### Find references to a model
```text
grep "ref\\(['\"]my_model['\"]\\)" dbt
```

#### Validate a changed model
```bash
dbt build --select +my_model+
```

---

## 4. Validation patterns that worked well

### For YAML-only test additions
Good first check:
```bash
dbt parse
```

### For model or macro changes
Better validation:
```bash
dbt build --select +model_name+
```

This is better than compile-only because it:
- executes SQL
- tests real warehouse behavior
- catches runtime grain issues
- validates attached tests

### For package or autofix work
Best validation:
```bash
dbt build --no-partial-parse
```

That matters because partial parsing can hide warnings or stale parse-state issues.

### For data questions
Use:
```bash
dbt show --inline "select ... from {{ ref('model') }}"
```

---

## 5. What we changed in this repo

### Added missing baseline test coverage
We added missing or weak model-attached `data_tests` for uncovered models, especially in:
- `dbt/models/intermediate/schema.yml`
- `dbt/models/marts/customers/schema.yml`
- `dbt/models/marts/operations/schema.yml`
- `dbt/models/marts/finance/schema.yml`
- `dbt/models/marts/restaurants/schema.yml`

### Added composite grain tests
We added `dbt_utils.unique_combination_of_columns` tests to aggregate marts where the model grain is composite.

Examples:
- `fct_customer_retention_py`
- `fct_delivery_service_levels_py`
- `fct_payments_history`
- `fct_delivery_sla_hourly`
- `fct_delivery_sla`
- `fct_refunds`
- `fct_restaurant_revenue`

### Removed stray model noise
Removed:
- `dbt/models/sample_config.sql`

It was only:
```sql
select 1 as id
```
and had no business value or owned YAML metadata.

---

## 6. Real bug found during testing

### Problem
The new composite uniqueness test on `fct_restaurant_revenue` failed.

The documented grain was:
- one row per `(order_date, restaurant_id)`

But the test showed duplicates.

### Root cause
`int_restaurant_metrics.sql` was grouping by too many descriptive columns:
- `order_date`
- `restaurant_id`
- `city_id`
- `city_name`
- `cuisine_type`
- `restaurant_tier`
- `commission_rate`

That made the real grain finer than the documented grain.

### Fix
We rewrote `int_restaurant_metrics.sql` to:
- aggregate only by `order_date, restaurant_id`
- join stable restaurant attributes from `stg_restaurants`
- join `city_name` from `stg_cities`
- keep ratings joined at restaurant-day grain

### Result
After full refresh + rebuild, the composite test passed.

This was a good example of why grain tests matter: they don’t just document the model, they catch real semantic bugs.

---

## 7. dbt v2 migration / autofix lessons

### Correct command
Use:
```bash
dbt-autofix deprecations --json
```
not:
```bash
dbt autofix
```

### Validation after autofix
Use:
```bash
dbt build --no-partial-parse
```

That is stronger than compile-only validation.

### Package compatibility lesson
The lingering dbt v2 package warning was from `elementary`.

Autofix identified:
- current pinned range at the time: `>=0.15.0,<0.16.0`
- dbt v2-compatible version available: `0.21.0`

We updated:
- `dbt/packages.yml`

from:
```yaml
- package: elementary-data/elementary
  version: [">=0.15.0", "<0.16.0"]
```

to:
```yaml
- package: elementary-data/elementary
  version: [">=0.21.0", "<0.22.0"]
```

Current project state:
```yaml
- package: elementary-data/elementary
  version: [">=0.21.0", "<0.22.0"]
```

Then ran:
```bash
dbt deps
dbt build --no-partial-parse
```

Result:
- the old package compatibility warning cleared
- the project still built successfully


---

## 8. Recommended workflow for future debugging

When you want to answer questions that `dbt_index` tools normally handle, use this order:

### A. Inventory first
```bash
dbt ls --resource-type model
dbt ls --resource-type test
```

### B. Inspect repo files second
Use file search and file reads to inspect:
- SQL
- schema YAML
- sources YAML
- package config

### C. Validate with dbt third
Use the lightest correct validation:
- `dbt parse` for YAML/config structure
- `dbt test --select model_name` for attached tests
- `dbt build --select +model_name+` for real runtime checks
- `dbt build --no-partial-parse` after autofix/package changes

### D. Use `dbt show` for truth in the warehouse
This is especially useful when debugging:
- duplicate grains
- snapshot overlaps
- relationship failures
- incremental edge cases

---

## 9. Quick cheat sheet

### Inventory
```bash
dbt ls --resource-type model
dbt ls --resource-type test
```

### Search docs / YAML
```text
grep "name:\\s+my_model\\b" dbt/models
```

### Search refs
```text
grep "ref\\(['\"]my_model['\"]\\)" dbt
```

### Validate one model path
```bash
dbt build --select +my_model+
```

### Validate one model’s tests directly
```bash
dbt test --select my_model
```

### Inspect duplicate keys
```bash
dbt show --inline "select key_1, key_2, count(*) as row_count from {{ ref('my_model') }} group by 1,2 having count(*) > 1"
```

### Autofix pass
```bash
dbt-autofix deprecations --json
```

### Package autofix pass
```bash
dbt-autofix packages --json
```

### Post-autofix validation
```bash
dbt build --no-partial-parse
```

---

## 10. Summary

Big picture lessons from this session:

1. `mcp__dbt_index__node/status/search` are metadata lookup helpers, not magic.
2. In this repo, dbt CLI + file tools were enough to replace them.
3. Composite grain tests are extremely high-value for aggregate marts.
4. Validation should match the type of change.
5. Package compatibility on dbt v2 may require real package version bumps, not just autofix.
6. Good tests surfaced a real restaurant mart grain bug that documentation alone would not have caught.
