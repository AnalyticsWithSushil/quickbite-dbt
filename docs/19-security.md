# Deliverable 19: Security & Governance

Production-grade security for a food delivery platform handling customer PII and financial data.

---

## 1. Role-Based Access Control (Snowflake RBAC)

### Role Hierarchy

```
ACCOUNTADMIN
  └─ SYSADMIN
       ├─ QUICKBITE_DBA_ROLE              -- DDL: create/drop schemas, warehouses
       │    └─ QUICKBITE_DBT_ROLE         -- dbt service account: read RAW, write transformed databases
       │
       ├─ QUICKBITE_ANALYST_ROLE          -- Read marts (no PII)
       │
       ├─ QUICKBITE_PII_ANALYST_ROLE      -- Read production staging (with PII) - restricted list
       │
       ├─ QUICKBITE_BI_ROLE               -- Read marts for BI tools (Metabase, Tableau)
       │
       └─ QUICKBITE_FINANCE_ROLE          -- Read finance mart only
```

### Role Definitions

```sql
-- Create roles
CREATE ROLE IF NOT EXISTS QUICKBITE_DBT_ROLE;
CREATE ROLE IF NOT EXISTS QUICKBITE_ANALYST_ROLE;
CREATE ROLE IF NOT EXISTS QUICKBITE_PII_ANALYST_ROLE;
CREATE ROLE IF NOT EXISTS QUICKBITE_BI_ROLE;
CREATE ROLE IF NOT EXISTS QUICKBITE_FINANCE_ROLE;

-- Role hierarchy
GRANT ROLE QUICKBITE_DBT_ROLE TO ROLE QUICKBITE_DBA_ROLE;
GRANT ROLE QUICKBITE_ANALYST_ROLE TO ROLE SYSADMIN;

-- dbt service account: read RAW, write transformed databases
GRANT USAGE ON DATABASE RAW TO ROLE QUICKBITE_DBT_ROLE;
GRANT USAGE ON ALL SCHEMAS IN DATABASE RAW TO ROLE QUICKBITE_DBT_ROLE;
GRANT SELECT ON ALL TABLES IN DATABASE RAW TO ROLE QUICKBITE_DBT_ROLE;
GRANT ALL PRIVILEGES ON DATABASE STAGE_DB TO ROLE QUICKBITE_DBT_ROLE;
GRANT ALL PRIVILEGES ON DATABASE PREPROD_DB TO ROLE QUICKBITE_DBT_ROLE;
GRANT ALL PRIVILEGES ON DATABASE PROD_DB TO ROLE QUICKBITE_DBT_ROLE;

-- Analyst role: read all marts (no staging - no PII)
GRANT USAGE ON DATABASE PROD_DB TO ROLE QUICKBITE_ANALYST_ROLE;
GRANT USAGE ON SCHEMA PROD_DB.MARTS_FINANCE TO ROLE QUICKBITE_ANALYST_ROLE;
GRANT USAGE ON SCHEMA PROD_DB.MARTS_CUSTOMERS TO ROLE QUICKBITE_ANALYST_ROLE;
GRANT USAGE ON SCHEMA PROD_DB.MARTS_RESTAURANTS TO ROLE QUICKBITE_ANALYST_ROLE;
GRANT USAGE ON SCHEMA PROD_DB.MARTS_OPERATIONS TO ROLE QUICKBITE_ANALYST_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA PROD_DB.MARTS_FINANCE TO ROLE QUICKBITE_ANALYST_ROLE;
-- (repeat for all mart schemas)

-- PII analyst role: read staging (unmasked in prod only)
GRANT USAGE ON SCHEMA PROD_DB.STAGING TO ROLE QUICKBITE_PII_ANALYST_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA PROD_DB.STAGING TO ROLE QUICKBITE_PII_ANALYST_ROLE;
-- Note: PII remains masked in dev, stage, and preprod. Only prod STAGING is unmasked.

-- BI role: read marts for dashboard connections
GRANT ROLE QUICKBITE_ANALYST_ROLE TO ROLE QUICKBITE_BI_ROLE;
-- BI tools connect using a service account with QUICKBITE_BI_ROLE

-- Finance role: read only finance mart
GRANT USAGE ON DATABASE PROD_DB TO ROLE QUICKBITE_FINANCE_ROLE;
GRANT SELECT ON ALL TABLES IN SCHEMA PROD_DB.MARTS_FINANCE TO ROLE QUICKBITE_FINANCE_ROLE;
```

### Auto-Grant in dbt (on-run-end hook)

```sql
-- dbt_project.yml on-run-end: automatically grant BI role after each build
on-run-end:
  - "GRANT SELECT ON ALL TABLES IN SCHEMA {{ target.database }}.{{ target.schema }} TO ROLE QUICKBITE_BI_ROLE"
  - "GRANT SELECT ON ALL VIEWS IN SCHEMA {{ target.database }}.{{ target.schema }} TO ROLE QUICKBITE_BI_ROLE"
```

---

## 2. Environment Separation

