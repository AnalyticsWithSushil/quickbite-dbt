-- ============================================================
-- Step 7: Deliveries (4B), Payments (5B), Ratings (3B)
-- All derived from the ORDERS table for FK consistency
-- ============================================================

USE DATABASE RAW;
ALTER SESSION SET STATEMENT_TIMEOUT_IN_SECONDS = 86400;

-- -------------------------------------------------------
-- DELIVERIES - 4,000,000,000 rows
-- Only delivered, out_for_delivery, refunded orders get deliveries (~80%)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 500000000;
    total_batches INTEGER DEFAULT 8;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_DELIVERY.DELIVERIES
        WITH src AS (
            SELECT
                order_id,
                delivery_partner_id,
                ordered_at,
                accepted_at,
                prepared_at,
                picked_up_at,
                delivered_at,
                order_status
            FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
            WHERE order_status IN ('delivered','out_for_delivery','refunded')
            TABLESAMPLE SYSTEM (0.16)   -- 16% of 5B delivered/refunded = ~500M per batch
            LIMIT 500000000
        )
        SELECT
            'DLV' || LPAD((SEQ4() + 1 + i * 500000000)::VARCHAR, 13, '0')   AS delivery_id,
            order_id,
            COALESCE(delivery_partner_id, 'DP' || LPAD((UNIFORM(1,5000000,RANDOM()))::VARCHAR,9,'0')),
            CASE WHEN order_status = 'delivered' THEN 'delivered'
                 WHEN order_status = 'out_for_delivery' THEN 'out_for_delivery'
                 ELSE 'delivered'
            END                                                              AS delivery_status,
            CASE WHEN RANDOM() < 0.03
                 THEN CASE UNIFORM(1,3,RANDOM())
                          WHEN 1 THEN 'partner_unavailable'
                          WHEN 2 THEN 'address_not_found'
                          ELSE 'customer_unavailable'
                      END
                 ELSE NULL END                                               AS failure_reason,
            DATEADD(SECOND, UNIFORM(30,180,RANDOM()), ordered_at)           AS assigned_at,
            DATEADD(SECOND, UNIFORM(180,480,RANDOM()), ordered_at)          AS en_route_restaurant_at,
            DATEADD(SECOND, UNIFORM(600,1800,RANDOM()), ordered_at)         AS arrived_restaurant_at,
            COALESCE(picked_up_at,
                DATEADD(SECOND, UNIFORM(1200,2400,RANDOM()), ordered_at))   AS picked_up_at,
            COALESCE(delivered_at,
                DATEADD(SECOND, UNIFORM(2400,4800,RANDOM()), ordered_at))   AS delivered_at,
            ROUND(UNIFORM(1.0, 25.0, RANDOM()), 2)                         AS delivery_distance_km,
            ROUND(UNIFORM(1.5, 35.0, RANDOM()), 2)                         AS route_distance_km,
            DATEADD(SECOND, UNIFORM(3000,90000,RANDOM()), ordered_at)      AS updated_at,
            CURRENT_TIMESTAMP()                                              AS _fivetran_synced
        FROM src;
    END FOR;
END;
$$;

-- -------------------------------------------------------
-- PAYMENTS - 5,000,000,000 rows (all orders get a payment attempt)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 500000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_PAYMENTS.PAYMENTS
        WITH src AS (
            SELECT
                order_id,
                total_amount,
                ordered_at,
                order_status
            FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
            TABLESAMPLE SYSTEM (0.1)
            LIMIT 500000000
        )
        SELECT
            'PAY' || LPAD((SEQ4() + 1 + i * 500000000)::VARCHAR, 13, '0') AS payment_id,
            order_id,
            CASE WHEN order_status = 'cancelled' AND RANDOM() < 0.30 THEN 'failed'
                 WHEN order_status IN ('delivered','refunded') AND RANDOM() < 0.02 THEN 'refunded'
                 ELSE 'success'
            END                                                             AS payment_status,
            CASE UNIFORM(1, 10, RANDOM())
                WHEN 1 THEN 'upi'            WHEN 2 THEN 'upi'
                WHEN 3 THEN 'credit_card'    WHEN 4 THEN 'debit_card'
                WHEN 5 THEN 'net_banking'    WHEN 6 THEN 'wallet'
                WHEN 7 THEN 'cash_on_delivery' WHEN 8 THEN 'phonepe'
                WHEN 9 THEN 'amazon_pay'     ELSE 'pay_later'
            END                                                             AS payment_method,
            total_amount                                                    AS payment_amount,
            ROUND(total_amount * UNIFORM(0.005, 0.025, RANDOM()), 2)       AS gateway_fee,
            DATEADD(SECOND, UNIFORM(0, 300, RANDOM()), ordered_at)         AS paid_at,
            DATEADD(DAY,    UNIFORM(1, 3, RANDOM()), ordered_at::DATE)     AS settlement_date,
            CURRENT_TIMESTAMP()                                             AS _loaded_at
        FROM src;
    END FOR;
END;
$$;

-- -------------------------------------------------------
-- RATINGS - 3,000,000,000 rows (60% of delivered orders)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 300000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_ENGAGEMENT.RATINGS
        WITH src AS (
            SELECT
                order_id,
                customer_id,
                restaurant_id,
                delivery_partner_id,
                delivered_at
            FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
            WHERE order_status = 'delivered'
            TABLESAMPLE SYSTEM (0.06)  -- 6% of 5B = ~300M per batch
            LIMIT 300000000
        )
        SELECT
            'RTG' || LPAD((SEQ4() + 1 + i * 300000000)::VARCHAR, 13, '0') AS rating_id,
            order_id,
            customer_id,
            restaurant_id,
            delivery_partner_id,
            UNIFORM(1, 5, RANDOM())                                         AS food_rating,
            UNIFORM(1, 5, RANDOM())                                         AS delivery_rating,
            ROUND((UNIFORM(1, 5, RANDOM()) + UNIFORM(1, 5, RANDOM())) / 2.0, 1) AS overall_rating,
            DATEADD(SECOND, UNIFORM(1800, 172800, RANDOM()), delivered_at)  AS rated_at,
            CURRENT_TIMESTAMP()                                              AS _airbyte_extracted_at
        FROM src;
    END FOR;
END;
$$;
