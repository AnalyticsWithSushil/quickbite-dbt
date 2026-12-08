# Integrations Runbook

## Active integrations in this project

- **Snowflake** as the warehouse
- **GitHub Actions** for CI/CD and docs publishing
- **Slack webhook** for deployment notifications
- **Fivetran / Airbyte / Kafka landing** as upstream loaders documented in source YAML and architecture docs
- **dbt packages**: `dbt_utils`, `dbt_expectations`, `audit_helper`, `elementary`

## Recommended integration posture

### GitHub Actions

- `ci.yml` validates parse, compile, source freshness, and build execution against the `stage` target in `STAGE_DB`
- Slim CI defers to the latest uploaded `production_state` artifact bundle from production
- `cd.yml` deploys merged code to `preprod` first, then promotes to `prod` after approval
- `docs_publish.yml` generates dbt v2 docs artifacts (`manifest.json`, `catalog.json`, `target/index/`) on main

### Environment mapping

- **CI / Slim CI** → target `stage` → `STAGE_DB`
- **CD preprod** → target `preprod` → `PREPROD_DB`
- **CD prod** → target `prod` → `PROD_DB`

### Macros and schema routing

- `generate_schema_name.sql` keeps logical schema names stable across environments:
  - `stage` builds isolated `CI_<run_id>_*` schemas
  - `preprod` builds stable `PREPROD_*` schemas
  - `prod` publishes clean schema names such as `STAGING` and `MARTS_FINANCE`
- `drop_ci_schemas` is intended for the `stage` target only
- `swap_schemas` is intended for the `prod` target only
- Elementary models are routed to their own schema via `dbt_project.yml`:
  - `models.elementary.+schema: elementary`
  - this keeps package metadata tables out of business-facing schemas

### Elementary schema mapping

With `models.elementary.+schema: elementary` and the project's `generate_schema_name.sql` macro, Elementary resolves to one dedicated schema per environment:

| Environment | Target | Elementary schema |
|---|---|---|
| Dev | non-prod local targets | `DEV_<DBT_USER>_ELEMENTARY` |
| CI / Stage | `stage` | `CI_<GITHUB_RUN_ID>_ELEMENTARY` |
| Preprod | `preprod` | `PREPROD_ELEMENTARY` |
| Prod | `prod` | `ELEMENTARY` |
| Prod candidate / WAP | `prod` with `var('wap_stage') = 'candidate'` | `ELEMENTARY_CANDIDATE` |

Keep this extra schema in every environment. It isolates package-owned metadata and alerting tables from business-facing marts and makes schema-level grants and cleanup rules easier to manage.


### dbt package posture

- `dbt_utils` remains the shared macro backbone
- `dbt_expectations` provides extended generic test coverage
- `audit_helper` supports result comparison and validation workflows
- `elementary` is the recommended observability/artifact package in this repo; prefer it over adding a second overlapping artifacts-only package

### Current CI/CD warnings and what they mean

The current dbt v2 workflows may emit the following warnings during `parse`, `compile`, or `build`:

- `Skipping semantic manifest validation due to: Missing credentials in dbt_cloud.yml config.`
- `--write-metadata: column schemas will not be populated without --static-analysis strict; add --write-lineage to also write column-level lineage.`
- `UnusedConfigKey (dbt1060)` from the installed `elementary` package on dbt v2 preview

These are **warnings**, not workflow blockers.

Interpretation:

- The semantic-manifest warning means GitHub Actions does not have dbt platform credentials configured for semantic-manifest validation. That is acceptable unless you intentionally want semantic/dbt platform validation in CI.
- The metadata warning means dbt v2 can write docs metadata artifacts, but richer column schema metadata and column-level lineage require stricter static analysis settings.
- The Elementary warning currently comes from package-owned YAML in `dbt_packages/elementary`, not from project code. Treat it as an upstream package compatibility issue unless a newer package release resolves it.

Current posture in this repo:

- treat all three warnings as acceptable during CI/CD stabilization
- prioritize Snowflake connectivity, warehouse availability, database existence, and dbt runtime success first
- only enable `--static-analysis strict` / `--write-lineage` later if you explicitly want richer dbt v2 docs artifacts and your project is ready for stricter analysis
- do not patch files inside `dbt_packages/`; upgrade the package instead when a compatible release is available

