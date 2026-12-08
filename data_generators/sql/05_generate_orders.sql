-- ============================================================
-- Step 5: Orders - 5,000,000,000 rows
-- 10 batches of 500M rows each.
-- REQUIRES: X-LARGE or 2X-LARGE warehouse + long timeout
-- Expected runtime: 8-12 hours on X-LARGE warehouse
-- ============================================================

USE DATABASE RAW;
ALTER SESSION SET STATEMENT_TIMEOUT_IN_SECONDS = 86400;  -- 24 hours

-- -------------------------------------------------------
-- ORDER STATUS DISTRIBUTION:
--   delivered        72%
--   cancelled        10%
--   refunded          5%
--   out_for_delivery  8%
--   preparing         3%
--   accepted          2%
-- -------------------------------------------------------

-- BATCH TEMPLATE (orchestrate.py substitutes :batch_num, offsets derived from it)
/*
INSERT INTO RAW.QUICKBITE_TRANSACTIONAL.ORDERS
WITH base AS (
    SELECT
        SEQ4() + :batch_offset                                          AS row_num,
        RANDOM()                                                        AS r1,
        RANDOM()                                                        AS r2,
        RANDOM()                                                        AS r3,
        RANDOM()                                                        AS r4,
        UNIFORM(1, 100000000, RANDOM())                                 AS cust_num,
        UNIFORM(1, 500000, RANDOM())                                    AS rest_num,
        UNIFORM(1, 5000000, RANDOM())                                   AS dp_num,
        UNIFORM(1, 20, RANDOM())                                        AS city_num,
        UNIFORM(0, 126144000, RANDOM())                                 AS sec_offset,
        UNIFORM(50, 2000, RANDOM())                                     AS subtotal_raw,
        UNIFORM(0, 100, RANDOM())                                       AS promo_roll
    FROM TABLE(GENERATOR(ROWCOUNT => 500000000))
),
enriched AS (
    SELECT
        'ORD' || LPAD(row_num::VARCHAR, 13, '0')                       AS order_id,
        'C'   || LPAD(cust_num::VARCHAR, 10, '0')                      AS customer_id,
        'RST' || LPAD(rest_num::VARCHAR, 8, '0')                       AS restaurant_id,
        'DP'  || LPAD(dp_num::VARCHAR, 9, '0')                         AS delivery_partner_id,
        LPAD(city_num::VARCHAR, 2, '0')                                AS city_id,
        CASE WHEN promo_roll < 20
             THEN 'PRO' || LPAD((UNIFORM(1,10000,RANDOM()))::VARCHAR,8,'0')
             ELSE NULL
        END                                                             AS promo_id,
        subtotal_raw::NUMBER(12,2)                                      AS subtotal_amount,
        CASE WHEN subtotal_raw < 150 THEN 40
             WHEN subtotal_raw < 500 THEN 30
             ELSE 0
        END::NUMBER(8,2)                                                AS delivery_fee,
        5::NUMBER(8,2)                                                  AS platform_fee,
        CASE WHEN promo_roll < 20
             THEN ROUND(subtotal_raw * UNIFORM(0.05, 0.30, RANDOM()), 2)
             ELSE 0
        END::NUMBER(10,2)                                               AS promo_discount_amount,
        ROUND(subtotal_raw * 0.05, 2)::NUMBER(10,2)                   AS tax_amount,
        CASE
            WHEN r1 < 0.72 THEN 'delivered'
            WHEN r1 < 0.82 THEN 'cancelled'
            WHEN r1 < 0.87 THEN 'refunded'
            WHEN r1 < 0.95 THEN 'out_for_delivery'
            WHEN r1 < 0.98 THEN 'preparing'
            ELSE 'accepted'
        END                                                             AS order_status,
        DATEADD(SECOND, sec_offset, '2020-01-01'::TIMESTAMP_NTZ)      AS ordered_at,
        r2, r3, r4, promo_roll, subtotal_raw
    FROM base
)
SELECT
    order_id,
    customer_id,
    restaurant_id,
    CASE WHEN order_status IN ('cancelled') THEN NULL ELSE delivery_partner_id END,
    city_id,
    promo_id,
    subtotal_amount,
    delivery_fee,
    platform_fee,
    promo_discount_amount,
    tax_amount,
    (subtotal_amount + delivery_fee + platform_fee - promo_discount_amount + tax_amount)::NUMBER(12,2),
    order_status,
    CASE WHEN order_status = 'cancelled'
         THEN CASE UNIFORM(1,5,RANDOM())
                  WHEN 1 THEN 'customer_cancelled'
                  WHEN 2 THEN 'restaurant_rejected'
                  WHEN 3 THEN 'no_delivery_partner'
                  WHEN 4 THEN 'payment_failed'
                  ELSE 'other'
              END
         ELSE NULL
    END,
    (RANDOM() < 0.30)::BOOLEAN,
    ordered_at,
    CASE WHEN order_status NOT IN ('cancelled') THEN
             DATEADD(SECOND, UNIFORM(60,300,RANDOM()), ordered_at) END,
    CASE WHEN order_status IN ('delivered','refunded','out_for_delivery','preparing') THEN
             DATEADD(SECOND, UNIFORM(600,3600,RANDOM()), ordered_at) END,
    CASE WHEN order_status IN ('delivered','refunded') THEN
             DATEADD(SECOND, UNIFORM(2400,4200,RANDOM()), ordered_at) END,
    CASE WHEN order_status IN ('delivered','refunded') THEN
             DATEADD(SECOND, UNIFORM(2700,5400,RANDOM()), ordered_at) END,
    CASE WHEN order_status = 'cancelled' THEN
             DATEADD(SECOND, UNIFORM(60,1800,RANDOM()), ordered_at) END,
    DATEADD(SECOND, UNIFORM(2700,86400,RANDOM()), ordered_at),
    CURRENT_TIMESTAMP()
FROM enriched;
*/

