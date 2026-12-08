# RBAC Runbook

This project uses three layers of access control:

1. **Snowflake RBAC** for warehouse access
2. **GitHub permissions** for code review and deployment approval
3. **dbt platform environment access** for development and job execution

## Snowflake roles

Recommended baseline roles:

- `QUICKBITE_DBT_ROLE` — dbt service account, read `RAW`, write `STAGE_DB`, `PREPROD_DB`, and `PROD_DB`
- `QUICKBITE_ANALYST_ROLE` — read marts only
- `QUICKBITE_BI_ROLE` — BI tool service role
- `QUICKBITE_FINANCE_ROLE` — finance-only mart access
- `QUICKBITE_PII_ANALYST_ROLE` — tightly controlled production staging access where needed

## GitHub controls

- Protect `main`
- Require pull request reviews
- Require passing CI before merge
- Restrict production deployment approvals to designated maintainers
- Keep `.github/CODEOWNERS` aligned with the active team

## dbt platform controls

- Give developers access only to the development environment
- Reserve job ownership and deployment credentials for service accounts
- Use environment-scoped credentials instead of personal credentials
- Enable the semantic layer only after production credentials and ownership are defined

## dbt project governance controls

At the dbt-project level, this repo also uses code-defined governance:

- domain marts are assigned dbt `group` ownership
- internal platform layers use non-public access defaults
- selected marts use enforced contracts as stable interfaces

Operationally, that means warehouse RBAC and dbt DAG governance should be aligned: broad BI roles should read published marts, not internal staging or intermediate layers.

---

## Required secrets

- `SNOWFLAKE_ACCOUNT`
- `SNOWFLAKE_USER`
- `SNOWFLAKE_PASSWORD`
- `SNOWFLAKE_ROLE`
- `SNOWFLAKE_DATABASE`
- `SNOWFLAKE_WAREHOUSE`
- `SNOWFLAKE_SCHEMA`
- `SNOWFLAKE_CI_USER`
- `SNOWFLAKE_STG_USER`
- `SNOWFLAKE_PROD_USER`
- `SNOWFLAKE_PRIVATE_KEY`
- `SNOWFLAKE_PRIVATE_KEY_PROD`
- `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE`
- `SNOWFLAKE_PRIVATE_KEY_PASSPHRASE_PROD`
- `SLACK_DATA_ALERTS_WEBHOOK`

## Environment mapping

- `stage` target → `STAGE_DB`
- `preprod` target → `PREPROD_DB`
- `prod` target → `PROD_DB`
- CI cleanup macros operate only on the `stage` target
- production publish macros operate only on the `prod` target


## Snowflake bootstrap checklist for CI / preprod / prod service users

The following Snowflake setup pattern was used successfully in this repo to unblock GitHub Actions CI/CD execution. Keep this as the first checklist to revisit when workflow runs fail with warehouse/session errors.

### Databases used by environment targets

```sql
create database if not exists STAGE_DB;
create database if not exists PREPROD_DB;
create database if not exists PROD_DB;
```

### Service users for GitHub Actions targets

```sql
create user svc_dbt_ci;
grant role QUICKBITE_DBT_ROLE to user svc_dbt_ci;

create user svc_dbt_preprod;
grant role QUICKBITE_DBT_ROLE to user svc_dbt_preprod;

create user svc_dbt_prod;
grant role QUICKBITE_DBT_ROLE to user svc_dbt_prod;
```

### RSA public key authentication

Use the same public key pattern for each service user if the GitHub Actions workflows authenticate with the same private key material.

```sql
alter user svc_dbt_ci set rsa_public_key = '<PUBLIC_KEY>';
alter user svc_dbt_preprod set rsa_public_key = '<PUBLIC_KEY>';
alter user svc_dbt_prod set rsa_public_key = '<PUBLIC_KEY>';
```

If you rotate keys, update both sides together:
- Snowflake user `RSA_PUBLIC_KEY`
- corresponding GitHub Actions secret carrying the matching private key

### Warehouses required by this repo

```sql
create warehouse if not exists QUICKBITE_CI_WH
  warehouse_size = 'XSMALL'
  auto_suspend = 60
  auto_resume = true
  initially_suspended = true;

create warehouse if not exists QUICKBITE_STG_WH
  warehouse_size = 'XSMALL'
  auto_suspend = 60
  auto_resume = true
  initially_suspended = true;

create warehouse if not exists QUICKBITE_PROD_WH
  warehouse_size = 'XSMALL'
  auto_suspend = 60
  auto_resume = true
  initially_suspended = true;
```

