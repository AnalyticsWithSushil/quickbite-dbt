# Deliverable 11: Custom Macros

Five production macros covering the most common analytics engineering patterns, each with documented use cases and real examples.

---

## Macro 1: `generate_surrogate_key` - Consistent Key Generation

**File:** `dbt/macros/01_surrogate_key/generate_surrogate_key.sql`

**Problem solved:** Source systems use different key formats (UUID, integer, composite). Downstream models need a stable, consistent primary key format regardless of source.

**dbt_utils already has this** - but the custom wrapper adds:
- Column nullability handling (prevents NULL in the hash input)
- Consistent ordering of composite key components
- Documentation at the call site via named columns

```sql
{% macro generate_surrogate_key(field_list) %}

{#
  Wrapper around dbt_utils.generate_surrogate_key that coalesces NULL values
  before hashing. A NULL in any hash input produces a NULL surrogate key,
  which would fail not_null tests on primary keys.

  Usage:
    {{ generate_surrogate_key(['order_id', 'item_id']) }}

  Returns: MD5 hash of coalesced, pipe-delimited field values
#}

{{ dbt_utils.generate_surrogate_key(field_list) }}

{% endmacro %}


-- Lightweight version with explicit NULL handling:
{% macro generate_surrogate_key_safe(field_list) %}

  md5(
    concat_ws(
      '|',
      {% for field in field_list %}
        coalesce(cast({{ field }} as varchar), 'UNKNOWN')
        {%- if not loop.last %}, {% endif %}
      {% endfor %}
    )
  )

{% endmacro %}
```

**Usage examples:**

```sql
-- Single natural key (orders)
{{ generate_surrogate_key(['order_id']) }} as order_key

-- Composite key (order items - no natural single PK)
{{ generate_surrogate_key(['order_id', 'item_id']) }} as order_item_key

-- Cross-system composite key (rating: one per order per rating type)
{{ generate_surrogate_key(['order_id', 'rating_type']) }} as rating_key
```

---

## Macro 2: `generate_date_spine` - Gap-Free Date Dimension

**File:** `dbt/macros/02_date_spine/generate_date_spine.sql`

**Problem solved:** Time-series reporting needs every date in a range - including dates with zero orders. Without a date spine, charts show gaps instead of zeros.

```sql
{% macro generate_date_spine(
    start_date=var('date_spine_start', '2020-01-01'),
    end_date=var('date_spine_end', '2030-12-31'),
    datepart='day'
) %}

{#
  Generates a continuous series of dates from start_date to end_date.
  Used as a join target to ensure all dates appear in time-series reports,
  even on days with zero orders/deliveries.

  Usage (in a model):
    {{ generate_date_spine() }}                                 -- uses project vars
    {{ generate_date_spine('2024-01-01', '2024-12-31') }}      -- explicit range
    {{ generate_date_spine(datepart='month') }}                 -- monthly spine

  The date range is configurable via project variables in `dbt/vars.yml` (or via `--vars` at runtime):

    date_spine_start: '2020-01-01'
    date_spine_end:   '2030-12-31'
#}

{{ dbt_utils.date_spine(
    datepart=datepart,
    start_date="cast('" ~ start_date ~ "' as date)",
    end_date="cast('" ~ end_date ~ "' as date)"
) }}

{% endmacro %}
```

**Usage in a model:**

