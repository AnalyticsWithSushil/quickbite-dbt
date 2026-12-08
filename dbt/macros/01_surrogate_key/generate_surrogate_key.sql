{% macro generate_surrogate_key(field_list) %}
    {# 
        Generates a deterministic surrogate key from one or more columns.
        Uses SHA2_HEX for Snowflake compatibility.
        Null values are replaced with '_dbt_utils_surrogate_key_null_'
        to ensure null-safe hashing.
    #}
    to_varchar(
        sha2(
            concat_ws(
                '|',
                {% for field in field_list %}
                coalesce(cast({{ field }} as varchar), '_dbt_utils_surrogate_key_null_')
                {% if not loop.last %}, {% endif %}
                {% endfor %}
            )
        )
    )
{% endmacro %}