### Warehouse grants required by the dbt role

```sql
grant usage on warehouse QUICKBITE_CI_WH to role QUICKBITE_DBT_ROLE;
grant operate on warehouse QUICKBITE_CI_WH to role QUICKBITE_DBT_ROLE;

grant usage on warehouse QUICKBITE_STG_WH to role QUICKBITE_DBT_ROLE;
grant operate on warehouse QUICKBITE_STG_WH to role QUICKBITE_DBT_ROLE;

grant usage on warehouse QUICKBITE_PROD_WH to role QUICKBITE_DBT_ROLE;
grant operate on warehouse QUICKBITE_PROD_WH to role QUICKBITE_DBT_ROLE;
```

These grants are the first thing to verify when dbt fails with:
- `No active warehouse selected in the current session`

### Stage database grants used by CI

```sql
grant usage on database STAGE_DB to role QUICKBITE_DBT_ROLE;
grant create schema on database STAGE_DB to role QUICKBITE_DBT_ROLE;
grant usage on future schemas in database STAGE_DB to role QUICKBITE_DBT_ROLE;
```

### Production database and schema grants required for slim CI defer

Slim CI in this repo defers unchanged refs to production artifacts. That means the CI-executing role must be able to read the production schemas referenced by the prod manifest.

```sql
grant usage on database PROD_DB to role QUICKBITE_DBT_ROLE;

grant usage on schema PROD_DB.STAGING to role QUICKBITE_DBT_ROLE;
grant select on all views in schema PROD_DB.STAGING to role QUICKBITE_DBT_ROLE;
grant select on all tables in schema PROD_DB.STAGING to role QUICKBITE_DBT_ROLE;
grant select on future views in schema PROD_DB.STAGING to role QUICKBITE_DBT_ROLE;
grant select on future tables in schema PROD_DB.STAGING to role QUICKBITE_DBT_ROLE;

grant usage on schema PROD_DB.MARTS_FINANCE to role QUICKBITE_DBT_ROLE;
grant usage on schema PROD_DB.MARTS_CUSTOMERS to role QUICKBITE_DBT_ROLE;
grant usage on schema PROD_DB.MARTS_RESTAURANTS to role QUICKBITE_DBT_ROLE;
grant usage on schema PROD_DB.MARTS_OPERATIONS to role QUICKBITE_DBT_ROLE;
```

This was the working fix for slim CI failures like:
- `Schema 'PROD_DB.STAGING' does not exist or not authorized`

### Verification commands to keep handy

```sql
show warehouses like 'QUICKBITE_CI_WH';
show warehouses like 'QUICKBITE_STG_WH';
show warehouses like 'QUICKBITE_PROD_WH';

show grants on warehouse QUICKBITE_STG_WH;
show grants on warehouse QUICKBITE_PROD_WH;
show grants to role QUICKBITE_DBT_ROLE;

show grants to user svc_dbt_ci;
show grants to user svc_dbt_preprod;
show grants to user svc_dbt_prod;

show schemas in database PROD_DB;
```

### Mapping to repo workflow targets

Current target mapping in `dbt/ci/profiles.yml`:

- `stage` → user `SNOWFLAKE_CI_USER`, warehouse `QUICKBITE_CI_WH`, database `STAGE_DB`
- `preprod` → user `SNOWFLAKE_STG_USER`, warehouse `QUICKBITE_STG_WH`, database `PREPROD_DB`
- `prod` → user `SNOWFLAKE_PROD_USER`, warehouse `QUICKBITE_PROD_WH`, database `PROD_DB`

### Operational note

In this repo, warehouse/session failures in CD were resolved by fixing Snowflake user / role / warehouse access — not by changing dbt model SQL. Separately, slim CI defer requires read access to the live production schemas referenced by the prod manifest. When a profile already includes a warehouse, treat warehouse-activation errors as Snowflake access problems first.




## Ownership checklist

- Every exposure has an owner
- Every production workflow has an approval path
- Every warehouse role has a named business owner
- Local `profiles.yml` stays out of git
