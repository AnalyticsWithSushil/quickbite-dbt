-- ============================================================
-- Step 4: Customers - 100,000,000 rows
-- 200 batches of 500K rows each
-- Run via orchestrate.py which executes batches in parallel
-- ============================================================

-- Template for one batch (orchestrate.py substitutes :batch_offset and :batch_size)
-- Direct SQL below is for manual execution of all 200 batches sequentially.

USE DATABASE RAW;

-- PATTERN: run this block 200 times changing the offset each time
-- orchestrate.py handles parallelism; this file shows the single-batch template

-- SINGLE BATCH TEMPLATE (used by orchestrate.py):
/*
INSERT INTO RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
SELECT
    'C' || LPAD((SEQ4() + :batch_offset)::VARCHAR, 10, '0')                       AS customer_id,
    'Customer_' || LPAD((SEQ4() + :batch_offset)::VARCHAR, 10, '0')               AS customer_name,
    'user' || (SEQ4() + :batch_offset)::VARCHAR || '@example.com'                  AS customer_email,
    '+91' || LPAD((UNIFORM(7000000000, 9999999999, RANDOM()))::VARCHAR, 10, '0')   AS customer_phone,
    LPAD((UNIFORM(1, 20, RANDOM()))::VARCHAR, 2, '0')                              AS city_id,
    CASE UNIFORM(1, 6, RANDOM())
        WHEN 1 THEN 'organic'
        WHEN 2 THEN 'paid_social'
        WHEN 3 THEN 'referral'
        WHEN 4 THEN 'promo'
        WHEN 5 THEN 'app_store'
        ELSE 'unknown'
    END                                                                             AS acquisition_channel,
    CASE UNIFORM(1, 4, RANDOM())
        WHEN 1 THEN 'premium'
        WHEN 2 THEN 'regular'
        WHEN 3 THEN 'occasional'
        ELSE 'new'
    END                                                                             AS customer_segment,
    (RANDOM() < 0.88)::BOOLEAN                                                     AS is_active,
    (RANDOM() < 0.25)::BOOLEAN                                                     AS is_pro_subscriber,
    DATEADD(SECOND, UNIFORM(0, 157680000, RANDOM()), '2015-01-01'::TIMESTAMP_NTZ) AS created_at,
    DATEADD(SECOND, UNIFORM(0, 31536000, RANDOM()),  '2024-01-01'::TIMESTAMP_NTZ) AS last_login_at,
    DATEADD(SECOND, UNIFORM(0, 126144000, RANDOM()), '2020-01-01'::TIMESTAMP_NTZ) AS updated_at,
    CURRENT_TIMESTAMP()                                                             AS _fivetran_synced
FROM TABLE(GENERATOR(ROWCOUNT => :batch_size));
*/

-- DIRECT SEQUENTIAL EXECUTION (200 batches of 500K = 100M rows total)
-- NOTE: For production use, run orchestrate.py instead for parallel execution

EXECUTE IMMEDIATE $$
DECLARE
    batch_size INTEGER DEFAULT 500000;
    total_batches INTEGER DEFAULT 200;
    i INTEGER DEFAULT 0;
    offset_val INTEGER;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        offset_val := i * batch_size + 1;
        INSERT INTO RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
        SELECT
            'C' || LPAD((SEQ4() + :offset_val)::VARCHAR, 10, '0'),
            'Customer_' || LPAD((SEQ4() + :offset_val)::VARCHAR, 10, '0'),
            'user' || (SEQ4() + :offset_val)::VARCHAR || '@example.com',
            '+91' || LPAD((UNIFORM(7000000000, 9999999999, RANDOM()))::VARCHAR, 10, '0'),
            LPAD((UNIFORM(1, 20, RANDOM()))::VARCHAR, 2, '0'),
            CASE UNIFORM(1,6,RANDOM()) WHEN 1 THEN 'organic' WHEN 2 THEN 'paid_social'
                WHEN 3 THEN 'referral' WHEN 4 THEN 'promo' WHEN 5 THEN 'app_store' ELSE 'unknown' END,
            CASE UNIFORM(1,4,RANDOM()) WHEN 1 THEN 'premium' WHEN 2 THEN 'regular'
                WHEN 3 THEN 'occasional' ELSE 'new' END,
            (RANDOM()<0.88)::BOOLEAN,
            (RANDOM()<0.25)::BOOLEAN,
            DATEADD(SECOND,UNIFORM(0,157680000,RANDOM()),'2015-01-01'::TIMESTAMP_NTZ),
            DATEADD(SECOND,UNIFORM(0,31536000,RANDOM()),'2024-01-01'::TIMESTAMP_NTZ),
            DATEADD(SECOND,UNIFORM(0,126144000,RANDOM()),'2020-01-01'::TIMESTAMP_NTZ),
            CURRENT_TIMESTAMP()
        FROM TABLE(GENERATOR(ROWCOUNT => :batch_size));
    END FOR;
END;
$$;

-- -------------------------------------------------------
-- DELIVERY PARTNERS - 5,000,000 rows (10 batches of 500K)
-- -------------------------------------------------------
EXECUTE IMMEDIATE $$
DECLARE
    batch_size INTEGER DEFAULT 500000;
    total_batches INTEGER DEFAULT 10;
    i INTEGER DEFAULT 0;
    offset_val INTEGER;
BEGIN
    FOR i IN 0 TO total_batches - 1 DO
        offset_val := i * batch_size + 1;
        INSERT INTO RAW.QUICKBITE_DELIVERY.DELIVERY_PARTNERS
        SELECT
            'DP' || LPAD((SEQ4() + :offset_val)::VARCHAR, 9, '0'),
            'Partner_' || LPAD((SEQ4() + :offset_val)::VARCHAR, 9, '0'),
            '+91' || LPAD((UNIFORM(7000000000,9999999999,RANDOM()))::VARCHAR, 10, '0'),
            CASE UNIFORM(1,4,RANDOM()) WHEN 1 THEN 'bicycle' WHEN 2 THEN 'motorcycle'
                WHEN 3 THEN 'scooter' ELSE 'car' END,
            LPAD((UNIFORM(1,20,RANDOM()))::VARCHAR,2,'0'),
            (RANDOM()<0.90)::BOOLEAN,
            (RANDOM()<0.85)::BOOLEAN,
            UNIFORM(0,10000,RANDOM()),
            ROUND(NORMAL(4.1,0.5,RANDOM()),2),
            ROUND(UNIFORM(0.60,0.98,RANDOM()),3),
            DATEADD(SECOND,UNIFORM(0,157680000,RANDOM()),'2015-01-01'::TIMESTAMP_NTZ),
            DATEADD(SECOND,UNIFORM(0,126144000,RANDOM()),'2020-01-01'::TIMESTAMP_NTZ),
            CURRENT_TIMESTAMP()
        FROM TABLE(GENERATOR(ROWCOUNT => :batch_size));
    END FOR;
END;
$$;