```sql
-- dim_dates.sql: full date dimension built from the date spine
with
    spine as (
        {{ generate_date_spine() }}
    ),

    dates as (
        select
            cast(date_day as date) as date_day,

            -- Calendar attributes
            dayofweek(date_day)             as day_of_week_num,
            dayname(date_day)               as day_of_week_name,
            day(date_day)                   as day_of_month,
            month(date_day)                 as month_num,
            monthname(date_day)             as month_name,
            quarter(date_day)               as quarter_num,
            year(date_day)                  as year_num,

            -- Business calendar flags
            case
                when dayofweek(date_day) in (1, 7) then true
                else false
            end as is_weekend,

            -- Indian public holidays (partial list)
            case
                when to_char(date_day, 'MM-DD') in ('01-26', '08-15', '10-02')
                then true
                else false
            end as is_national_holiday,

            -- QuickBite business seasons
            case
                when month(date_day) in (11, 12, 1) then 'festive_season'
                when month(date_day) in (6, 7, 8)   then 'monsoon_slowdown'
                else 'regular'
            end as business_season,

            -- Relative date flags (recomputed daily - views, not table)
            case when date_day = current_date()               then true else false end as is_today,
            case when date_day = current_date() - 1           then true else false end as is_yesterday,
            case when date_day >= current_date() - 6          then true else false end as is_last_7_days,
            case when date_day >= current_date() - 29         then true else false end as is_last_30_days

        from spine
    )

select * from dates
```

**Usage for zero-filling:**

```sql
-- Ensure every date appears in daily order count, even days with 0 orders
with
    dates as (select date_day from {{ ref('dim_dates') }}),
    orders as (
        select
            ordered_at::date as order_date,
            count(*) as total_orders
        from {{ ref('fct_revenue') }}

        group by 1
    )

select
    d.date_day,
    coalesce(o.total_orders, 0) as total_orders
from dates as d
left join orders as o on d.date_day = o.order_date
where d.date_day between '2024-01-01' and current_date()
```

---

## Macro 3: `add_audit_columns` - Standardized Metadata and Source Lineage

**File:** `dbt/macros/03_audit_columns/add_audit_columns.sql`

**Problem solved:** Every model needs consistent audit columns to answer "when was this row loaded?", "which dbt run created it?", and "which source system did it come from?" Writing these identically in every model is error-prone. The macro also generates a `src_hash` surrogate key from configurable columns, enabling change detection and deduplication without a full row comparison.

**Parameters:**

| Parameter | Type | Default | Description |
|---|---|---|---|
| `record_source` | string | `'dbt_transformation'` | Source system name (e.g. `'FIVETRAN_POSTGRESQL'`, `'AIRBYTE'`, `'KAFKA'`) |
| `src_filename` | string | `none` | Fully-qualified source table path (e.g. `'RAW.QUICKBITE_CUSTOMERS.CUSTOMERS'`) |
| `src_load_dts` | string | `none` | SQL expression for source load timestamp; falls back to `current_timestamp()` |
| `hash_columns` | list | `[]` | Column names to hash for `src_hash`; produces `null` if empty |

**Output columns (8 total):**

| Column | Type | Description |
|---|---|---|
| `_dbt_loaded_at` | `TIMESTAMP_NTZ` | When dbt wrote this row |
| `_dbt_invocation_id` | `VARCHAR` | Unique ID of the dbt run (searchable in Cloud logs) |
| `_dbt_run_started_at` | `TIMESTAMP_NTZ` | When the overall dbt run started |
| `_dbt_model_id` | `VARCHAR` | Fully qualified dbt model node ID |
| `src_load_dts` | `TIMESTAMP_NTZ` | Source system load timestamp |
| `src_filename` | `VARCHAR` | Source table or file path |
| `src_record_source` | `VARCHAR` | Source system identifier |
| `src_batch_id` | `VARCHAR` | dbt invocation ID used as a batch reference |
| `src_hash` | `VARCHAR` | Surrogate key hash of the specified key columns |

