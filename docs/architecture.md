# Architecture

Canonical source:
- `docs/02-architecture.md`
- `PROJECT_ARCHITECTURE.md`

Use this topic when you need:
- end-to-end platform architecture
- layer boundaries (`staging -> intermediate -> marts`)
- source-system context
- environment separation and transformed-layer layout
- semantic-layer placement in the overall stack

## Summary

This repository is a Snowflake + dbt analytics platform for a food delivery business domain.

Key design points:
- the dbt project lives under `dbt/`
- staging models are source-aligned cleanup views
- intermediate models hold reusable business logic, mostly ephemeral
- marts are curated business-facing models with explicit grain
- selected marts use contracts, ownership groups, and access controls
- snapshots support historical-state and point-in-time modeling
- the semantic layer is intentionally narrower than the full DAG

## Read next

- `docs/02-architecture.md`
- `PROJECT_ARCHITECTURE.md`
- `ARCHITECTURE_DECISIONS.md`
- `docs/learning.md`
