# Security

Canonical source:
- `docs/19-security.md`
- `docs/21-rbac-runbook.md`

Use this topic when you need:
- RBAC posture
- PII handling expectations
- environment separation rules
- governance and service-account boundaries

## Summary

This repo uses Snowflake RBAC plus dbt governance controls.

Important operating rules:
- marts are the primary analyst-facing access layer
- internal layers should not be treated as open consumer surfaces
- PII is masked outside the appropriate governed environment context
- environment boundaries matter operationally and for credentials

## Read next

- `docs/19-security.md`
- `docs/21-rbac-runbook.md`
- `docs/26-ai-working-agreement.md`
