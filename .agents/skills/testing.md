# Testing Skill

Use this skill when adding or reviewing test coverage in this repository.

## Core rules

- use `data_tests:`, not `tests:`
- add tests that protect grain and consumer trust first
- prefer lightweight, high-value coverage over noise
- for aggregate marts, add composite grain tests when the documented grain is composite

## Typical expectations by layer

### Staging
- `not_null`
- `unique`
- `relationships`
- `accepted_values`

### Intermediate
- grain key checks
- key FK checks
- a few important business assertions

### Marts
- strong grain coverage
- FK relationships
- business-safe ranges for counts, rates, and amounts
- composite uniqueness for aggregate facts

## Preferred model-level pattern for composite grain

```yaml
data_tests:
  - dbt_utils.unique_combination_of_columns:
      arguments:
        combination_of_columns: ['col_a', 'col_b']
```

## Validation

- YAML structure: `dbt parse`
- model behavior: `dbt build --select +model_name+`
- explicit test execution: `dbt test --select model_name`

## Canonical references

- `docs/10-data-quality.md`
- `docs/learning.md`
- `docs/26-ai-working-agreement.md`
