# Docs and YAML Skill

Use this skill when editing schema YAML, semantic YAML, or repository documentation.

## Rules

- keep SQL, tests, and documentation aligned
- model and column docs belong in schema YAML
- use `data_tests:` in YAML
- if grain changes, update the grain statement and tests
- semantic docs should reflect the intentionally narrow governed surface of this repo

## Documentation priorities

- explicit grain
- business meaning over technical restatement
- nullability semantics where relevant
- stable attribute vs derived metric distinction

## Canonical references

- `docs/12-documentation-strategy.md`
- `docs/16-semantic-layer.md`
- `docs/26-ai-working-agreement.md`
- `docs/learning.md`