-- Sequential execution script (for manual/direct Snowflake run):
-- Run from orchestrate.py for parallel execution.

EXECUTE IMMEDIATE $$
DECLARE
    batch_size  INTEGER DEFAULT 500000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
    offset_val BIGINT;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        offset_val := i * batch_size + 1;

        INSERT INTO RAW.QUICKBITE_TRANSACTIONAL.ORDERS
        WITH base AS (
            SELECT
                SEQ4() + :offset_val                                     AS row_num,
                RANDOM()                                                 AS r1,
                UNIFORM(1, 100000000, RANDOM())                         AS cust_num,
                UNIFORM(1, 500000, RANDOM())                            AS rest_num,
                UNIFORM(1, 5000000, RANDOM())                           AS dp_num,
                UNIFORM(1, 20, RANDOM())                                AS city_num,
                UNIFORM(0, 126144000, RANDOM())                         AS sec_offset,
                UNIFORM(50, 2000, RANDOM())                             AS subtotal_raw,
                UNIFORM(0, 100, RANDOM())                               AS promo_roll
            FROM TABLE(GENERATOR(ROWCOUNT => :batch_size))
        )
        SELECT
            'ORD' || LPAD(row_num::VARCHAR, 13, '0'),
            'C'   || LPAD(cust_num::VARCHAR, 10, '0'),
            'RST' || LPAD(rest_num::VARCHAR, 8, '0'),
            CASE WHEN r1 < 0.82 THEN NULL
                 ELSE 'DP' || LPAD(dp_num::VARCHAR, 9, '0') END,
            LPAD(city_num::VARCHAR, 2, '0'),
            CASE WHEN promo_roll < 20
                 THEN 'PRO' || LPAD((UNIFORM(1,10000,RANDOM()))::VARCHAR,8,'0')
                 ELSE NULL END,
            subtotal_raw::NUMBER(12,2),
            CASE WHEN subtotal_raw < 150 THEN 40 WHEN subtotal_raw < 500 THEN 30 ELSE 0 END::NUMBER(8,2),
            5::NUMBER(8,2),
            CASE WHEN promo_roll < 20
                 THEN ROUND(subtotal_raw * UNIFORM(0.05,0.30,RANDOM()),2) ELSE 0 END::NUMBER(10,2),
            ROUND(subtotal_raw * 0.05, 2)::NUMBER(10,2),
            (subtotal_raw +
             CASE WHEN subtotal_raw<150 THEN 40 WHEN subtotal_raw<500 THEN 30 ELSE 0 END +
             5 -
             CASE WHEN promo_roll<20 THEN ROUND(subtotal_raw*UNIFORM(0.05,0.30,RANDOM()),2) ELSE 0 END +
             ROUND(subtotal_raw*0.05,2))::NUMBER(12,2),
            CASE WHEN r1<0.72 THEN 'delivered' WHEN r1<0.82 THEN 'cancelled'
                 WHEN r1<0.87 THEN 'refunded' WHEN r1<0.95 THEN 'out_for_delivery'
                 WHEN r1<0.98 THEN 'preparing' ELSE 'accepted' END,
            CASE WHEN r1 BETWEEN 0.72 AND 0.82
                 THEN CASE UNIFORM(1,5,RANDOM()) WHEN 1 THEN 'customer_cancelled'
                          WHEN 2 THEN 'restaurant_rejected' WHEN 3 THEN 'no_delivery_partner'
                          WHEN 4 THEN 'payment_failed' ELSE 'other' END
                 ELSE NULL END,
            (RANDOM()<0.30)::BOOLEAN,
            DATEADD(SECOND, sec_offset, '2020-01-01'::TIMESTAMP_NTZ),
            CASE WHEN r1 < 0.82 THEN NULL
                 ELSE DATEADD(SECOND,UNIFORM(60,300,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)) END,
            CASE WHEN r1 < 0.82 THEN NULL
                 ELSE DATEADD(SECOND,UNIFORM(900,2700,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)) END,
            CASE WHEN r1 < 0.72 OR r1 BETWEEN 0.82 AND 0.87
                 THEN DATEADD(SECOND,UNIFORM(2100,3600,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
                 ELSE NULL END,
            CASE WHEN r1 < 0.72 OR r1 BETWEEN 0.82 AND 0.87
                 THEN DATEADD(SECOND,UNIFORM(2700,5400,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
                 ELSE NULL END,
            CASE WHEN r1 BETWEEN 0.72 AND 0.82
                 THEN DATEADD(SECOND,UNIFORM(60,1800,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
                 ELSE NULL END,
            DATEADD(SECOND,UNIFORM(2700,86400,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)),
            CURRENT_TIMESTAMP()
        FROM base;
    END FOR;
END;
$$;