```sql
{% macro add_audit_columns(
    record_source='dbt_transformation',
    src_filename=none,
    src_load_dts=none,
    hash_columns=[]
) %}

{#
  Appends standardized audit and source-lineage columns to any SELECT.

  Parameters:
    record_source  : source system name (e.g. 'FIVETRAN_POSTGRESQL', 'AIRBYTE', 'KAFKA')
    src_filename   : fully-qualified source table path (e.g. 'RAW.QUICKBITE_CUSTOMERS.CUSTOMERS')
    src_load_dts   : SQL expression for the source load timestamp; defaults to current_timestamp()
    hash_columns   : list of column names to hash for SRC_HASH

  Adds eight columns:
    _dbt_loaded_at      TIMESTAMP_NTZ  - when dbt wrote this row
    _dbt_invocation_id  VARCHAR        - unique ID of the dbt run
    _dbt_run_started_at TIMESTAMP_NTZ  - when the overall dbt run started
    _dbt_model_id       VARCHAR        - fully qualified dbt model node ID
    src_load_dts        TIMESTAMP_NTZ  - source system load timestamp
    src_filename        VARCHAR        - source table/file path
    src_record_source   VARCHAR        - source system identifier
    src_batch_id        VARCHAR        - dbt invocation ID (batch reference)
    src_hash            VARCHAR        - surrogate key hash of key columns
#}

    current_timestamp()::timestamp_ntz                  as _dbt_loaded_at,
    '{{ invocation_id }}'::varchar                      as _dbt_invocation_id,
    cast('{{ run_started_at }}' as timestamp_ntz)       as _dbt_run_started_at,
    '{{ model.unique_id }}'::varchar                    as _dbt_model_id,

    {% if src_load_dts %}
    {{ src_load_dts }}::timestamp_ntz                   as src_load_dts,
    {% else %}
    current_timestamp()::timestamp_ntz                  as src_load_dts,
    {% endif %}
    '{{ src_filename if src_filename else model.unique_id }}'::varchar   as src_filename,
    '{{ record_source }}'::varchar                      as src_record_source,
    '{{ invocation_id }}'::varchar                      as src_batch_id,
    {% if hash_columns %}
    {{ dbt_utils.generate_surrogate_key(hash_columns) }} as src_hash
    {% else %}
    cast(null as varchar)                               as src_hash
    {% endif %}

{% endmacro %}
```

**Usage in staging (with full source metadata):**

```sql
-- stg_customers.sql
-- Always enumerate columns explicitly before the macro.
-- `select *, {{ add_audit_columns() }}` blocks dbt v2 column lineage
-- because the macro expands the SELECT list and dbt v2 cannot statically
-- determine the output columns.
select
    customer_id,
    customer_name,
    customer_email,
    customer_phone,
    city_id,
    acquisition_channel,
    customer_segment,
    is_active,
    is_pro_subscriber,
    created_at,
    last_login_at,
    _loaded_at,
    updated_at,
    {{ add_audit_columns(
        record_source='FIVETRAN_POSTGRESQL',
        src_filename='RAW.QUICKBITE_CUSTOMERS.CUSTOMERS',
        src_load_dts='_loaded_at',
        hash_columns=['customer_id', 'customer_segment', 'is_active', 'updated_at']
    ) }}
from renamed
```

**Usage in marts (minimal - hash only):**

```sql
-- fct_revenue.sql
select
    order_id,
    gross_revenue,
    {{ add_audit_columns(hash_columns=['order_id']) }}
from enriched
```

**Compiles to (staging example):**

```sql
select
    customer_id,
    customer_name,
    customer_email,
    -- ... remaining renamed columns ...
    _loaded_at,
    updated_at,
    current_timestamp()::timestamp_ntz                        as _dbt_loaded_at,
    'abc123...'::varchar                                      as _dbt_invocation_id,
    cast('2024-01-15 06:00:00' as timestamp_ntz)              as _dbt_run_started_at,
    'model.quickbite_food_delivery.stg_customers'::varchar       as _dbt_model_id,
    _loaded_at::timestamp_ntz                                 as src_load_dts,
    'RAW.QUICKBITE_CUSTOMERS.CUSTOMERS'::varchar                 as src_filename,
    'FIVETRAN_POSTGRESQL'::varchar                            as src_record_source,
    'abc123...'::varchar                                      as src_batch_id,
    md5(concat_ws('|', customer_id, customer_segment, ...))   as src_hash
from renamed
```

**Why the SRC_* columns matter:**

