# Packages and dbt v2 Skill

Use this skill for package changes, dbt v2 compatibility work, and `dbt-autofix` workflows.

## Rules

- use `dbt-autofix ... --json` for autofix workflows
- validate package or autofix changes with `dbt build --no-partial-parse`
- when changing `packages.yml`, run `dbt deps` before parse/build validation
- prefer explicit, reviewable version-range changes when package compatibility is the issue

## Repo lessons

A real dbt v2 compatibility issue in this repo was resolved by upgrading `elementary` in `dbt/packages.yml`, not by ignoring the warning.

`static_analysis: strict` is a **model config**, not a `flags:` entry. It belongs under `models: <project>: +static_analysis: strict` in `dbt_project.yml`. Setting it under `flags:` has no effect on column lineage.

`select *` in CTEs blocks column-level lineage under strict mode - the dbt v2 engine cannot trace columns through wildcards. Replace with explicit column lists when the downstream CTE references specific columns.

"Cloud enrichment unavailable" in the dbt Power User extension is separate from static analysis - local lineage still works. Link a dbt platform project via `dbt.dbtCloudProjectId` in VS Code settings to enable cloud enrichment.

## Canonical references

- `docs/26-ai-working-agreement.md`
- `docs/learning.md`
- `docs/25-elementary-runbook.md`
- `README.md`
