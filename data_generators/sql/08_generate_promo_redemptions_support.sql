-- ============================================================
-- Step 8: Promo Redemptions (1B) and Support Tickets (100M)
-- ============================================================

USE DATABASE RAW;
ALTER SESSION SET STATEMENT_TIMEOUT_IN_SECONDS = 86400;

-- -------------------------------------------------------
-- PROMO REDEMPTIONS - 1,000,000,000 rows (20% of orders used a promo)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 100000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_PROMOTIONS.PROMO_REDEMPTIONS
        WITH src AS (
            SELECT
                order_id,
                customer_id,
                promo_id,
                promo_discount_amount,
                ordered_at,
                order_status
            FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
            WHERE promo_id IS NOT NULL
            TABLESAMPLE SYSTEM (0.02)
            LIMIT 100000000
        )
        SELECT
            'RDM' || LPAD((SEQ4() + 1 + i * 100000000)::VARCHAR, 13, '0') AS redemption_id,
            order_id,
            promo_id,
            customer_id,
            promo_discount_amount                                            AS discount_amount_applied,
            CASE WHEN order_status = 'cancelled' AND RANDOM() < 0.15
                 THEN 'failed'
                 ELSE 'success'
            END                                                              AS redemption_status,
            CASE WHEN order_status = 'cancelled' AND RANDOM() < 0.15
                 THEN 'promo_expired'
                 ELSE NULL
            END                                                              AS failure_reason,
            ordered_at                                                       AS redeemed_at,
            CURRENT_TIMESTAMP()                                              AS _fivetran_synced
        FROM src;
    END FOR;
END;
$$;

-- -------------------------------------------------------
-- SUPPORT TICKETS - 100,000,000 rows (~2% of orders generate a ticket)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 10000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_SUPPORT.SUPPORT_TICKETS
        WITH src AS (
            SELECT
                order_id,
                customer_id,
                ordered_at,
                order_status
            FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
            TABLESAMPLE SYSTEM (0.002)
            LIMIT 10000000
        )
        SELECT
            'TKT' || LPAD((SEQ4() + 1 + i * 10000000)::VARCHAR, 12, '0')  AS ticket_id,
            customer_id,
            order_id,
            'AGT' || LPAD((UNIFORM(1, 5000, RANDOM()))::VARCHAR, 6, '0')   AS assigned_agent_id,
            CASE UNIFORM(1, 9, RANDOM())
                WHEN 1 THEN 'missing_item'
                WHEN 2 THEN 'wrong_item'
                WHEN 3 THEN 'late_delivery'
                WHEN 4 THEN 'damaged_food'
                WHEN 5 THEN 'payment_issue'
                WHEN 6 THEN 'refund_request'
                WHEN 7 THEN 'account_issue'
                WHEN 8 THEN 'restaurant_complaint'
                ELSE 'other'
            END                                                              AS ticket_category,
            CASE UNIFORM(1, 4, RANDOM())
                WHEN 1 THEN 'open'
                WHEN 2 THEN 'in_progress'
                WHEN 3 THEN 'resolved'
                ELSE 'closed'
            END                                                              AS ticket_status,
            CASE UNIFORM(1, 3, RANDOM())
                WHEN 1 THEN 'high'
                WHEN 2 THEN 'medium'
                ELSE 'low'
            END                                                              AS priority,
            CASE WHEN RANDOM() < 0.80 THEN
                CASE UNIFORM(1, 4, RANDOM())
                    WHEN 1 THEN 'full_refund'
                    WHEN 2 THEN 'partial_refund'
                    WHEN 3 THEN 'replacement_sent'
                    ELSE 'no_action'
                END
            ELSE NULL END                                                    AS resolution_code,
            CASE WHEN RANDOM() < 0.75 THEN UNIFORM(1, 5, RANDOM()) ELSE NULL END AS csat_score,
            ordered_at                                                       AS created_at,
            DATEADD(SECOND, UNIFORM(300, 7200, RANDOM()), ordered_at)       AS first_response_at,
            CASE WHEN RANDOM() < 0.80
                 THEN DATEADD(SECOND, UNIFORM(3600, 172800, RANDOM()), ordered_at)
                 ELSE NULL END                                               AS resolved_at,
            DATEADD(SECOND, UNIFORM(3600, 259200, RANDOM()), ordered_at)    AS updated_at,
            CURRENT_TIMESTAMP()                                              AS _airbyte_extracted_at
        FROM src;
    END FOR;
END;
$$;

-- -------------------------------------------------------
-- CUSTOMER ADDRESSES (supplementary - 200M rows: 2 addresses per customer avg)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size    BIGINT DEFAULT 20000000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        INSERT INTO RAW.QUICKBITE_CUSTOMERS.CUSTOMER_ADDRESSES
        WITH src AS (
            SELECT customer_id
            FROM RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
            TABLESAMPLE SYSTEM (0.2)
            LIMIT 10000000
        )
        SELECT
            'ADDR' || LPAD((SEQ4() + 1 + i * 20000000)::VARCHAR, 12, '0') AS address_id,
            customer_id,
            'House ' || UNIFORM(1,999,RANDOM()) || ', Block ' ||
            CHR(UNIFORM(65,90,RANDOM())) || ', Locality ' ||
            LPAD((UNIFORM(1,1000,RANDOM()))::VARCHAR,4,'0')                 AS address_text,
            'AREA' || LPAD((UNIFORM(1,1000,RANDOM()))::VARCHAR,6,'0')       AS area_id,
            (RANDOM() < 0.60)::BOOLEAN                                      AS is_default,
            CURRENT_TIMESTAMP()                                              AS _fivetran_synced
        FROM src
        UNION ALL
        SELECT
            'ADDR' || LPAD((SEQ4() + 1 + i * 20000000 + 10000000)::VARCHAR, 12, '0'),
            customer_id,
            'Flat ' || UNIFORM(1,500,RANDOM()) || ', Tower ' ||
            CHR(UNIFORM(65,70,RANDOM())) || ', Society ' ||
            LPAD((UNIFORM(1,500,RANDOM()))::VARCHAR,3,'0'),
            'AREA' || LPAD((UNIFORM(1,1000,RANDOM()))::VARCHAR,6,'0'),
            FALSE,
            CURRENT_TIMESTAMP()
        FROM src;
    END FOR;
END;
$$;