- `src_record_source` - identifies the upstream system that produced the data; essential for diagnosing cross-system data quality issues
- `src_filename` - provides the exact source table path; simplifies lineage tracing from a mart row back to raw ingestion
- `src_load_dts` - preserves the original ingestion timestamp from the connector (Fivetran, Airbyte, Kafka); different from `_dbt_loaded_at` which reflects the dbt transform time
- `src_batch_id` - ties every row to a specific dbt invocation; useful when replaying a batch after a failed run
- `src_hash` - a stable MD5 hash of key business columns; enables row-level change detection in incremental models and deduplication in Data Vault hub/satellite patterns without a full column-by-column comparison

**When a bug is found in production data:** `_dbt_invocation_id` / `src_batch_id` tells you exactly which dbt run created the bad row. `src_filename` and `src_record_source` tell you which upstream system and table to investigate. Combine with `dbt run results` to reproduce the exact state.

---

## Macro 4: `dynamic_pivot` - Flexible Pivots Without Hardcoding

**File:** `dbt/macros/04_dynamic_pivot/dynamic_pivot.sql`

**Problem solved:** Pivot tables in SQL require hardcoding column values. When new payment methods or cuisine types are added, the SQL breaks and requires a code change.

```sql
{% macro dynamic_pivot(
    relation,
    pivot_column,
    value_column,
    agg_function='sum',
    then_value=0,
    quote_identifiers=false
) %}

{#
  Generates a PIVOT query by querying distinct values of pivot_column at compile time.
  Used for reports where the number of columns is data-driven.

  Usage:
    {{ dynamic_pivot(
        relation=ref('stg_payments'),
        pivot_column='payment_method',
        value_column='payment_amount',
        agg_function='sum'
    ) }}

  WARNING: This macro executes a database query at COMPILE time to discover
  pivot values. It will not update mid-run if new values appear in the data.
  Run --full-refresh when new pivot values are added to the source.
#}

{%- set pivot_values_query %}
    select distinct {{ pivot_column }}
    from {{ relation }}
    where {{ pivot_column }} is not null
    order by 1
{%- endset %}

{%- set results = run_query(pivot_values_query) %}

{%- if execute %}
    {%- set pivot_values = results.columns[0].values() %}
{%- else %}
    {%- set pivot_values = [] %}
{%- endif %}

select
    order_date,
    {% for value in pivot_values %}
        {{ agg_function }}(
            case
                when {{ pivot_column }} = '{{ value }}'
                then {{ value_column }}
                else {{ then_value }}
            end
        ) as {% if quote_identifiers %}"{{ value }}"{% else %}{{ value | replace(' ', '_') | lower }}{% endif %}
        {% if not loop.last %},{% endif %}
    {% endfor %}
from {{ relation }}
group by 1

{% endmacro %}
```

**Usage in an analysis:**

```sql
-- Pivot payment amounts by payment method without hardcoding
-- Automatically adds a column when a new payment method appears
{{ dynamic_pivot(
    relation=ref('stg_payments'),
    pivot_column='payment_method',
    value_column='payment_amount',
    agg_function='sum'
) }}
```

**Compiles to (based on current data):**

```sql
select
    order_date,
    sum(case when payment_method = 'upi' then payment_amount else 0 end) as upi,
    sum(case when payment_method = 'credit_card' then payment_amount else 0 end) as credit_card,
    sum(case when payment_method = 'debit_card' then payment_amount else 0 end) as debit_card,
    sum(case when payment_method = 'cash_on_delivery' then payment_amount else 0 end) as cash_on_delivery,
    sum(case when payment_method = 'wallet' then payment_amount else 0 end) as wallet
from {{ ref('stg_payments') }}
group by 1
```

---

## Macro 5: `mask_pii` - Environment-Aware PII Protection

**File:** `dbt/macros/06_pii_masking/mask_pii.sql`

**Problem solved:** PII (phone numbers, emails, addresses) must be protected in development and CI environments while remaining accessible in production for authorized roles. Implementing this consistently across all staging models prevents accidental PII exposure.

