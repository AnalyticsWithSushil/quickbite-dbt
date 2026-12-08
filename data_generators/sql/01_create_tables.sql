-- ============================================================
-- Step 1: Create all raw tables in their respective schemas
-- Mirrors the column structure expected by dbt staging models
-- ============================================================

USE DATABASE RAW;

-- -------------------------------------------------------
-- GEOGRAPHY
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_GEOGRAPHY.CITIES (
    city_id             VARCHAR(10)     NOT NULL,
    city_name           VARCHAR(100)    NOT NULL,
    state               VARCHAR(100)    NOT NULL,
    tier                VARCHAR(5)      NOT NULL,
    is_metro            BOOLEAN         NOT NULL,
    is_active           BOOLEAN         NOT NULL,
    launch_date         DATE,
    _fivetran_synced    TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_GEOGRAPHY.AREAS (
    area_id             VARCHAR(20)     NOT NULL,
    city_id             VARCHAR(10)     NOT NULL,
    area_name           VARCHAR(200)    NOT NULL,
    pin_code            VARCHAR(10)     NOT NULL,
    _fivetran_synced    TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- RESTAURANTS
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_RESTAURANTS.RESTAURANTS (
    restaurant_id               VARCHAR(20)     NOT NULL,
    restaurant_name             VARCHAR(300)    NOT NULL,
    city_id                     VARCHAR(10)     NOT NULL,
    area_id                     VARCHAR(20),
    cuisine_type                VARCHAR(50)     NOT NULL,
    restaurant_tier             VARCHAR(20)     NOT NULL,
    is_active                   BOOLEAN         NOT NULL,
    is_verified                 BOOLEAN         NOT NULL,
    is_purely_vegetarian        BOOLEAN         NOT NULL,
    average_prep_time_minutes   INTEGER,
    minimum_order_amount        NUMBER(10,2),
    average_cost_for_two        NUMBER(10,2),
    commission_rate             FLOAT           NOT NULL,
    overall_rating              FLOAT,
    total_ratings_count         INTEGER,
    created_at                  TIMESTAMP_NTZ   NOT NULL,
    updated_at                  TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced            TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_RESTAURANTS.MENU_ITEMS (
    menu_item_id        VARCHAR(20)     NOT NULL,
    restaurant_id       VARCHAR(20)     NOT NULL,
    item_name           VARCHAR(300)    NOT NULL,
    item_category       VARCHAR(100)    NOT NULL,
    base_price          NUMBER(10,2)    NOT NULL,
    is_vegetarian       BOOLEAN         NOT NULL,
    is_available        BOOLEAN         NOT NULL,
    _fivetran_synced    TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- CUSTOMERS
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_CUSTOMERS.CUSTOMERS (
    customer_id         VARCHAR(20)     NOT NULL,
    customer_name       VARCHAR(200)    NOT NULL,
    customer_email      VARCHAR(300)    NOT NULL,
    customer_phone      VARCHAR(15)     NOT NULL,
    city_id             VARCHAR(10)     NOT NULL,
    acquisition_channel VARCHAR(50)     NOT NULL,
    customer_segment    VARCHAR(20)     NOT NULL,
    is_active           BOOLEAN         NOT NULL,
    is_pro_subscriber   BOOLEAN         NOT NULL,
    created_at          TIMESTAMP_NTZ   NOT NULL,
    last_login_at       TIMESTAMP_NTZ,
    updated_at          TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced    TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_CUSTOMERS.CUSTOMER_ADDRESSES (
    address_id          VARCHAR(20)     NOT NULL,
    customer_id         VARCHAR(20)     NOT NULL,
    address_text        VARCHAR(500)    NOT NULL,
    area_id             VARCHAR(20),
    is_default          BOOLEAN         NOT NULL,
    _fivetran_synced    TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- DELIVERY
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_DELIVERY.DELIVERY_PARTNERS (
    delivery_partner_id             VARCHAR(20)     NOT NULL,
    partner_name                    VARCHAR(200)    NOT NULL,
    partner_phone                   VARCHAR(15)     NOT NULL,
    vehicle_type                    VARCHAR(20)     NOT NULL,
    home_city_id                    VARCHAR(10)     NOT NULL,
    is_verified                     BOOLEAN         NOT NULL,
    is_active                       BOOLEAN         NOT NULL,
    total_deliveries_completed      INTEGER         NOT NULL,
    average_rating                  FLOAT,
    acceptance_rate                 FLOAT,
    onboarded_at                    TIMESTAMP_NTZ   NOT NULL,
    updated_at                      TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced                TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_DELIVERY.DELIVERIES (
    delivery_id                 VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20)     NOT NULL,
    delivery_partner_id         VARCHAR(20)     NOT NULL,
    delivery_status             VARCHAR(30)     NOT NULL,
    failure_reason              VARCHAR(100),
    assigned_at                 TIMESTAMP_NTZ   NOT NULL,
    en_route_restaurant_at      TIMESTAMP_NTZ,
    arrived_restaurant_at       TIMESTAMP_NTZ,
    picked_up_at                TIMESTAMP_NTZ,
    delivered_at                TIMESTAMP_NTZ,
    delivery_distance_km        FLOAT,
    route_distance_km           FLOAT,
    updated_at                  TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced            TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- TRANSACTIONAL (ORDERS)
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_TRANSACTIONAL.ORDERS (
    order_id                    VARCHAR(20)     NOT NULL,
    customer_id                 VARCHAR(20)     NOT NULL,
    restaurant_id               VARCHAR(20)     NOT NULL,
    delivery_partner_id         VARCHAR(20),
    city_id                     VARCHAR(10)     NOT NULL,
    promo_id                    VARCHAR(20),
    subtotal_amount             NUMBER(12,2)    NOT NULL,
    delivery_fee                NUMBER(8,2)     NOT NULL,
    platform_fee                NUMBER(8,2)     NOT NULL,
    promo_discount_amount       NUMBER(10,2)    NOT NULL,
    tax_amount                  NUMBER(10,2)    NOT NULL,
    total_amount                NUMBER(12,2)    NOT NULL,
    order_status                VARCHAR(20)     NOT NULL,
    cancellation_reason         VARCHAR(100),
    is_contactless_delivery     BOOLEAN         NOT NULL,
    ordered_at                  TIMESTAMP_NTZ   NOT NULL,
    accepted_at                 TIMESTAMP_NTZ,
    prepared_at                 TIMESTAMP_NTZ,
    picked_up_at                TIMESTAMP_NTZ,
    delivered_at                TIMESTAMP_NTZ,
    cancelled_at                TIMESTAMP_NTZ,
    updated_at                  TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced            TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_TRANSACTIONAL.ORDER_ITEMS (
    order_item_id               VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20)     NOT NULL,
    menu_item_id                VARCHAR(20)     NOT NULL,
    restaurant_id               VARCHAR(20)     NOT NULL,
    item_name                   VARCHAR(300)    NOT NULL,
    item_category               VARCHAR(100)    NOT NULL,
    is_vegetarian               BOOLEAN         NOT NULL,
    quantity                    INTEGER         NOT NULL,
    unit_price                  NUMBER(10,2)    NOT NULL,
    customization_price_delta   NUMBER(8,2)     NOT NULL,
    created_at                  TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced            TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- PAYMENTS
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_PAYMENTS.PAYMENT_METHODS (
    payment_method_id           VARCHAR(20)     NOT NULL,
    payment_method_name         VARCHAR(50)     NOT NULL,
    payment_method_group        VARCHAR(20)     NOT NULL,
    gateway_fee_rate            FLOAT           NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_PAYMENTS.PAYMENTS (
    payment_id                  VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20)     NOT NULL,
    payment_status              VARCHAR(20)     NOT NULL,
    payment_method              VARCHAR(50)     NOT NULL,
    payment_amount              NUMBER(12,2)    NOT NULL,
    gateway_fee                 NUMBER(8,2)     NOT NULL,
    paid_at                     TIMESTAMP_NTZ,
    settlement_date             DATE,
    _loaded_at                  TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- ENGAGEMENT (RATINGS & REVIEWS)
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_ENGAGEMENT.RATINGS (
    rating_id                   VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20)     NOT NULL,
    customer_id                 VARCHAR(20)     NOT NULL,
    restaurant_id               VARCHAR(20)     NOT NULL,
    delivery_partner_id         VARCHAR(20),
    food_rating                 INTEGER         NOT NULL,
    delivery_rating             INTEGER         NOT NULL,
    overall_rating              FLOAT           NOT NULL,
    rated_at                    TIMESTAMP_NTZ   NOT NULL,
    _airbyte_extracted_at       TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_ENGAGEMENT.REVIEWS (
    review_id                   VARCHAR(20)     NOT NULL,
    rating_id                   VARCHAR(20)     NOT NULL,
    review_text                 VARCHAR(2000),
    sentiment_label             VARCHAR(10),
    submitted_at                TIMESTAMP_NTZ   NOT NULL,
    _airbyte_extracted_at       TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- PROMOTIONS
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_PROMOTIONS.PROMOTIONS (
    promo_id                        VARCHAR(20)     NOT NULL,
    promo_code                      VARCHAR(50)     NOT NULL,
    promo_name                      VARCHAR(200)    NOT NULL,
    promo_description               VARCHAR(500),
    discount_type                   VARCHAR(20)     NOT NULL,
    discount_value                  NUMBER(10,2)    NOT NULL,
    promo_funder                    VARCHAR(20)     NOT NULL,
    min_order_value                 NUMBER(10,2),
    max_redemptions                 INTEGER,
    max_redemptions_per_customer    INTEGER,
    is_new_customer_only            BOOLEAN         NOT NULL,
    eligible_cuisine_types          VARIANT,
    valid_from                      DATE            NOT NULL,
    valid_to                        DATE            NOT NULL,
    is_active                       BOOLEAN         NOT NULL,
    updated_at                      TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced                TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_PROMOTIONS.PROMO_REDEMPTIONS (
    redemption_id               VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20)     NOT NULL,
    promo_id                    VARCHAR(20)     NOT NULL,
    customer_id                 VARCHAR(20)     NOT NULL,
    discount_amount_applied     NUMBER(10,2)    NOT NULL,
    redemption_status           VARCHAR(20)     NOT NULL,
    failure_reason              VARCHAR(200),
    redeemed_at                 TIMESTAMP_NTZ   NOT NULL,
    _fivetran_synced            TIMESTAMP_NTZ   NOT NULL
);

-- -------------------------------------------------------
-- SUPPORT
-- -------------------------------------------------------
CREATE OR REPLACE TABLE RAW.QUICKBITE_SUPPORT.SUPPORT_TICKETS (
    ticket_id                   VARCHAR(20)     NOT NULL,
    customer_id                 VARCHAR(20)     NOT NULL,
    order_id                    VARCHAR(20),
    assigned_agent_id           VARCHAR(20),
    ticket_category             VARCHAR(50)     NOT NULL,
    ticket_status               VARCHAR(20)     NOT NULL,
    priority                    VARCHAR(10)     NOT NULL,
    resolution_code             VARCHAR(50),
    csat_score                  INTEGER,
    created_at                  TIMESTAMP_NTZ   NOT NULL,
    first_response_at           TIMESTAMP_NTZ,
    resolved_at                 TIMESTAMP_NTZ,
    updated_at                  TIMESTAMP_NTZ   NOT NULL,
    _airbyte_extracted_at       TIMESTAMP_NTZ   NOT NULL
);

CREATE OR REPLACE TABLE RAW.QUICKBITE_SUPPORT.TICKET_COMMENTS (
    comment_id                  VARCHAR(20)     NOT NULL,
    ticket_id                   VARCHAR(20)     NOT NULL,
    commenter_type              VARCHAR(10)     NOT NULL,
    comment_text                VARCHAR(2000),
    commented_at                TIMESTAMP_NTZ   NOT NULL,
    _airbyte_extracted_at       TIMESTAMP_NTZ   NOT NULL
);
