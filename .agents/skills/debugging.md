# Debugging Skill

Use this skill when a model, test, package, or orchestration flow is failing.

## Preferred debugging order

1. reproduce with `dbt build`
2. read the SQL and YAML
3. inspect grain and joins
4. use `dbt show` when warehouse truth is needed
5. fix the root cause
6. rerun validation

## Good uses of `dbt show`

- duplicate grain keys
- snapshot overlap checks
- FK failures
- unexpected join expansion
- row-count sanity checks

## Common repo-specific lessons

- composite grain tests can expose real semantic bugs
- a passing compile does not prove runtime correctness
- package compatibility issues may require real version bumps
- incremental state can confuse debugging, so full refresh may be necessary for certain fixes

## Canonical references

- `docs/learning.md`
- `docs/24-cicd-incident-runbook.md`
- `docs/22-integrations-runbook.md`
- `docs/26-ai-working-agreement.md`
