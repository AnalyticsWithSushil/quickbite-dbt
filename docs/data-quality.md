# Data Quality

Canonical source:
- `docs/10-data-quality.md`

Use this topic when you need:
- test strategy by layer
- guidance on generic vs singular tests
- expectations for contracts and governed marts
- examples of schema YAML `data_tests:`

## Summary

This repo uses a practical test pyramid:
- generic tests (`not_null`, `unique`, `relationships`, `accepted_values`)
- data contract / expectation tests
- singular business-rule assertions

High-value testing guidance for this project:
- staging: strict key and enum tests
- intermediate: lightweight, grain-focused coverage
- marts: clear grain coverage, FK tests, and business-safe ranges
- aggregate marts: use composite grain tests with `dbt_utils.unique_combination_of_columns`

## Read next

- `docs/10-data-quality.md`
- `docs/learning.md`
- `docs/26-ai-working-agreement.md`
