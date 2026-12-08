with

source as (
    {% if var('use_seed_data', false) %}
        select * from {{ ref('raw_promotions') }}
    {% else %}
        select * from {{ source('quickbite_promotions', 'promotions') }}
    {% endif %}
),

renamed as (
    select
        -- primary key
        promo_id,

        -- promo details
        upper(trim(promo_code))                     as promo_code,
        promo_name,
        promo_description,
        lower(trim(discount_type))                  as discount_type,
        discount_value,
        lower(trim(promo_funder))                   as promo_funder,

        -- eligibility rules
        min_order_value,
        max_redemptions,
        max_redemptions_per_customer,
        is_new_customer_only,
        {% if var('use_seed_data', false) %}
        null::variant                               as eligible_cuisine_types,
        {% else %}
        eligible_cuisine_types,
        {% endif %}

        -- validity window (UTC dates)
        valid_from::date                            as valid_from,
        valid_to::date                              as valid_to,
        is_active,

        -- source metadata
        _fivetran_synced                            as _loaded_at,
        updated_at::timestamp_ntz                   as updated_at

    from source
)

select
    promo_id,
    promo_code,
    promo_name,
    promo_description,
    discount_type,
    discount_value,
    promo_funder,
    min_order_value,
    max_redemptions,
    max_redemptions_per_customer,
    is_new_customer_only,
    eligible_cuisine_types,
    valid_from,
    valid_to,
    is_active,
    _loaded_at,
    updated_at,
    {{ add_audit_columns(
        record_source='FIVETRAN',
        src_filename='RAW.QUICKBITE_PROMOTIONS.PROMOTIONS',
        src_load_dts='_loaded_at',
        hash_columns=['promo_id', 'is_active', 'discount_value', 'updated_at']
    ) }}
from renamed
