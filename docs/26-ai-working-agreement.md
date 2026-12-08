# 26. AI Working Agreement

This document defines how AI tools should operate in this repository.

It is intended for assistants embedded in IDEs, dbt workflows, orchestration platforms, MCP clients, or custom automation.

The goal is simple:
- keep AI assistance useful
- keep changes aligned with repo standards
- avoid low-signal edits, unsafe assumptions, and invalid dbt patterns

---

## Purpose

AI tools in this repo should behave like a careful analytics engineer.

That means they should:
- read the project structure before making changes
- follow the staging → intermediate → marts design
- preserve documented grain
- prefer existing macros and conventions over inventing new patterns
- validate changes with dbt, not just static inspection
- keep documentation and tests aligned with model behavior

---

## Repository context

### Project root
The dbt project lives under:

```text
dbt/
```

AI tools should not assume the repository root is the dbt root.

Always check:
- `dbt/dbt_project.yml`
- configured paths like `model-paths`, `test-paths`, `analysis-paths`, `macro-paths`, and `snapshot-paths`

### Warehouse and adapter
This project targets:

```text
Snowflake
```

SQL suggestions, incremental strategies, and performance recommendations should match Snowflake semantics.

### Layering
This project uses:

```text
staging -> intermediate -> marts
```

Expected behavior:
- `staging`: source-aligned cleanup and normalization
- `intermediate`: reusable business logic, often ephemeral
- `marts`: consumer-facing curated models with stable grain and business meaning

---

## Required behavior for AI tools

### 1. Read before editing
Before changing any SQL, YAML, macro, or config file, AI should read:
- the file being changed
- relevant nearby YAML documentation
- upstream/downstream context if the change affects grain, joins, or contracts

At minimum:
- read the model SQL
- read the matching schema YAML
- inspect related upstream models if the logic is nontrivial

### 2. Prefer extension over unnecessary new models
If the task can be solved by extending an existing model cleanly, prefer that over creating a new model.

Creating a new model is appropriate when:
- the grain changes
- materialization needs differ
- business ownership differs clearly
- performance requires a separate persisted layer

### 3. Preserve grain explicitly
Grain is a contract.

AI must not:
- silently change model grain
- group by descriptive fields that make the real grain finer than documented
- add joins that duplicate rows without updating grain docs and tests

If a model’s grain changes, AI must update:
- SQL
- YAML descriptions
- grain tests
- downstream assumptions if needed

### 4. Use dbt-native patterns
AI should:
- use `ref()` and `source()`
- prefer CTE-based SQL over deeply nested subqueries
- use existing macros before introducing repetitive inline logic
- follow existing naming conventions in the repo

AI must not:
- hardcode warehouse relation names when `ref()` / `source()` should be used
- introduce logic in generated or vendored directories
- edit `dbt_packages/`, `target/`, or `logs/` as a real fix

### 5. Use modern dbt YAML syntax
In YAML, use:

```yaml
data_tests:
```

Do not introduce legacy:

```yaml
tests:
```

If AI touches older YAML using `tests:`, it should migrate that section to `data_tests:`.

### 6. Use modern dbt CLI flags
Use:

```bash
--select
```

Do not use deprecated selectors like:
- `--models`
- `--model`
- `-m`

---

## Validation rules

AI should validate changes with the lightest check that still proves correctness.

### SQL model changes
Preferred validation:

```bash
dbt build --select +model_name+
```

Use this for:
- model SQL changes
- join logic changes
- grain changes
- incremental logic changes
- macro changes used by a model

### YAML-only structure changes
Use:

```bash
dbt parse
```

If YAML changes add tests or change model wiring, follow with:

```bash
dbt build --select +model_name+
```

### Package or autofix changes
Use:

```bash
dbt build --no-partial-parse
```

This is required after:
- `dbt-autofix`
- package version changes
- dbt v2 migration updates

### Warehouse truth checks
When diagnosing duplicates, grain problems, or relationship issues, use:

```bash
dbt show
```

Typical use cases:
- inspect duplicate key groups
- validate row counts
- confirm snapshot overlap behavior
- inspect unexpected join outputs

---

## Testing expectations by layer

### Staging
Expected tests usually include:
- `not_null` on business keys
- `unique` on natural identifiers where appropriate
- `accepted_values` for normalized enums
- `relationships` for key foreign keys where useful

### Intermediate
Expected tests should stay lightweight and high-value.

Focus on:
- grain keys
- major foreign keys
- a few important business assertions

Do not over-test ephemeral helper logic unless it materially protects downstream marts.