Four fully isolated environments share no writable objects:

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   DEVELOPMENT   │    │      STAGE      │    │     PREPROD     │    │   PRODUCTION    │
│                 │    │      (CI)       │    │      (UAT)      │    │                 │
│ Database:       │    │ Database:       │    │ Database:       │    │ Database:       │
│ DEV_DB          │    │ STAGE_DB        │    │ PREPROD_DB      │    │ PROD_DB         │
│                 │    │                 │    │                 │    │                 │
│ Schema pattern: │    │ Schema pattern: │    │ Schema pattern: │    │ Schema pattern: │
│ DEV_<user>_*    │    │ CI_<run_id>_*   │    │ PREPROD_*       │    │ STAGING         │
│                 │    │                 │    │                 │    │ MARTS_*         │
│ PII: MASKED     │    │ PII: MASKED     │    │ PII: MASKED     │    │ PII: UNMASKED   │
│                 │    │                 │    │                 │    │ (RBAC governed) │
└─────────────────┘    └─────────────────┘    └─────────────────┘    └─────────────────┘
```

**Environment separation rules:**
- No cross-environment queries across service accounts unless explicitly approved
- CI/CD uses dedicated service accounts (not human accounts)
- Production credentials never stored in code or CI environment variables in plain text
- Snowflake key-pair authentication for CI/CD service users

---

## 3. PII Data Masking

### What Counts as PII

Per the DPDP Act (India):

| Field | Classification | Treatment |
|---|---|---|
| Customer name | PII | Mask in dev/stage/preprod |
| Email address | PII | Mask in dev/stage/preprod |
| Phone number | PII | Mask in dev/stage/preprod |
| Delivery address | PII | Mask in dev/stage/preprod |
| GPS coordinates | Sensitive location | Never stored in marts |
| Payment instrument details | Financial PII | Never stored in dbt models |

### Masking Implementation

```sql
-- macros/06_pii_masking/mask_pii.sql
{% macro mask_pii(column_name, mask_value='***REDACTED***') %}
{%- if target.name == 'prod' -%}
    {{ column_name }}
{%- else -%}
    cast('{{ mask_value }}' as varchar)
{%- endif -%}
{% endmacro %}
```

---

## 4. Credential Management

### What Never Goes in Code

```bash
# .gitignore ensures these are NEVER committed:
.env
*.env.*
profiles.yml         # dbt profile with Snowflake credentials
*.p8                 # Snowflake private key files
rsa_key*.txt
snowflake_key.pem
```

### Snowflake Key-Pair Authentication (for CI)

```yaml
# CI profile (dbt/ci/profiles.yml - committed, no credentials)
quickbite_food_delivery:
  target: stage
  outputs:
    stage:
      type: snowflake
      account: "{{ env_var('SNOWFLAKE_ACCOUNT') }}"
      user: "{{ env_var('SNOWFLAKE_CI_USER') }}"
      private_key_path: /tmp/snowflake_rsa_key.p8  # mounted from GitHub secret
      private_key_passphrase: "{{ env_var('SNOWFLAKE_PRIVATE_KEY_PASSPHRASE') }}"
      role: QUICKBITE_DBT_ROLE
      database: "{{ env_var('SNOWFLAKE_STAGE_DATABASE', 'STAGE_DB') }}"
      warehouse: QUICKBITE_CI_WH
      schema: "CI_{{ env_var('GITHUB_RUN_ID', 'LOCAL') }}_STAGING"
      threads: 8
```

### How service-user key-pair auth is set up

For each Snowflake service user:

- `svc_dbt_ci`
- `svc_dbt_preprod`
- `svc_dbt_prod`

set up key-pair auth in four parts:

1. generate a private/public key pair
2. store the **private key** in GitHub Actions secrets
3. assign the **public key** to the Snowflake user with `ALTER USER`
4. verify the workflow secret names match the user/key strategy in the workflows

### Example key generation

If you want an **unencrypted** private key (common for study setups), generate it with `-nocrypt`.

Example PowerShell command:

```powershell
& "C:\Program Files\Git\usr\bin\openssl.exe" genrsa 2048 |
  & "C:\Program Files\Git\usr\bin\openssl.exe" pkcs8 -topk8 -inform PEM -nocrypt -out $HOME\rsa_key.p8
