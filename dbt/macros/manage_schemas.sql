{% macro drop_ci_schemas(run_id) %}
    {% if target.name != 'stage' %}
        {{ log('drop_ci_schemas skipped: target is not stage', info=True) }}
        {{ return('skipped') }}
    {% endif %}

    {% set database_name = target.database %}
    {% set prefix = 'CI_' ~ run_id ~ '_' %}

    {% set schemas_query %}
        select schema_name
        from {{ database_name }}.information_schema.schemata
        where schema_name ilike '{{ prefix }}%'
    {% endset %}

    {% set results = run_query(schemas_query) %}

    {% if execute and results is not none and (results.rows | length) > 0 %}
        {% for row in results.rows %}
            {% set schema_name = row[0] %}
            {% do run_query('drop schema if exists ' ~ adapter.quote(database_name) ~ '.' ~ adapter.quote(schema_name) ~ ' cascade') %}
            {{ log('Dropped stage/CI schema: ' ~ database_name ~ '.' ~ schema_name, info=True) }}
        {% endfor %}
    {% else %}
        {{ log('No stage/CI schemas found for run_id=' ~ run_id, info=True) }}
    {% endif %}

    {{ return('ok') }}
{% endmacro %}


{% macro swap_schemas(keep_backup=true, rollback=false) %}
    {% if target.name != 'prod' %}
        {{ exceptions.raise_compiler_error('swap_schemas can only run against the prod target') }}
    {% endif %}

    {% set managed_schemas = ['STAGING', 'MARTS_FINANCE', 'MARTS_CUSTOMERS', 'MARTS_RESTAURANTS', 'MARTS_OPERATIONS', 'SNAPSHOTS'] %}
    {% set timestamp_suffix = modules.datetime.datetime.utcnow().strftime('%Y%m%d%H%M%S') %}
    {% set missing_candidate_schemas = [] %}

    {% if rollback %}
        {% for schema_name in managed_schemas %}
            {{ log('Rollback requested for schema family ' ~ schema_name ~ '. Manual backup selection is required.', info=True) }}
        {% endfor %}
        {{ return('ok') }}
    {% endif %}

    {#- Preflight: ensure every candidate schema exists before mutating any live schema -#}
    {% for schema_name in managed_schemas %}
        {% set candidate_schema = schema_name ~ '_CANDIDATE' %}
        {% set candidate_exists_query %}
            select schema_name
            from {{ target.database }}.information_schema.schemata
            where upper(schema_name) = upper('{{ candidate_schema }}')
        {% endset %}
        {% set candidate_results = run_query(candidate_exists_query) %}

        {% if execute and (candidate_results is none or (candidate_results.rows | length) == 0) %}
            {% do missing_candidate_schemas.append(candidate_schema) %}
        {% else %}
            {{ log('Confirmed candidate schema exists for publish: ' ~ candidate_schema, info=True) }}
        {% endif %}
    {% endfor %}

    {% if missing_candidate_schemas | length > 0 %}
        {{ exceptions.raise_compiler_error(
            'swap_schemas aborted: missing candidate schemas for prod publish: ' ~
            (missing_candidate_schemas | join(', ')) ~
            '. Build the full managed prod candidate surface before publishing.'
        ) }}
    {% endif %}

    {% for schema_name in managed_schemas %}
        {% set candidate_schema = schema_name ~ '_CANDIDATE' %}
        {% set backup_schema = schema_name ~ '_BACKUP_' ~ timestamp_suffix %}

        {{ log('Publishing schema family ' ~ schema_name ~ ' using candidate ' ~ candidate_schema, info=True) }}

        {% if keep_backup %}
            {% do run_query('alter schema if exists ' ~ adapter.quote(target.database) ~ '.' ~ adapter.quote(schema_name) ~ ' rename to ' ~ adapter.quote(backup_schema)) %}
            {{ log('Renamed live schema to backup: ' ~ schema_name ~ ' -> ' ~ backup_schema, info=True) }}
        {% else %}
            {% do run_query('drop schema if exists ' ~ adapter.quote(target.database) ~ '.' ~ adapter.quote(schema_name) ~ ' cascade') %}
            {{ log('Dropped live schema before publish: ' ~ schema_name, info=True) }}
        {% endif %}

        {% do run_query('alter schema ' ~ adapter.quote(target.database) ~ '.' ~ adapter.quote(candidate_schema) ~ ' rename to ' ~ adapter.quote(schema_name)) %}
        {{ log('Published candidate schema: ' ~ candidate_schema ~ ' -> ' ~ schema_name, info=True) }}
    {% endfor %}

    {{ return('ok') }}
{% endmacro %}


{% macro prepare_wap_candidate_schemas() %}
    {% if target.name != 'prod' %}
        {{ exceptions.raise_compiler_error('prepare_wap_candidate_schemas can only run against the prod target') }}
    {% endif %}

    {% set managed_schemas = ['STAGING', 'MARTS_FINANCE', 'MARTS_CUSTOMERS', 'MARTS_RESTAURANTS', 'MARTS_OPERATIONS', 'SNAPSHOTS'] %}
    {% set missing_live_schemas = [] %}

    {% for schema_name in managed_schemas %}
        {% set live_schema_exists_query %}
            select schema_name
            from {{ target.database }}.information_schema.schemata
            where upper(schema_name) = upper('{{ schema_name }}')
        {% endset %}
        {% set live_schema_results = run_query(live_schema_exists_query) %}

        {% if execute and (live_schema_results is none or (live_schema_results.rows | length) == 0) %}
            {% do missing_live_schemas.append(schema_name) %}
        {% endif %}
    {% endfor %}

    {% if missing_live_schemas | length > 0 %}
        {{ exceptions.raise_compiler_error(
            'WAP candidate bootstrap aborted: missing live schemas: ' ~
            (missing_live_schemas | join(', '))
        ) }}
    {% endif %}

    {% for schema_name in managed_schemas %}
        {% set candidate_schema = schema_name ~ '_CANDIDATE' %}
        {% do run_query(
            'create or replace schema ' ~ adapter.quote(target.database) ~ '.' ~ adapter.quote(candidate_schema) ~
            ' clone ' ~ adapter.quote(target.database) ~ '.' ~ adapter.quote(schema_name)
        ) %}
        {{ log('Cloned live schema into WAP candidate: ' ~ schema_name ~ ' -> ' ~ candidate_schema, info=True) }}
    {% endfor %}

    {{ return('ok') }}
{% endmacro %}

