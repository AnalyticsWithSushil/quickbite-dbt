# Incrementals Skill

Use this skill when working on incremental models in this repository.

## Principles

Choose incremental strategy based on:
- model grain
- source mutability
- late-arriving data behavior
- query access patterns
- rebuild cost vs simplicity

## Common strategies in this repo

- `merge`
- `delete+insert`
- `microbatch`
- `insert_overwrite`
- `append`

## Rules

- always understand the unique key or composite grain first
- do not change incremental strategy casually
- validate with a real build, not compile-only
- if behavior looks inconsistent, consider full refresh as part of debugging

## Canonical references

- `docs/09-incremental-models.md`
- `docs/18-performance.md`
- `docs/learning.md`
