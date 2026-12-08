## What does this PR do?

<!-- 1-3 sentences describing the change. Be specific - name the models, columns, or logic. -->

Related ticket: <!-- JIRA-XXX or N/A -->

---

## Why is this change needed?

<!-- Business context. What problem does this solve? What breaks without it? -->

---

## Changes made

<!-- List files changed and what changed in each. -->

- `dbt/models/...` -
- `dbt/tests/...` -
- `docs/...` -

---

## How to test

```bash
# Reproduce locally:
dbt build --select ???
dbt test --select ???
```

<!-- What should a reviewer check beyond running CI? -->

---

## Model statistics (from your dev run)

| Metric | Value |
|---|---|
| Row count | |
| Build time (full refresh) | |
| Build time (incremental) | |
| Test results | X/Y passing |

---

## Checklist

**Before opening this PR:**
- [ ] `dbt build --select state:modified+` passes locally
- [ ] `dbt test --select state:modified+` - 0 failures
- [ ] `dbt source freshness` - no errors
- [ ] All new columns have descriptions in schema YAML
- [ ] Incremental logic tested (built twice, row count stable on second run)
- [ ] PII columns use `{{ mask_pii() }}`
- [ ] Cluster key added if table > 10M rows

**Documentation:**
- [ ] Model description includes grain statement
- [ ] ARCHITECTURE_DECISIONS.md updated if a new ADR was made
- [ ] Runbook updated if this changes operational procedures

**CI:**
- [ ] All CI checks passing
