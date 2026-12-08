# Modeling Skill

Use this skill when creating or modifying dbt models in this repository.

## Repo-specific modeling rules

- the dbt project root is `dbt/`
- follow `staging -> intermediate -> marts`
- preserve documented grain
- prefer extending an existing model when the grain and ownership still fit
- use `ref()` / `source()`, not hardcoded relations
- prefer existing macros over repetitive inline logic

## Layer expectations

### Staging
- source-aligned cleanup and normalization
- light casting and renaming
- avoid business logic where possible

### Intermediate
- reusable business logic
- often ephemeral
- should simplify downstream marts, not become analyst-facing surfaces

### Marts
- curated, business-facing outputs
- stable grain and clear business meaning
- tests and docs should be stronger here than in earlier layers

## Workflow

1. read the SQL and matching YAML first
2. inspect upstream/downstream context if grain or joins are involved
3. make the smallest correct change
4. validate with `dbt build --select +model_name+`
5. update docs/tests if behavior changed

## Canonical references

- `README.md`
- `PROJECT_ARCHITECTURE.md`
- `docs/02-architecture.md`
- `docs/26-ai-working-agreement.md`
- `docs/learning.md`