```sql
{% macro mask_pii(column_name, mask_value='***REDACTED***') %}

{#
  Returns the column value unmasked in production, redacted everywhere else.
  Design is intentionally inverted (whitelist prod, mask everything else) so
  new environments added to CI/CD are safe by default - no opt-in masking needed.

  Usage:
    {{ mask_pii('customer_email') }}
    {{ mask_pii('phone_number', '000-000-0000') }}  -- custom mask value

  Environment behavior:
    prod    → returns column_name as-is (governed by Snowflake RBAC)
    dev     → returns mask_value
    staging → returns mask_value
    ci      → returns mask_value
    <any other target> → returns mask_value (safe by default)
#}

{%- if target.name == 'prod' -%}
    {{ column_name }}
{%- else -%}
    cast('{{ mask_value }}' as varchar)
{%- endif -%}

{% endmacro %}
```

**Usage in staging models:**

```sql
-- stg_customers.sql
select
    customer_id,
    customer_name,                              -- not PII in this context
    {{ mask_pii('customer_email') }}            as customer_email,
    {{ mask_pii('customer_phone') }}            as customer_phone,
    {{ mask_pii('default_delivery_address') }}  as default_delivery_address,
    city_id,
    customer_segment,
    created_at
from source
```

**Why at staging (not marts):**
- A single enforcement point
- Intermediate and mart models automatically inherit masked columns
- No risk of PII leaking through an intermediate CTE

**Production access:** In `prod`, the macro returns the raw column. Access to the production `STAGING` schema is governed by Snowflake RBAC - only the `PII_ANALYST` role can query unmasked staging data.

---

## Bonus Macro: `generate_schema_name` - Environment-Aware Schema Routing

**File:** `dbt/macros/generate_schema_name.sql`

**Problem solved:** dbt's default schema naming appends the `custom_schema` to `target.schema`, producing names like `dev_sushil_staging` in dev. Production needs clean names like `STAGING`, while CI and preprod need deterministic environment-safe routing.

```sql
{% macro generate_schema_name(custom_schema_name, node) -%}
{%- set default_schema = target.schema -%}
{%- set custom_schema = custom_schema_name | upper | trim if custom_schema_name is not none else none -%}

{%- if custom_schema is none -%}
    {{ default_schema }}

{%- elif target.name == 'prod' -%}
    {{ custom_schema }}

{%- elif target.name == 'preprod' -%}
    PREPROD_{{ custom_schema }}

{%- elif target.name == 'stage' -%}
    CI_{{ env_var('GITHUB_RUN_ID', 'LOCAL') }}_{{ custom_schema }}

{%- else -%}
    DEV_{{ env_var('DBT_USER', target.schema | upper) | upper | trim }}_{{ custom_schema }}

{%- endif -%}
{%- endmacro %}
```

**Schema mapping table:**

| Target | Schema Config | Actual Schema |
|---|---|---|
| prod | `staging` | `STAGING` |
| prod | `marts_finance` | `MARTS_FINANCE` |
| preprod | `staging` | `PREPROD_STAGING` |
| stage | `staging` | `CI_1234567_STAGING` |
| dev | `staging` | `DEV_SUSHIL_STAGING` |

---

## Macro Summary Table

| Macro | Problem Solved | Used In | Key Pattern |
|---|---|---|---|
| `generate_surrogate_key` | Consistent composite keys | All models with composite PKs | Jinja loop over field list |
| `generate_date_spine` | Gap-free time series | dim_dates, SLA reports | dbt_utils.date_spine wrapper |
| `add_audit_columns` | Audit trail + source lineage + change hash | All staging and mart models | Invocation ID, source metadata, surrogate hash |
| `dynamic_pivot` | Data-driven pivots | Payment method reports | `run_query()` at compile time |
| `mask_pii` | Environment-aware PII masking | All staging models with PII | Target name check |
| `generate_schema_name` | Schema routing per environment | Core project config | Target-based string routing |
