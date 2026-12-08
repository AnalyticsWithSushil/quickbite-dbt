# Food Delivery Analytics Platform - Project Architecture

> Single source of truth for architecture, lineage, and source-to-target mapping.
> Keep this file aligned with the actual dbt project under `dbt/`.

---

## Table of Contents

1. [Architecture Overview](#1-architecture-overview)
2. [Source Systems](#2-source-systems)
3. [Seed Data (Local Dev)](#3-seed-data-local-dev)
4. [ER Diagram - Source Layer](#4-er-diagram--source-layer)
5. [ER Diagram - Staging Layer](#5-er-diagram--staging-layer)
6. [ER Diagram - Mart Layer](#6-er-diagram--mart-layer)
7. [Full Lineage - Source to Mart](#7-full-lineage--source-to-mart)
8. [Source-to-Target Mapping](#8-source-to-target-mapping)
9. [Incremental Strategy Reference](#9-incremental-strategy-reference)
10. [Business Metrics Glossary](#10-business-metrics-glossary)
11. [Audit Columns Reference](#11-audit-columns-reference)

---

## 1. Architecture Overview

```text
┌─────────────────────────────────────────────────────────────────────┐
│  INGESTION LAYER                                                    │
│  Fivetran · Airbyte                                                 │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  RAW LAYER  ·  Snowflake database: RAW                             │
│  Source schemas include QUICKBITE_CUSTOMERS, QUICKBITE_TRANSACTIONAL,    │
│  QUICKBITE_PAYMENTS, QUICKBITE_DELIVERY, QUICKBITE_ENGAGEMENT,              │
│  QUICKBITE_RESTAURANTS, QUICKBITE_PROMOTIONS, QUICKBITE_GEOGRAPHY,          │
│  and QUICKBITE_SUPPORT                                                 │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  STAGING LAYER  ·  Schema: STAGING  ·  Materialized: Views         │
│  Source-aligned `stg_*` models by domain                           │
│  Renaming, casting, masking, normalization, audit propagation      │
│  One model per source table; no business-facing joins              │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  SNAPSHOT LAYER  ·  Schema: SNAPSHOTS                              │
│  Centralized in `dbt/snapshots/snapshots.yml`                      │
│  Includes customer, restaurant, delivery-partner, payment,         │
│  and support-ticket history surfaces                               │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  INTERMEDIATE LAYER  ·  Ephemeral                                  │
│  Reusable joins, business logic, and shared enrichment             │
│  Core models include `int_orders_enriched`,                        │
│  `int_customer_order_history`, `int_delivery_performance`,         │
│  `int_restaurant_metrics`, and `int_payment_reconciliation`        │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  MART LAYER  ·  Subject-area marts                                 │
│  CUSTOMERS:   dim_customers, fct_customer_orders,                  │
│               fct_customer_lifetime_value                          │
│  FINANCE:     fct_revenue, fct_refunds, dim_payment_methods,       │
│               fct_payments_history                                 │
│  OPERATIONS:  fct_deliveries, fct_delivery_sla,                    │
│               fct_delivery_sla_hourly, fct_delivery_event_log,     │
│               dim_delivery_partners                                │
│  RESTAURANTS: dim_restaurants, fct_restaurant_revenue              │
│  UTILITIES:   dim_dates                                            │
└────────────────────────────┬────────────────────────────────────────┘
                             │
                             ▼
┌─────────────────────────────────────────────────────────────────────┐
│  SEMANTIC LAYER                                                    │
│  Governed revenue/order metrics plus curated Python-derived ratios │
│  Current semantic files: `sem_orders.yml`, `sem_python_metrics.yml`│
└─────────────────────────────────────────────────────────────────────┘
```

**Tech stack:** Snowflake · dbt v2 / dbt on Snowflake · Elementary · dbt_utils · dbt_expectations

---

## 2. Source Systems

| # | Source Name | Schema | Loader | Frequency | Tables |
|---|-------------|--------|--------|-----------|--------|
| 1 | quickbite_customers | RAW.QUICKBITE_CUSTOMERS | Fivetran (PostgreSQL) | 6 h | customers, customer_addresses |
| 2 | quickbite_transactional | RAW.QUICKBITE_TRANSACTIONAL | Fivetran CDC | 15 min | orders, order_items |
| 3 | quickbite_payments | RAW.QUICKBITE_PAYMENTS | landed payment ingestion | Near real-time / batch landed sync | payments, payment_methods |

| 4 | quickbite_delivery | RAW.QUICKBITE_DELIVERY | Fivetran (MongoDB) | 2 h | delivery_partners, deliveries |
| 5 | quickbite_engagement | RAW.QUICKBITE_ENGAGEMENT | Airbyte | 1 h | ratings, reviews |
| 6 | quickbite_geography | RAW.QUICKBITE_GEOGRAPHY | Fivetran | Daily | cities, areas |
| 7 | quickbite_restaurants | RAW.QUICKBITE_RESTAURANTS | Fivetran | 6 h | restaurants, menu_items |
| 8 | quickbite_promotions | RAW.QUICKBITE_PROMOTIONS | Fivetran | 1 h | promotions, promo_redemptions |
| 9 | quickbite_support | RAW.QUICKBITE_SUPPORT | Airbyte | 30 min | support_tickets, ticket_comments |

---

## 3. Seed Data (Local Dev)

Used when `use_seed_data: true` in `dbt/vars.yml` (or overridden at runtime with `--vars`). These CSV seeds mirror source table columns and are intended as lightweight fallback/demo fixtures when `RAW.*` is unavailable.

For realistic local validation volume, prefer the generator-backed dev quick-load in `data_generators/orchestrate.py --step dev`, which creates FK-consistent development data in `RAW.*` and allows dbt to run with `use_seed_data: false`.

| Seed File | Mirrors Source | Schema Loaded To | Typical Role |
|-----------|---------------|-----------------|--------------|
| raw_customers.csv | quickbite_customers.customers | DEV_…_RAW_QUICKBITE_CUSTOMERS | lightweight fallback |
| raw_orders.csv | quickbite_transactional.orders | DEV_…_RAW_QUICKBITE_TRANSACTIONAL | lightweight fallback |
| raw_order_items.csv | quickbite_transactional.order_items | DEV_…_RAW_QUICKBITE_TRANSACTIONAL | lightweight fallback |
| raw_payments.csv | quickbite_payments.payments | DEV_…_RAW_QUICKBITE_PAYMENTS | lightweight fallback |
| raw_deliveries.csv | quickbite_delivery.deliveries | DEV_…_RAW_QUICKBITE_DELIVERY | lightweight fallback |
| raw_delivery_partners.csv | quickbite_delivery.delivery_partners | DEV_…_RAW_QUICKBITE_DELIVERY | lightweight fallback |
| raw_restaurants.csv | quickbite_restaurants.restaurants | DEV_…_RAW_QUICKBITE_RESTAURANTS | lightweight fallback |
| raw_menu_items.csv | quickbite_restaurants.menu_items | DEV_…_RAW_QUICKBITE_RESTAURANTS | lightweight fallback |
| raw_ratings.csv | quickbite_engagement.ratings | DEV_…_RAW_QUICKBITE_ENGAGEMENT | lightweight fallback |
| raw_promotions.csv | quickbite_promotions.promotions | DEV_…_RAW_QUICKBITE_PROMOTIONS | lightweight fallback |
| raw_promo_redemptions.csv | quickbite_promotions.promo_redemptions | DEV_…_RAW_QUICKBITE_PROMOTIONS | lightweight fallback |
| raw_areas.csv | quickbite_geography.areas | DEV_…_RAW_QUICKBITE_GEOGRAPHY | lightweight fallback |
| raw_support_tickets.csv | quickbite_support.support_tickets | DEV_…_RAW_QUICKBITE_SUPPORT | lightweight fallback |
| seed_city_tiers.csv | quickbite_geography.cities | DEV_…_REFERENCE | reference seed |
| seed_cuisine_categories.csv | *(reference only)* | DEV_…_REFERENCE | reference seed |

---



## 4. ER Diagram - Source Layer

```mermaid
erDiagram
    CUSTOMERS {
        varchar customer_id PK
        varchar customer_name
        varchar customer_email
        varchar customer_phone
        varchar city_id FK
        varchar acquisition_channel
        timestamp created_at
        timestamp _fivetran_synced
    }
    CUSTOMER_ADDRESSES {
        varchar address_id PK
        varchar customer_id FK
        boolean is_default
        timestamp _fivetran_synced
    }
    ORDERS {
        varchar order_id PK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar delivery_partner_id FK
        varchar city_id FK
        varchar promo_id FK
        number subtotal_amount
        number delivery_fee
        number total_amount
        varchar order_status
        timestamp ordered_at
        timestamp _fivetran_synced
    }
    ORDER_ITEMS {
        varchar order_item_id PK
        varchar order_id FK
        varchar menu_item_id FK
        integer quantity
        number unit_price
        number item_subtotal
        timestamp _fivetran_synced
    }
    PAYMENTS {
        varchar payment_id PK
        varchar order_id FK
        varchar payment_status
        varchar payment_method
        number payment_amount
        number gateway_fee
        timestamp paid_at
        timestamp _loaded_at
    }
    PAYMENT_METHODS {
        varchar payment_method_id PK
        varchar payment_method_name
        float gateway_fee_rate
    }
    DELIVERIES {
        varchar delivery_id PK
        varchar order_id FK
        varchar delivery_partner_id FK
        varchar delivery_status
        timestamp assigned_at
        timestamp picked_up_at
        timestamp delivered_at
        float delivery_distance_km
        timestamp _fivetran_synced
    }
    DELIVERY_PARTNERS {
        varchar delivery_partner_id PK
        varchar partner_name
        varchar vehicle_type
        varchar home_city_id FK
        boolean is_verified
        boolean is_active
        timestamp onboarded_at
        timestamp _fivetran_synced
    }
    RATINGS {
        varchar rating_id PK
        varchar order_id FK
        varchar customer_id FK
        varchar restaurant_id FK
        integer food_rating
        integer delivery_rating
        float overall_rating
        timestamp rated_at
        timestamp _airbyte_extracted_at
    }
    RESTAURANTS {
        varchar restaurant_id PK
        varchar restaurant_name
        varchar city_id FK
        varchar cuisine_type
        varchar restaurant_tier
        float commission_rate
        float overall_rating
        boolean is_active
        timestamp created_at
        timestamp _fivetran_synced
    }
    MENU_ITEMS {
        varchar menu_item_id PK
        varchar restaurant_id FK
        varchar item_name
        varchar item_category
        number base_price
        boolean is_vegetarian
        boolean is_available
        timestamp _fivetran_synced
    }
    CITIES {
        varchar city_id PK
        varchar city_name
        varchar state
        varchar tier
        boolean is_metro
        boolean is_active
        date launch_date
        timestamp _fivetran_synced
    }
    AREAS {
        varchar area_id PK
        varchar city_id FK
        varchar area_name
        varchar pin_code
        timestamp _fivetran_synced
    }
    PROMOTIONS {
        varchar promo_id PK
        varchar promo_code
        varchar discount_type
        number discount_value
        varchar promo_funder
        date valid_from
        date valid_to
        boolean is_active
        timestamp _fivetran_synced
    }
    PROMO_REDEMPTIONS {
        varchar redemption_id PK
        varchar order_id FK
        varchar promo_id FK
        varchar customer_id FK
        number discount_amount_applied
        varchar redemption_status
        timestamp redeemed_at
        timestamp _fivetran_synced
    }
    SUPPORT_TICKETS {
        varchar ticket_id PK
        varchar customer_id FK
        varchar order_id FK
        varchar ticket_category
        varchar ticket_status
        integer csat_score
        timestamp created_at
        timestamp resolved_at
        timestamp _airbyte_extracted_at
    }

    CUSTOMERS ||--o{ CUSTOMER_ADDRESSES : "has"
    CUSTOMERS ||--o{ ORDERS : "places"
    ORDERS ||--o{ ORDER_ITEMS : "contains"
    ORDERS ||--o| PAYMENTS : "paid via"
    ORDERS ||--o| DELIVERIES : "fulfilled by"
    ORDERS }o--o| PROMOTIONS : "uses"
    PROMOTIONS ||--o{ PROMO_REDEMPTIONS : "redeemed in"
    PROMO_REDEMPTIONS }o--|| ORDERS : "applied to"
    PROMO_REDEMPTIONS }o--|| CUSTOMERS : "redeemed by"
    DELIVERY_PARTNERS ||--o{ DELIVERIES : "executes"
    DELIVERY_PARTNERS }o--|| CITIES : "based in"
    RESTAURANTS ||--o{ MENU_ITEMS : "offers"
    RESTAURANTS }o--|| CITIES : "located in"
    ORDERS }o--|| RESTAURANTS : "ordered from"
    ORDER_ITEMS }o--|| MENU_ITEMS : "selects"
    CUSTOMERS }o--|| CITIES : "lives in"
    CITIES ||--o{ AREAS : "contains"
    ORDERS ||--o| RATINGS : "rated via"
    ORDERS ||--o| SUPPORT_TICKETS : "raised for"
    PAYMENT_METHODS ||--o{ PAYMENTS : "classifies"
```

---

## 5. ER Diagram - Staging Layer

```mermaid
erDiagram
    STG_CUSTOMERS {
        varchar customer_id PK
        varchar customer_name
        varchar customer_email
        varchar customer_phone
        varchar city_id FK
        varchar acquisition_channel
        varchar customer_segment
        boolean is_active
        boolean is_pro_subscriber
        timestamp created_at
        timestamp last_login_at
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_ORDERS {
        varchar order_id PK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar delivery_partner_id FK
        varchar city_id FK
        varchar promo_id FK
        number subtotal_amount
        number delivery_fee
        number platform_fee
        number promo_discount_amount
        number gst_amount
        number total_amount
        varchar order_status
        varchar cancellation_reason
        timestamp ordered_at
        timestamp accepted_at
        timestamp prepared_at
        timestamp picked_up_at
        timestamp delivered_at
        timestamp cancelled_at
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_ORDER_ITEMS {
        varchar order_item_id PK
        varchar order_id FK
        varchar menu_item_id FK
        varchar restaurant_id FK
        varchar item_name
        varchar item_category
        boolean is_vegetarian
        integer quantity
        number unit_price
        number item_subtotal
        timestamp _loaded_at
    }
    STG_PAYMENTS {
        varchar payment_id PK
        varchar order_id FK
        varchar payment_status
        varchar payment_method
        number payment_amount
        number gateway_fee
        number net_amount
        timestamp paid_at
        timestamp settlement_date
        timestamp _loaded_at
    }
    STG_DELIVERIES {
        varchar delivery_id PK
        varchar order_id FK
        varchar delivery_partner_id FK
        varchar delivery_status
        varchar failure_reason
        timestamp assigned_at
        timestamp en_route_restaurant_at
        timestamp arrived_restaurant_at
        timestamp picked_up_at
        timestamp delivered_at
        float delivery_distance_km
        float route_distance_km
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_DELIVERY_PARTNERS {
        varchar delivery_partner_id PK
        varchar partner_name
        varchar vehicle_type
        varchar home_city_id FK
        boolean is_verified
        boolean is_active
        integer total_deliveries_completed
        float average_rating
        float acceptance_rate
        timestamp onboarded_at
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_RESTAURANTS {
        varchar restaurant_id PK
        varchar restaurant_name
        varchar cuisine_type
        varchar restaurant_tier
        varchar city_id FK
        boolean is_active
        boolean is_verified
        boolean is_purely_vegetarian
        float commission_rate
        float overall_rating
        integer total_ratings_count
        integer average_prep_time_minutes
        number minimum_order_amount
        timestamp created_at
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_RATINGS {
        varchar rating_id PK
        varchar order_id FK
        varchar customer_id FK
        varchar restaurant_id FK
        integer food_rating
        integer delivery_rating
        float overall_rating
        boolean is_positive
        boolean is_negative
        timestamp rated_at
        timestamp _loaded_at
    }
    STG_CITIES {
        varchar city_id PK
        varchar city_name
        varchar state
        varchar city_tier
        boolean is_metro
        boolean is_active
        date launch_date
        timestamp _loaded_at
    }
    STG_PROMOTIONS {
        varchar promo_id PK
        varchar promo_code
        varchar promo_name
        varchar discount_type
        number discount_value
        varchar promo_funder
        number min_order_value
        boolean is_active
        date valid_from
        date valid_to
        timestamp updated_at
        timestamp _loaded_at
    }
    STG_PROMO_REDEMPTIONS {
        varchar redemption_id PK
        varchar order_id FK
        varchar promo_id FK
        varchar customer_id FK
        number discount_amount_applied
        varchar redemption_status
        timestamp redeemed_at
        timestamp _loaded_at
    }
    STG_SUPPORT_TICKETS {
        varchar ticket_id PK
        varchar customer_id FK
        varchar order_id FK
        varchar ticket_category
        varchar ticket_status
        varchar priority
        varchar resolution_code
        integer csat_score
        boolean is_positive_csat
        integer minutes_to_first_response
        integer minutes_to_resolution
        timestamp created_at
        timestamp first_response_at
        timestamp resolved_at
        timestamp updated_at
        timestamp _loaded_at
    }

    STG_CUSTOMERS ||--o{ STG_ORDERS : "places"
    STG_ORDERS ||--o{ STG_ORDER_ITEMS : "contains"
    STG_ORDERS ||--o| STG_PAYMENTS : "paid via"
    STG_ORDERS ||--o| STG_DELIVERIES : "fulfilled by"
    STG_ORDERS }o--o| STG_PROMOTIONS : "uses"
    STG_PROMOTIONS ||--o{ STG_PROMO_REDEMPTIONS : "redeemed in"
    STG_DELIVERY_PARTNERS ||--o{ STG_DELIVERIES : "executes"
    STG_DELIVERY_PARTNERS }o--|| STG_CITIES : "based in"
    STG_RESTAURANTS ||--o{ STG_ORDERS : "receives"
    STG_ORDER_ITEMS }o--|| STG_RESTAURANTS : "belongs to"
    STG_CUSTOMERS }o--|| STG_CITIES : "lives in"
    STG_RESTAURANTS }o--|| STG_CITIES : "located in"
    STG_ORDERS ||--o| STG_RATINGS : "rated in"
    STG_ORDERS ||--o| STG_SUPPORT_TICKETS : "raised for"
```

---

## 6. ER Diagram - Mart Layer

```mermaid
erDiagram
    DIM_CUSTOMERS {
        varchar customer_key PK
        varchar customer_id
        varchar customer_name
        varchar customer_email
        varchar city_id FK
        varchar acquisition_channel
        varchar customer_segment
        boolean is_active
        boolean is_pro_subscriber
        date first_order_date
        date last_order_date
        integer total_orders
        number lifetime_gross_revenue
        number average_order_value
        varchar churn_risk_tier
        boolean is_active_30d
        timestamp dbt_valid_from
        timestamp dbt_valid_to
    }
    FCT_CUSTOMER_ORDERS {
        varchar order_id PK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar city_id FK
        varchar customer_segment
        varchar acquisition_channel
        boolean is_pro_subscriber
        date first_order_date
        integer customer_order_number
        varchar order_status
        number total_amount
        number promo_discount_amount
        integer total_items
        timestamp ordered_at
        date order_date
        boolean is_weekend_order
        integer total_delivery_minutes
        timestamp updated_at
    }
    FCT_CUSTOMER_LIFETIME_VALUE {
        varchar customer_key PK
        varchar customer_id
        varchar customer_segment
        varchar acquisition_channel
        varchar city_id FK
        number realized_ltv
        number predicted_future_ltv
        number total_predicted_ltv
        number average_order_value
        float monthly_order_rate
        varchar ltv_tier
        varchar churn_risk_tier
        boolean is_active_30d
        date first_order_date
        date last_order_date
    }
    FCT_REVENUE {
        varchar order_id PK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar delivery_partner_id FK
        varchar city_id FK
        varchar promo_id FK
        varchar order_status
        number gross_revenue
        number net_revenue
        number platform_commission
        number delivery_fee_revenue
        number promo_discount_amount
        number gst_amount
        varchar payment_method
        boolean is_reconciled
        date order_date
        timestamp ordered_at
        timestamp updated_at
    }
    FCT_REFUNDS {
        date refund_date PK
        varchar order_id PK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar city_id FK
        number refunded_amount
        varchar payment_method
    }
    DIM_PAYMENT_METHODS {
        varchar payment_method_key PK
        varchar payment_method
        varchar payment_method_group
    }

    FCT_DELIVERIES {
        varchar delivery_id PK
        varchar order_id FK
        varchar delivery_partner_id FK
        varchar customer_id FK
        varchar restaurant_id FK
        varchar city_id FK
        varchar delivery_status
        boolean is_on_time_delivery
        boolean is_sla_breach
        integer total_delivery_minutes
        float delivery_distance_km
        integer minutes_partner_to_restaurant
        integer minutes_restaurant_to_customer
        timestamp delivered_at
        date order_date
        timestamp updated_at
    }
    FCT_DELIVERY_SLA {
        date delivery_date PK
        varchar city_id PK
        varchar city_name
        varchar city_tier
        integer total_deliveries
        integer successful_deliveries
        integer on_time_deliveries
        integer sla_breach_deliveries
        float on_time_delivery_rate
        float sla_breach_rate
        float avg_delivery_minutes
        float p50_delivery_minutes
        float p75_delivery_minutes
        float p95_delivery_minutes
    }
    DIM_DELIVERY_PARTNERS {
        varchar delivery_partner_key PK
        varchar delivery_partner_id
        varchar partner_name
        varchar vehicle_type
        varchar home_city_id FK
        boolean is_verified
        integer total_deliveries_completed
        float lifetime_avg_rating
        integer deliveries_last_30d
        float on_time_rate_last_30d
        float avg_delivery_minutes_last_30d
        timestamp onboarded_at
    }
    DIM_RESTAURANTS {
        varchar restaurant_key PK
        varchar restaurant_id
        varchar restaurant_name
        varchar cuisine_type
        varchar restaurant_tier
        varchar city_id FK
        float commission_rate
        boolean is_active
        boolean is_purely_vegetarian
        integer orders_last_30d
        number revenue_last_30d
        float avg_rating_last_30d
        boolean is_high_rated
        timestamp created_at
        timestamp dbt_valid_from
        timestamp dbt_valid_to
    }
    FCT_RESTAURANT_REVENUE {
        date order_date PK
        varchar restaurant_id PK
        varchar city_id FK
        integer total_orders
        integer unique_customers
        number gross_revenue
        number platform_commission_earned
        number restaurant_net_revenue
        number promo_discounts_absorbed
        number avg_order_value
        float daily_avg_rating
        float avg_delivery_minutes
        float avg_prep_minutes
        float on_time_rate
    }
    DIM_DATES {
        date date_day PK
        varchar day_of_week_name
        varchar business_season
    }


    DIM_CUSTOMERS ||--o{ FCT_CUSTOMER_ORDERS : "places"
    DIM_CUSTOMERS ||--o| FCT_CUSTOMER_LIFETIME_VALUE : "has LTV"
    FCT_REVENUE }o--|| DIM_CUSTOMERS : "customer"
    FCT_REVENUE }o--|| DIM_RESTAURANTS : "restaurant"
    FCT_REVENUE }o--|| DIM_PAYMENT_METHODS : "paid with"
    FCT_REVENUE }o--|| DIM_DATES : "on date"
    FCT_DELIVERIES }o--|| DIM_DELIVERY_PARTNERS : "by partner (PIT-aligned)"

    FCT_DELIVERIES }o--|| DIM_RESTAURANTS : "from restaurant"

    FCT_DELIVERIES }o--|| DIM_DATES : "on date"
    FCT_DELIVERY_SLA }o--|| DIM_DATES : "on date"
    FCT_RESTAURANT_REVENUE }o--|| DIM_RESTAURANTS : "for restaurant"
    FCT_RESTAURANT_REVENUE }o--|| DIM_DATES : "on date"
    FCT_CUSTOMER_ORDERS }o--|| DIM_RESTAURANTS : "from restaurant"
    FCT_CUSTOMER_ORDERS }o--|| DIM_DATES : "on date"
    FCT_REFUNDS }o--|| DIM_DATES : "on date"
```

---

## 7. Full Lineage - Source to Mart

```mermaid
flowchart TD
    subgraph SOURCES["RAW SOURCES"]
        S1[quickbite_customers\ncustomers]
        S2[quickbite_transactional\norders · order_items]
        S3[quickbite_payments\npayments]
        S4[quickbite_delivery\ndeliveries · partners]
        S5[quickbite_engagement\nratings]
        S6[quickbite_geography\ncities · areas]
        S7[quickbite_restaurants\nrestaurants · menu_items]
        S8[quickbite_promotions\npromos · redemptions]
        S9[quickbite_support\ntickets]
    end

    subgraph STAGING["STAGING  ·  Views"]
        T1[stg_customers]
        T2[stg_orders]
        T3[stg_order_items]
        T4[stg_payments]
        T5[stg_deliveries]
        T6[stg_delivery_partners]
        T7[stg_ratings]
        T8[stg_cities]
        T9[stg_restaurants]
        T10[stg_promotions]
        T11[stg_promo_redemptions]
        T12[stg_support_tickets]
    end

    subgraph SNAPSHOTS["SNAPSHOTS  ·  SCD Type 2"]
        SN1[snp_customers]
        SN2[snp_restaurants]
    end

    subgraph INTERMEDIATE["INTERMEDIATE  ·  Ephemeral"]
        I1[int_orders_enriched\nCORE HUB]
        I2[int_customer_order_history]
        I3[int_delivery_performance]
        I4[int_restaurant_metrics]
        I5[int_payment_reconciliation]
    end

    subgraph CUSTOMERS["MART: CUSTOMERS"]
        M1[dim_customers]
        M2[fct_customer_orders]
        M3[fct_customer_lifetime_value]
    end

    subgraph FINANCE["MART: FINANCE"]
        M4[fct_revenue]
        M5[fct_refunds]
        M6[dim_payment_methods]
    end

    subgraph OPERATIONS["MART: OPERATIONS"]
        M7[fct_deliveries]
        M8[fct_delivery_sla]
        M9[dim_delivery_partners]
    end

    subgraph RESTAURANTS["MART: RESTAURANTS"]
        M10[fct_restaurant_revenue]
        M11[dim_restaurants]
    end

    subgraph UTILITIES["MART: UTILITIES"]
        M12[dim_dates]
    end

    S1 --> T1
    S2 --> T2 & T3
    S3 --> T4
    S4 --> T5 & T6
    S5 --> T7
    S6 --> T8
    S7 --> T9
    S8 --> T10 & T11
    S9 --> T12

    T1 --> SN1
    T9 --> SN2

    T2 & T3 & T1 & T9 & T8 --> I1
    I1 --> I2
    T5 & I1 & T8 --> I3
    I1 & T7 --> I4
    T4 & I1 --> I5

    SN1 & I2 --> M1
    I1 & I2 --> M2
    T1 & I2 & T8 --> M3
    I1 & I5 --> M4
    I1 & T4 --> M5
    T4 --> M6
    T5 & I1 & T6 --> M7
    I3 --> M8
    T6 & M7 --> M9
    I4 & T9 --> M10
    SN2 & M10 & T8 --> M11
```

---

## 8. Source-to-Target Mapping

### 8.1 Staging - Customers

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_customers | customers | customer_id | none | stg_customers | customer_id | varchar | not_null, unique |
| quickbite_customers | customers | customer_name | none | stg_customers | customer_name | varchar | not_null |
| quickbite_customers | customers | customer_email | `mask_pii()` in non-prod | stg_customers | customer_email | varchar | not_null |
| quickbite_customers | customers | customer_phone | `mask_pii()` in non-prod | stg_customers | customer_phone | varchar | - |
| quickbite_customers | customers | city_id | cast varchar | stg_customers | city_id | varchar | not_null |
| quickbite_customers | customers | acquisition_channel | lower/trim | stg_customers | acquisition_channel | varchar | not_null, accepted_values |
| quickbite_customers | customers | customer_segment | lower/trim | stg_customers | customer_segment | varchar | not_null, accepted_values |
| quickbite_customers | customers | is_active | none | stg_customers | is_active | boolean | not_null |
| quickbite_customers | customers | is_pro_subscriber | none | stg_customers | is_pro_subscriber | boolean | not_null |
| quickbite_customers | customers | created_at | cast timestamp_ntz | stg_customers | created_at | timestamp_ntz | not_null |
| quickbite_customers | customers | last_login_at | cast timestamp_ntz | stg_customers | last_login_at | timestamp_ntz | - |
| quickbite_customers | customers | updated_at | cast timestamp_ntz | stg_customers | updated_at | timestamp_ntz | not_null |
| quickbite_customers | customers | _fivetran_synced | renamed | stg_customers | _loaded_at | timestamp_ntz | not_null |

### 8.2 Staging - Orders

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_transactional | orders | order_id | none | stg_orders | order_id | varchar | not_null, unique |
| quickbite_transactional | orders | customer_id | none | stg_orders | customer_id | varchar | not_null |
| quickbite_transactional | orders | restaurant_id | none | stg_orders | restaurant_id | varchar | not_null |
| quickbite_transactional | orders | delivery_partner_id | none | stg_orders | delivery_partner_id | varchar | - |
| quickbite_transactional | orders | city_id | none | stg_orders | city_id | varchar | not_null |
| quickbite_transactional | orders | promo_id | none | stg_orders | promo_id | varchar | - |
| quickbite_transactional | orders | subtotal_amount | none | stg_orders | subtotal_amount | number | not_null, not_negative |
| quickbite_transactional | orders | delivery_fee | none | stg_orders | delivery_fee | number | not_null, not_negative |
| quickbite_transactional | orders | platform_fee | none | stg_orders | platform_fee | number | not_null, not_negative |
| quickbite_transactional | orders | promo_discount_amount | none | stg_orders | promo_discount_amount | number | not_null, not_negative |
| quickbite_transactional | orders | tax_amount | renamed | stg_orders | gst_amount | number | not_null, not_negative |
| quickbite_transactional | orders | total_amount | none | stg_orders | total_amount | number | not_null, between 0-100000 |
| quickbite_transactional | orders | order_status | lower/trim | stg_orders | order_status | varchar | not_null, accepted_values |
| quickbite_transactional | orders | cancellation_reason | lower/trim | stg_orders | cancellation_reason | varchar | - |
| quickbite_transactional | orders | is_contactless_delivery | none | stg_orders | is_contactless_delivery | boolean | - |
| quickbite_transactional | orders | ordered_at | cast timestamp_ntz | stg_orders | ordered_at | timestamp_ntz | not_null |
| quickbite_transactional | orders | accepted_at | cast timestamp_ntz | stg_orders | accepted_at | timestamp_ntz | - |
| quickbite_transactional | orders | prepared_at | cast timestamp_ntz | stg_orders | prepared_at | timestamp_ntz | - |
| quickbite_transactional | orders | picked_up_at | cast timestamp_ntz | stg_orders | picked_up_at | timestamp_ntz | - |
| quickbite_transactional | orders | delivered_at | cast timestamp_ntz | stg_orders | delivered_at | timestamp_ntz | - |
| quickbite_transactional | orders | cancelled_at | cast timestamp_ntz | stg_orders | cancelled_at | timestamp_ntz | - |
| quickbite_transactional | orders | updated_at | cast timestamp_ntz | stg_orders | updated_at | timestamp_ntz | not_null |
| quickbite_transactional | orders | _fivetran_synced | renamed | stg_orders | _loaded_at | timestamp_ntz | not_null |

### 8.3 Staging - Order Items

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_transactional | order_items | order_item_id | none | stg_order_items | order_item_id | varchar | not_null, unique |
| quickbite_transactional | order_items | order_id | none | stg_order_items | order_id | varchar | not_null, relationships→stg_orders |
| quickbite_transactional | order_items | menu_item_id | none | stg_order_items | menu_item_id | varchar | not_null |
| quickbite_transactional | order_items | restaurant_id | denormalized | stg_order_items | restaurant_id | varchar | not_null |
| quickbite_transactional | order_items | item_name | none | stg_order_items | item_name | varchar | not_null |
| quickbite_transactional | order_items | item_category | lower/trim | stg_order_items | item_category | varchar | - |
| quickbite_transactional | order_items | is_vegetarian | none | stg_order_items | is_vegetarian | boolean | - |
| quickbite_transactional | order_items | quantity | none | stg_order_items | quantity | integer | not_null, between 1-50 |
| quickbite_transactional | order_items | unit_price | none | stg_order_items | unit_price | number | not_null, not_negative |
| quickbite_transactional | order_items | customization_price_delta | none | stg_order_items | customization_price_delta | number | - |
| *(derived)* | - | quantity × unit_price + customization_price_delta | computed | stg_order_items | item_subtotal | number | not_null, not_negative |
| quickbite_transactional | order_items | _fivetran_synced | renamed | stg_order_items | _loaded_at | timestamp_ntz | - |

### 8.4 Staging - Payments

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_payments | payments | payment_id | none | stg_payments | payment_id | varchar | not_null, unique |
| quickbite_payments | payments | order_id | none | stg_payments | order_id | varchar | not_null |
| quickbite_payments | payments | payment_status | lower/trim | stg_payments | payment_status | varchar | not_null, accepted_values |
| quickbite_payments | payments | payment_method | lower/trim | stg_payments | payment_method | varchar | not_null, accepted_values |
| quickbite_payments | payments | payment_amount | none | stg_payments | payment_amount | number | not_null |
| quickbite_payments | payments | gateway_fee | none | stg_payments | gateway_fee | number | - |
| *(derived)* | - | payment_amount - gateway_fee | computed | stg_payments | net_amount | number | - |
| quickbite_payments | payments | paid_at | cast timestamp_ntz | stg_payments | paid_at | timestamp_ntz | - |
| quickbite_payments | payments | settlement_date | cast date | stg_payments | settlement_date | date | - |
| quickbite_payments | payments | _loaded_at | renamed | stg_payments | _loaded_at | timestamp_ntz | not_null |

### 8.5 Staging - Deliveries

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_delivery | deliveries | delivery_id | none | stg_deliveries | delivery_id | varchar | not_null, unique |
| quickbite_delivery | deliveries | order_id | none | stg_deliveries | order_id | varchar | not_null, unique |
| quickbite_delivery | deliveries | delivery_partner_id | none | stg_deliveries | delivery_partner_id | varchar | not_null |
| quickbite_delivery | deliveries | delivery_status | lower/trim | stg_deliveries | delivery_status | varchar | not_null, accepted_values |
| quickbite_delivery | deliveries | assigned_at | cast timestamp_ntz | stg_deliveries | assigned_at | timestamp_ntz | not_null |
| quickbite_delivery | deliveries | en_route_restaurant_at | cast timestamp_ntz | stg_deliveries | en_route_restaurant_at | timestamp_ntz | - |
| quickbite_delivery | deliveries | arrived_restaurant_at | cast timestamp_ntz | stg_deliveries | arrived_restaurant_at | timestamp_ntz | - |
| quickbite_delivery | deliveries | picked_up_at | cast timestamp_ntz | stg_deliveries | picked_up_at | timestamp_ntz | - |
| quickbite_delivery | deliveries | delivered_at | cast timestamp_ntz | stg_deliveries | delivered_at | timestamp_ntz | - |
| quickbite_delivery | deliveries | delivery_distance_km | none | stg_deliveries | delivery_distance_km | float | - |
| quickbite_delivery | deliveries | route_distance_km | none | stg_deliveries | route_distance_km | float | - |
| quickbite_delivery | deliveries | updated_at | cast timestamp_ntz | stg_deliveries | updated_at | timestamp_ntz | - |
| quickbite_delivery | deliveries | _fivetran_synced | renamed | stg_deliveries | _loaded_at | timestamp_ntz | not_null |

### 8.6 Staging - Delivery Partners

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_delivery | delivery_partners | delivery_partner_id | none | stg_delivery_partners | delivery_partner_id | varchar | not_null, unique |
| quickbite_delivery | delivery_partners | partner_name | `mask_pii()` in non-prod | stg_delivery_partners | partner_name | varchar | not_null |
| quickbite_delivery | delivery_partners | partner_phone | `mask_pii()` in non-prod | stg_delivery_partners | partner_phone | varchar | - |
| quickbite_delivery | delivery_partners | vehicle_type | lower/trim | stg_delivery_partners | vehicle_type | varchar | not_null, accepted_values |
| quickbite_delivery | delivery_partners | home_city_id | none | stg_delivery_partners | home_city_id | varchar | not_null |
| quickbite_delivery | delivery_partners | is_verified | none | stg_delivery_partners | is_verified | boolean | not_null |
| quickbite_delivery | delivery_partners | is_active | none | stg_delivery_partners | is_active | boolean | not_null |
| quickbite_delivery | delivery_partners | total_deliveries_completed | none | stg_delivery_partners | total_deliveries_completed | integer | - |
| quickbite_delivery | delivery_partners | average_rating | none | stg_delivery_partners | average_rating | float | - |
| quickbite_delivery | delivery_partners | acceptance_rate | none | stg_delivery_partners | acceptance_rate | float | - |
| quickbite_delivery | delivery_partners | onboarded_at | cast timestamp_ntz | stg_delivery_partners | onboarded_at | timestamp_ntz | not_null |
| quickbite_delivery | delivery_partners | updated_at | cast timestamp_ntz | stg_delivery_partners | updated_at | timestamp_ntz | - |
| quickbite_delivery | delivery_partners | _fivetran_synced | renamed | stg_delivery_partners | _loaded_at | timestamp_ntz | not_null |

### 8.7 Staging - Restaurants

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Type | Tests |
|---|---|---|---|---|---|---|---|
| quickbite_restaurants | restaurants | restaurant_id | none | stg_restaurants | restaurant_id | varchar | not_null, unique |
| quickbite_restaurants | restaurants | restaurant_name | none | stg_restaurants | restaurant_name | varchar | not_null |
| quickbite_restaurants | restaurants | cuisine_type | lower/trim | stg_restaurants | cuisine_type | varchar | not_null, accepted_values |
| quickbite_restaurants | restaurants | restaurant_tier | lower/trim | stg_restaurants | restaurant_tier | varchar | not_null, accepted_values |
| quickbite_restaurants | restaurants | city_id | none | stg_restaurants | city_id | varchar | not_null |
| quickbite_restaurants | restaurants | is_active | none | stg_restaurants | is_active | boolean | not_null |
| quickbite_restaurants | restaurants | is_verified | none | stg_restaurants | is_verified | boolean | - |
| quickbite_restaurants | restaurants | is_purely_vegetarian | none | stg_restaurants | is_purely_vegetarian | boolean | - |
| quickbite_restaurants | restaurants | average_prep_time_minutes | none | stg_restaurants | average_prep_time_minutes | integer | - |
| quickbite_restaurants | restaurants | minimum_order_amount | none | stg_restaurants | minimum_order_amount | number | - |
| quickbite_restaurants | restaurants | commission_rate | none | stg_restaurants | commission_rate | float | - |
| quickbite_restaurants | restaurants | overall_rating | none | stg_restaurants | overall_rating | float | - |
| quickbite_restaurants | restaurants | total_ratings_count | none | stg_restaurants | total_ratings_count | integer | - |
| quickbite_restaurants | restaurants | created_at | cast timestamp_ntz | stg_restaurants | created_at | timestamp_ntz | not_null |
| quickbite_restaurants | restaurants | updated_at | cast timestamp_ntz | stg_restaurants | updated_at | timestamp_ntz | - |
| quickbite_restaurants | restaurants | _fivetran_synced | renamed | stg_restaurants | _loaded_at | timestamp_ntz | not_null |

### 8.8 Staging - Ratings, Promotions, Cities, Support

| Source System | Source Table | Source Column | Transformation | Target Model | Target Column | Notes |
|---|---|---|---|---|---|---|
| quickbite_engagement | ratings | rating_id | none | stg_ratings | rating_id | PK |
| quickbite_engagement | ratings | order_id | none | stg_ratings | order_id | FK |
| quickbite_engagement | ratings | food_rating | none | stg_ratings | food_rating | between 1-5 |
| quickbite_engagement | ratings | delivery_rating | none | stg_ratings | delivery_rating | between 1-5 |
| quickbite_engagement | ratings | overall_rating | none | stg_ratings | overall_rating | float |
| *(derived)* | - | overall_rating >= 4.0 | computed | stg_ratings | is_positive | boolean |
| *(derived)* | - | overall_rating <= 2.0 | computed | stg_ratings | is_negative | boolean |
| quickbite_geography | cities | city_id | cast varchar | stg_cities | city_id | PK |
| quickbite_geography | cities | tier | cast varchar | stg_cities | city_tier | renamed |
| quickbite_promotions | promotions | promo_id | none | stg_promotions | promo_id | PK |
| quickbite_promotions | promotions | discount_type | lower/trim | stg_promotions | discount_type | accepted_values |
| quickbite_promotions | promotions | promo_funder | lower/trim | stg_promotions | promo_funder | accepted_values |
| quickbite_support | support_tickets | ticket_id | none | stg_support_tickets | ticket_id | PK |
| quickbite_support | support_tickets | csat_score | none | stg_support_tickets | csat_score | 1-5 |
| *(derived)* | - | csat_score >= 4 | computed | stg_support_tickets | is_positive_csat | boolean |
| *(derived)* | - | minutes between created_at/first_response_at | datediff | stg_support_tickets | minutes_to_first_response | integer |
| *(derived)* | - | minutes between created_at/resolved_at | datediff | stg_support_tickets | minutes_to_resolution | integer |

### 8.9 Intermediate → Mart Mapping (Key Derived Columns)

| Source Model(s) | Source Column(s) | Transformation | Target Model | Target Column | Business Rule |
|---|---|---|---|---|---|
| stg_orders, stg_restaurants | total_amount, commission_rate | `total_amount × commission_rate` | int_orders_enriched → fct_revenue | platform_commission | Commission earned per order |
| stg_orders | ordered_at, delivered_at | `datediff('minute', ordered_at, delivered_at)` | int_orders_enriched | total_delivery_minutes | End-to-end delivery time |
| int_orders_enriched | total_delivery_minutes | `<= 45 min AND status = 'delivered'` | int_orders_enriched, fct_deliveries | is_on_time_delivery | 45-min SLA threshold |
| int_orders_enriched | total_delivery_minutes | `> 60 min AND status = 'delivered'` | int_orders_enriched, fct_delivery_sla | is_sla_breach | Hard breach definition |
| int_orders_enriched | total_amount, promo_discount_amount | `total_amount - promo_discount_amount` | fct_revenue | net_revenue | Net of platform-funded promos |
| int_customer_order_history | last_order_date | `days since last order > 45` | dim_customers | churn_risk_tier = 'high' | Churn definition (var: 45 days) |
| int_customer_order_history | last_order_date | `days since last order 21-45` | dim_customers | churn_risk_tier = 'medium' | At-risk window |
| int_customer_order_history | total_predicted_ltv | `>= 20000` | fct_customer_lifetime_value | ltv_tier = 'platinum' | LTV segmentation |
| int_delivery_performance | delivered_at | `percentile_cont(0.50/0.75/0.95)` | fct_delivery_sla | p50/p75/p95_delivery_minutes | Latency percentiles |
| stg_payments, int_orders_enriched | payment_amount, total_amount | `abs(diff) <= 1.00` | int_payment_reconciliation | is_reconciled | ₹1 tolerance for rounding |
| fct_restaurant_revenue | avg_rating_last_30d | `>= 4.2` | dim_restaurants | is_high_rated | High-performer flag |

---



## 9. Incremental Strategy Reference

| Model | Schema | Strategy | Unique Key | Lookback Window | Cluster Keys | Reason |
|---|---|---|---|---|---|---|
| fct_revenue | MARTS_FINANCE | microbatch | order_id | 1 prior batch | ordered_at::date, city_id | Core revenue fact processed in bounded event-time batches |
| fct_customer_orders | MARTS_CUSTOMERS | merge | order_id | updated_at-based recent upsert window | ordered_at::date | Customer order fact with mutable order state |
| fct_refunds | MARTS_FINANCE | delete+insert | (refund_date, order_id) | 7 days (refund_date) | refund_date | Refund backfill window is narrow and easy to replace |
| fct_deliveries | MARTS_OPERATIONS | microbatch | delivery_id | 1 prior batch | assigned_at::date, city_id | Delivery fact processed in bounded event-time batches |
| fct_delivery_sla | MARTS_OPERATIONS | delete+insert | (delivery_date, city_id) | 3 days (delivery_date) | delivery_date | Daily aggregate recomputed from recent operational corrections |
| fct_delivery_sla_hourly | MARTS_OPERATIONS | insert_overwrite | (delivery_hour, city_id) | recent hourly buckets | delivery_hour | Hourly aggregate overwrites recent time buckets cleanly |
| fct_delivery_event_log | MARTS_OPERATIONS | append | delivery_event_key | append-only | event_at::date | Immutable event-log pattern for delivery lifecycle events |

---

## 10. Business Metrics Glossary

| Metric | Definition | Source Column | Model |
|---|---|---|---|
| **GMV** | Sum of all order gross value used for top-line revenue reporting | `gross_revenue` | fct_revenue |
| **Net Revenue** | GMV minus platform-funded promo discounts | `net_revenue = gross_revenue - promo_discount_amount` | fct_revenue |
| **Platform Commission** | `total_amount × commission_rate` per restaurant | `platform_commission` | fct_revenue |
| **Delivery Fee Revenue** | `delivery_fee` collected per order | `delivery_fee_revenue` | fct_revenue |
| **On-Time Rate** | `delivered within 45 min / total_delivered` | `on_time_delivery_rate` | fct_delivery_sla |
| **SLA Breach Rate** | `delivered after 60 min / total_delivered` | `sla_breach_rate` | fct_delivery_sla |
| **CSAT** | Customer satisfaction score 1-5 | `csat_score` | stg_support_tickets |
| **Churn Risk (High)** | No order in last 45 days | `churn_risk_tier = 'high'` | dim_customers |
| **Customer LTV** | Realized + predicted future revenue | `total_predicted_ltv` | fct_customer_lifetime_value |
| **LTV Tiers** | Platinum ≥ ₹20K · Gold ≥ ₹8K · Silver ≥ ₹2K · Bronze < ₹2K | `ltv_tier` | fct_customer_lifetime_value |
| **High-Rated Restaurant** | 30-day avg rating ≥ 4.2 | `is_high_rated` | dim_restaurants |
| **Payment Reconciled** | `abs(payment_amount - order_total_amount) ≤ ₹1` | `is_reconciled` | fct_revenue |
| **Refund Rate** | `refunded_orders / total_orders` | join fct_refunds, fct_revenue | BI layer |

---

## 11. Audit Columns Reference

Every model (staging + mart + utility) carries audit metadata from the `add_audit_columns()` macro. These columns are omitted from most ER diagrams above to keep them readable, but they are part of the physical model surface and matter for lineage, replay, and debugging.

### 11.1 dbt Runtime Columns (all models)

| Column | Type | Value | Purpose |
|---|---|---|---|
| `_dbt_loaded_at` | timestamp_ntz | `current_timestamp()` | When dbt wrote this row |
| `_dbt_invocation_id` | varchar | dbt run UUID | Searchable run identifier |
| `_dbt_run_started_at` | timestamp_ntz | run start time | Wall-clock start of the dbt job |
| `_dbt_model_id` | varchar | fully-qualified node ID | Identifies which model wrote the row |

### 11.2 Source Lineage Columns

| Column | Type | Staging value | Mart value | Purpose |
|---|---|---|---|---|
| `src_load_dts` | timestamp_ntz | `_loaded_at` or landed sync time | `current_timestamp()` or propagated source load time | When the record entered the pipeline |
| `src_filename` | varchar | `RAW.SCHEMA.TABLE` | dbt model unique_id or propagated source relation | Source table or transform that produced the row |
| `src_record_source` | varchar | source-system label such as `FIVETRAN_POSTGRESQL`, `FIVETRAN_CDC`, `AIRBYTE` | `dbt_transformation` | System-of-record lineage label |
| `src_batch_id` | varchar | dbt invocation_id | dbt invocation_id | Batch/run reference for replay and debugging |
| `src_hash` | varchar | hash of key business columns | hash of primary/business key columns | Change detection and deduplication |

### 11.3 Source System Identifiers per Staging Model

| Staging Model | `src_record_source` | `src_filename` | `src_hash` columns |
|---|---|---|---|
| stg_customers | `FIVETRAN_POSTGRESQL` | `RAW.QUICKBITE_CUSTOMERS.CUSTOMERS` | customer_id, customer_segment, is_active, is_pro_subscriber, updated_at |
| stg_orders | `FIVETRAN_CDC` | `RAW.QUICKBITE_TRANSACTIONAL.ORDERS` | order_id, order_status, total_amount, updated_at |
| stg_order_items | `FIVETRAN_CDC` | `RAW.QUICKBITE_TRANSACTIONAL.ORDER_ITEMS` | order_item_id, quantity, unit_price, item_subtotal |
| stg_payments | `FIVETRAN` | `RAW.QUICKBITE_PAYMENTS.PAYMENTS` | payment_id, payment_status, payment_amount |
| stg_deliveries | `FIVETRAN_MONGODB` | `RAW.QUICKBITE_DELIVERY.DELIVERIES` | delivery_id, delivery_status, delivered_at, updated_at |
| stg_delivery_partners | `FIVETRAN_MONGODB` | `RAW.QUICKBITE_DELIVERY.DELIVERY_PARTNERS` | delivery_partner_id, vehicle_type, is_active, average_rating, updated_at |
| stg_ratings | `AIRBYTE` | `RAW.QUICKBITE_ENGAGEMENT.RATINGS` | rating_id, food_rating, delivery_rating, overall_rating |
| stg_cities | `FIVETRAN` | `RAW.QUICKBITE_GEOGRAPHY.CITIES` | city_id, city_tier, is_metro |
| stg_restaurants | `FIVETRAN` | `RAW.QUICKBITE_RESTAURANTS.RESTAURANTS` | restaurant_id, restaurant_tier, commission_rate, is_active, updated_at |
| stg_promotions | `FIVETRAN` | `RAW.QUICKBITE_PROMOTIONS.PROMOTIONS` | promo_id, is_active, discount_value, updated_at |
| stg_promo_redemptions | `FIVETRAN` | `RAW.QUICKBITE_PROMOTIONS.PROMO_REDEMPTIONS` | redemption_id, redemption_status, redeemed_at |
| stg_support_tickets | `AIRBYTE` | `RAW.QUICKBITE_SUPPORT.SUPPORT_TICKETS` | ticket_id, ticket_status, csat_score, resolved_at, updated_at |

### 11.4 Macro Signature

```sql
-- macros/03_audit_columns/add_audit_columns.sql
{{ add_audit_columns(
    record_source = 'dbt_transformation',
    src_filename  = none,
    src_load_dts  = none,
    hash_columns  = []
) }}
```

Usage in staging:

```sql
select
    *,
    {{ add_audit_columns(
        record_source = 'FIVETRAN_POSTGRESQL',
        src_filename  = 'RAW.QUICKBITE_CUSTOMERS.CUSTOMERS',
        src_load_dts  = '_loaded_at',
        hash_columns  = ['customer_id', 'customer_segment', 'updated_at']
    ) }}
from renamed
```

Usage in marts:

```sql
{{ add_audit_columns(hash_columns=['o.order_id']) }}
```

---

*Last updated: keep aligned with current dbt project structure and model behavior.*