```

If the key is generated with `-nocrypt`, the passphrase secrets are **not required**.

### Base64-encode the private key for GitHub Actions

The workflows expect the key secrets to contain **base64-encoded file content** because they decode the secret at runtime:

```bash
printf '%s' "$SNOWFLAKE_PRIVATE_KEY" | tr -d '\r' | base64 -d > /tmp/snowflake_rsa_key.p8
```

That means the GitHub secret value must be the encoded contents of the `.p8` file, not the raw multiline key.

Examples:

**Windows PowerShell (recommended for this repo)**
```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME\rsa_key.p8"))
```

**Linux**
```bash
base64 -w 0 rsa_key.p8
```

**macOS**
```bash
base64 rsa_key.p8 | tr -d '\n'
```

The resulting single-line output is what you paste into:

- `SNOWFLAKE_PRIVATE_KEY`
- `SNOWFLAKE_PRIVATE_KEY_PROD`

If you are generating the key on Windows, prefer the PowerShell method above over copying the raw file contents. It avoids newline and formatting issues that often cause `base64: invalid input` in GitHub Actions.

### Assign the public key to the Snowflake user

A Snowflake admin must set the public key on each service user.

Examples:

```sql
ALTER USER svc_dbt_ci SET RSA_PUBLIC_KEY = '<public_key_contents>';
ALTER USER svc_dbt_preprod SET RSA_PUBLIC_KEY = '<public_key_contents>';
ALTER USER svc_dbt_prod SET RSA_PUBLIC_KEY = '<public_key_contents>';
```

If CI and preprod share one private key, the corresponding public key must be assigned to both:

- `svc_dbt_ci`
- `svc_dbt_preprod`

### GitHub Secrets (configured in repository settings)

```text
SNOWFLAKE_ACCOUNT
SNOWFLAKE_CI_USER
SNOWFLAKE_STG_USER
SNOWFLAKE_PROD_USER
SNOWFLAKE_PRIVATE_KEY
SNOWFLAKE_PRIVATE_KEY_PROD
SLACK_DATA_ALERTS_WEBHOOK
```

Optional only when keys are encrypted:

```text
SNOWFLAKE_PRIVATE_KEY_PASSPHRASE
SNOWFLAKE_PRIVATE_KEY_PASSPHRASE_PROD
```

### Current secret usage in this repo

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

---

## 5. Auditability

### Who Ran What (via `_dbt_invocation_id`)

Every mart row includes:
```sql
'{{ invocation_id }}' as _dbt_invocation_id
```

To find which run created a specific row:
```sql
select _dbt_invocation_id, count(*) as rows_created
from PROD_DB.MARTS_FINANCE.FCT_REVENUE
where order_date = '2024-01-15'
group by 1;
-- Returns: abc123-def456-... → look this up in GitHub Actions or dbt platform run history
```

### Query History (Snowflake native)

```sql
-- Who queried the PII staging table in the last 7 days?
select
    query_id,
    user_name,
    role_name,
    query_text,
    start_time,
    end_time
from snowflake.account_usage.query_history
where
    database_name = 'PROD_DB'
    and schema_name = 'STAGING'
    and start_time >= dateadd(day, -7, current_timestamp())
order by start_time desc;
```

### Data Access Audit Trail

```sql
-- Create an audit log table updated by dbt on-run-end hook
-- Tracks which models ran, when, and who triggered them

create table if not exists PROD_DB.AUDIT.DBT_RUN_LOG (
    run_id           varchar,
    model_name       varchar,
    schema_name      varchar,
    rows_affected    integer,
    run_status       varchar,
    run_started_at   timestamp_ntz,
    run_completed_at timestamp_ntz,
    triggered_by     varchar
);
```

---

## 6. Right-to-Erasure (DPDP Act Compliance)

The DPDP Act requires ability to delete a specific customer's data on request.

### Implementation Strategy

```sql
-- Procedure: anonymize customer on erasure request
CREATE OR REPLACE PROCEDURE anonymize_customer(customer_id_in VARCHAR)
RETURNS VARCHAR
LANGUAGE SQL
AS $$
BEGIN
    -- 1. Anonymize in raw source (requires coordination with App team)
    -- 2. Force SCD2 snapshot to capture anonymization as a change
    UPDATE PROD_DB.SNAPSHOTS.SNP_CUSTOMERS
    SET
        customer_name = 'ANONYMIZED',
        customer_email = 'deleted@example.com',
        customer_phone = '0000000000',
        dbt_valid_to = current_timestamp()
    WHERE customer_id = :customer_id_in
      AND dbt_valid_to IS NULL;
    
    -- 3. Mask in staging view (staging is a view - source update propagates)
    -- 4. Log the erasure
    INSERT INTO PROD_DB.AUDIT.ERASURE_LOG VALUES (
        :customer_id_in, current_timestamp(), current_user()
    );
    
    RETURN 'Customer ' || :customer_id_in || ' anonymized successfully';
END;
$$;
```

---

## 7. Security Checklist

```
Pre-deployment:
  □ No credentials in code (grep for 'password', 'secret', 'token' in staged files)
  □ profiles.yml.example has no real credentials
  □ All PII columns use {{ mask_pii() }} in staging models
  □ CI uses key-pair auth (not password)
  □ Public keys are assigned to every Snowflake service user used by CI/CD
  □ GitHub private-key secrets contain base64-encoded `.p8` file contents, not raw PEM text
  □ STAGE_DB / PREPROD_DB / PROD_DB exist and are authorized for the intended dbt service roles
  □ CI and deployment warehouses exist and grant USAGE to the dbt service role

Post-deployment:
  □ BI service accounts have only QUICKBITE_BI_ROLE (not SYSADMIN)
  □ Auto-suspend on all warehouses is ≤ 60 seconds
  □ Production STAGING schema access restricted to PII_ANALYST role
  □ Query history review scheduled monthly

Quarterly:
  □ Rotate service account keys
  □ Review role membership - remove stale users
  □ Run DPDP compliance audit (who accessed PII data)
  □ Verify masking policies still active on all PII columns
```

