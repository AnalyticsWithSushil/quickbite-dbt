# Jobs and Observability Skill

Use this skill for job behavior, orchestration, CI/CD troubleshooting, and Elementary-related operational work.

## Scope

- dbt platform / job-style orchestration patterns
- environment routing across stage, preprod, prod
- Elementary package behavior and schema placement
- CI/CD failure triage
- service-account and integration context

## Repo-specific expectations

- treat Elementary as the primary observability package
- keep package-owned observability models in their dedicated schema
- use orchestration docs and runbooks before making environment or credential assumptions

## Canonical references

- `docs/15-orchestration.md`
- `docs/25-elementary-runbook.md`
- `docs/21-rbac-runbook.md`
- `docs/22-integrations-runbook.md`
- `docs/24-cicd-incident-runbook.md`