For the end-to-end operational workflow after installing the package — including first build, expected schemas, post-run checks, anomaly-test posture, and how to handle the current dbt v2 package warning — see `docs/25-elementary-runbook.md`.


### Slack

- Use `SLACK_DATA_ALERTS_WEBHOOK` for preprod/prod notifications
- Keep alert channels separate from engineering chat if noise becomes a problem

#### How to create `SLACK_DATA_ALERTS_WEBHOOK`

1. Go to [https://api.slack.com/apps](https://api.slack.com/apps)
2. Click **Create New App**
3. Choose **From scratch**
4. Give the app a name such as `dbt-alerts`
5. Select the Slack workspace
6. Open the app settings and go to **Incoming Webhooks**
7. Turn **Activate Incoming Webhooks** on
8. Click **Add New Webhook to Workspace**
9. Choose the destination channel for deploy alerts
10. Authorize the app
11. Copy the generated webhook URL

The webhook must look like:

```text
https://hooks.slack.com/services/T.../B.../...
```

Store that full URL in the GitHub Actions secret:

```text
SLACK_DATA_ALERTS_WEBHOOK
```

Do **not** use:
- Slack invite links (`https://join.slack.com/...`)
- channel names
- bot tokens
- workspace URLs

If a webhook URL is ever exposed in chat, logs, screenshots, or commits, rotate it immediately in Slack and replace the GitHub secret.

### Semantic layer

- Semantic YAML exists in `dbt/models/semantic/`
- Platform semantic layer enablement should happen only after production environment credentials are in place

### BI tools

- Exposures already document downstream Metabase and Lightdash assets
- Connect BI tools with a read-only service role, not a human analyst account

## GitHub Actions secrets to configure

Create these under **GitHub → Settings → Secrets and variables → Actions**.

### Required secrets

```text
SNOWFLAKE_ACCOUNT
SNOWFLAKE_CI_USER
SNOWFLAKE_STG_USER
SNOWFLAKE_PROD_USER
SNOWFLAKE_PRIVATE_KEY
SNOWFLAKE_PRIVATE_KEY_PROD
SLACK_DATA_ALERTS_WEBHOOK
```

### Optional secrets

These are only required if the corresponding private keys are encrypted with a passphrase:

```text
SNOWFLAKE_PRIVATE_KEY_PASSPHRASE
SNOWFLAKE_PRIVATE_KEY_PASSPHRASE_PROD
```

### Base64-encoding the Snowflake private key for GitHub

The secret value must be the **base64-encoded file content** of the `.p8` key, not the raw private key text.

**Windows PowerShell (recommended for this repo)**
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\rsa_key.p8"))
```

Paste the resulting single-line output into the GitHub secret:

- `SNOWFLAKE_PRIVATE_KEY`
- or `SNOWFLAKE_PRIVATE_KEY_PROD`

If you generated the private key with `-nocrypt`, the passphrase secrets are not required.

### Current workflow mapping

- CI / `stage` uses:
  - `SNOWFLAKE_ACCOUNT`
  - `SNOWFLAKE_CI_USER`
  - `SNOWFLAKE_PRIVATE_KEY`
- CD / `preprod` uses:
  - `SNOWFLAKE_ACCOUNT`
  - `SNOWFLAKE_STG_USER`
  - `SNOWFLAKE_PRIVATE_KEY`
- CD / `prod` uses:
  - `SNOWFLAKE_ACCOUNT`
  - `SNOWFLAKE_PROD_USER`
  - `SNOWFLAKE_PRIVATE_KEY_PROD`

## Gaps to close outside the repo

- Create GitHub environments for `preprod` and `production` with the right approval rules
- Ensure service users and roles are scoped correctly for `STAGE_DB`, `PREPROD_DB`, and `PROD_DB`
- Ensure `STAGE_DB`, `PREPROD_DB`, and `PROD_DB` actually exist in Snowflake and that the corresponding warehouses are usable by the service roles
- Enable semantic layer in the dbt platform project settings
- Configure Snowflake network policy / IP allowlists if required by your org
