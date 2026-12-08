# Semantic Layer

Canonical source:
- `docs/16-semantic-layer.md`

Use this topic when you need:
- semantic-layer scope and philosophy
- current metric exposure
- guidance for semantic-model and metric changes

## Summary

The semantic layer in this project is intentionally narrower than the rest of the DAG.

It centers on:
- core order / revenue metrics
- selected Python-derived metrics on already-curated marts

This is deliberate: a thin, trusted semantic surface is easier to govern than exposing the whole mart layer at once.

## Read next

- `docs/16-semantic-layer.md`
- `dbt/models/semantic/`
- `docs/12-documentation-strategy.md`