### Marts
Expected tests usually include:
- clear grain coverage
- `not_null` / `unique` on surrogate or natural keys
- `relationships` on consumer-facing foreign keys
- range checks for rates, counts, amounts, scores
- composite grain tests for aggregate facts

### Aggregate marts
If documented grain is composite, prefer model-level tests such as:

```yaml
data_tests:
  - dbt_utils.unique_combination_of_columns:
      arguments:
        combination_of_columns: ['col_a', 'col_b']
```

This repo uses that pattern and AI tools should follow it.

---

## Documentation expectations

AI should keep documentation aligned with implementation.

When logic changes, check whether the following need updates:
- model description
- grain statement
- column descriptions
- tests that describe assumptions
- semantic layer YAML if the model participates there

Good documentation should:
- describe business meaning
- state grain clearly
- distinguish stable attributes from derived metrics
- avoid restating the column name with no added meaning

AI should not create standalone markdown files for model documentation when the correct home is schema YAML.

---

## Package and dependency rules

### packages.yml
When AI changes `dbt/packages.yml`, it must:
1. use valid package syntax
2. run `dbt deps`
3. validate with `dbt build --no-partial-parse`

### dbt v2 compatibility
For dbt v2 migration work, AI should:
- use `dbt-autofix ... --json` first where appropriate
- treat package compatibility warnings seriously when they point to pinned incompatible ranges
- prefer exact, reviewable version-range changes in `packages.yml`

### Lockfile awareness
If package versions change, AI should expect dependency artifacts to update and should include that in any final summary.

---

## Boundaries and safety rules

AI must not:
- edit vendored package code as a real fix
- edit generated files under `target/`
- edit logs
- invent sources or tables that do not exist in the repo or warehouse context
- silently weaken tests to make builds pass
- remove failing tests without explaining why
- change materializations or incremental keys without validating downstream impact

If an error comes from generated or vendored code, AI should find the root cause in:
- project SQL
- project YAML
- package versions
- project config
- source assumptions

---

## Communication expectations

AI should communicate like a teammate doing the work in the repo.

Before tool actions, say what is being checked.
Examples:
- “I’m checking the grain and upstream join path first.”
- “I’m validating this with a targeted build.”
- “I’m reading the schema YAML before I patch the tests.”

After actions, summarize:
- what changed
- what was found
- what validation ran
- whether it passed
- any remaining risks or follow-ups

Good summaries are concrete and repo-specific.

---

## Recommended decision flow

When an AI tool is asked to modify dbt code, it should generally follow this order:

1. read relevant files
2. inspect documentation and tests
3. inspect upstream/downstream context if needed
4. make the smallest correct change
5. validate with dbt
6. summarize findings and results

For failure investigation specifically:

1. reproduce with `dbt build`
2. inspect SQL/YAML
3. use `dbt show` if grain or data behavior is unclear
4. fix the root cause
5. rerun validation

---

## Repo-specific lessons already learned

This repo has already surfaced several useful lessons:

### Composite grain tests are worth it
Adding composite grain tests exposed a real bug in `fct_restaurant_revenue`.

### Grain docs must match SQL
A model described as one row per `(order_date, restaurant_id)` cannot group by additional descriptive attributes without making the real grain finer.

### Package compatibility may require explicit version bumps
dbt v2 compatibility warnings were resolved by upgrading `elementary` in `packages.yml`, not by ignoring the warning.

### `dbt build --no-partial-parse` is the right post-autofix validation
This catches package and parser issues more reliably than compile-only checks.

---

## Practical command patterns

### Inventory
```bash
dbt ls --resource-type model
dbt ls --resource-type test
```

### Validate one model path
```bash
dbt build --select +my_model+
```

### Run tests for one model
```bash
dbt test --select my_model
```

### Inspect data in the warehouse
```bash
dbt show --inline "select * from {{ ref('my_model') }}"
```

### Detect duplicate grain keys
```bash
dbt show --inline "select key_1, key_2, count(*) as row_count from {{ ref('my_model') }} group by 1,2 having count(*) > 1"
```

### Autofix
```bash
dbt-autofix deprecations --json
dbt-autofix packages --json
```

### Post-autofix validation
```bash
dbt build --no-partial-parse
```

---

## Expected outcome

If AI follows this agreement, it should:
- produce dbt-native changes
- preserve grain and conventions
- add useful tests instead of noise
- validate changes correctly
- keep docs aligned with behavior
- avoid editing the wrong parts of the repo

That is the standard for AI-generated work in this project.
