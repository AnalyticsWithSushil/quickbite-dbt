-- ============================================================
-- Step 2: Reference data - Cities, Areas, Payment Methods, Promotions
-- Small tables inserted with literal VALUES or small GENERATORs.
-- ============================================================

USE DATABASE RAW;

-- -------------------------------------------------------
-- CITIES (20 Indian cities across 3 tiers)
-- -------------------------------------------------------
INSERT INTO RAW.QUICKBITE_GEOGRAPHY.CITIES VALUES
('1',  'Mumbai',          'Maharashtra',     '1', TRUE,  TRUE,  '2015-01-01', CURRENT_TIMESTAMP()),
('2',  'Delhi',           'Delhi',           '1', TRUE,  TRUE,  '2015-01-01', CURRENT_TIMESTAMP()),
('3',  'Bengaluru',       'Karnataka',       '1', TRUE,  TRUE,  '2015-03-01', CURRENT_TIMESTAMP()),
('4',  'Chennai',         'Tamil Nadu',      '1', TRUE,  TRUE,  '2015-06-01', CURRENT_TIMESTAMP()),
('5',  'Hyderabad',       'Telangana',       '1', TRUE,  TRUE,  '2015-06-01', CURRENT_TIMESTAMP()),
('6',  'Kolkata',         'West Bengal',     '1', TRUE,  TRUE,  '2015-09-01', CURRENT_TIMESTAMP()),
('7',  'Pune',            'Maharashtra',     '2', FALSE, TRUE,  '2016-01-01', CURRENT_TIMESTAMP()),
('8',  'Ahmedabad',       'Gujarat',         '2', FALSE, TRUE,  '2016-04-01', CURRENT_TIMESTAMP()),
('9',  'Jaipur',          'Rajasthan',       '2', FALSE, TRUE,  '2016-06-01', CURRENT_TIMESTAMP()),
('10', 'Lucknow',         'Uttar Pradesh',   '2', FALSE, TRUE,  '2016-06-01', CURRENT_TIMESTAMP()),
('11', 'Surat',           'Gujarat',         '2', FALSE, TRUE,  '2017-01-01', CURRENT_TIMESTAMP()),
('12', 'Nagpur',          'Maharashtra',     '2', FALSE, TRUE,  '2017-03-01', CURRENT_TIMESTAMP()),
('13', 'Chandigarh',      'Punjab',          '2', FALSE, TRUE,  '2017-06-01', CURRENT_TIMESTAMP()),
('14', 'Coimbatore',      'Tamil Nadu',      '2', FALSE, TRUE,  '2017-09-01', CURRENT_TIMESTAMP()),
('15', 'Kochi',           'Kerala',          '2', FALSE, TRUE,  '2018-01-01', CURRENT_TIMESTAMP()),
('16', 'Bhubaneswar',     'Odisha',          '3', FALSE, TRUE,  '2018-06-01', CURRENT_TIMESTAMP()),
('17', 'Indore',          'Madhya Pradesh',  '3', FALSE, TRUE,  '2018-06-01', CURRENT_TIMESTAMP()),
('18', 'Visakhapatnam',   'Andhra Pradesh',  '3', FALSE, TRUE,  '2019-01-01', CURRENT_TIMESTAMP()),
('19', 'Patna',           'Bihar',           '3', FALSE, TRUE,  '2019-06-01', CURRENT_TIMESTAMP()),
('20', 'Guwahati',        'Assam',           '3', FALSE, TRUE,  '2020-01-01', CURRENT_TIMESTAMP());

-- -------------------------------------------------------
-- AREAS (1,000 areas - 50 per city via GENERATOR)
-- -------------------------------------------------------
INSERT INTO RAW.QUICKBITE_GEOGRAPHY.AREAS
SELECT
    'AREA' || LPAD((ROW_NUMBER() OVER (ORDER BY SEQ4()))::VARCHAR, 6, '0') AS area_id,
    LPAD((UNIFORM(1, 20, RANDOM()))::VARCHAR, 2, '0')                       AS city_id,
    'Area_' || LPAD((SEQ4() + 1)::VARCHAR, 6, '0')                         AS area_name,
    LPAD((UNIFORM(100000, 999999, RANDOM()))::VARCHAR, 6, '0')              AS pin_code,
    CURRENT_TIMESTAMP()                                                      AS _fivetran_synced
FROM TABLE(GENERATOR(ROWCOUNT => 1000));

-- -------------------------------------------------------
-- PAYMENT METHODS (10 rows - static reference)
-- -------------------------------------------------------
INSERT INTO RAW.QUICKBITE_PAYMENTS.PAYMENT_METHODS VALUES
('PM01', 'upi',              'digital', 0.0050),
('PM02', 'credit_card',      'card',    0.0200),
('PM03', 'debit_card',       'card',    0.0150),
('PM04', 'net_banking',      'digital', 0.0100),
('PM05', 'wallet',           'digital', 0.0075),
('PM06', 'cash_on_delivery', 'cash',    0.0000),
('PM07', 'emi',              'credit',  0.0250),
('PM08', 'pay_later',        'credit',  0.0300),
('PM09', 'phonepe',          'digital', 0.0050),
('PM10', 'amazon_pay',       'digital', 0.0060);

-- -------------------------------------------------------
-- PROMOTIONS (10,000 rows)
-- -------------------------------------------------------
INSERT INTO RAW.QUICKBITE_PROMOTIONS.PROMOTIONS
SELECT
    'PRO' || LPAD((SEQ4() + 1)::VARCHAR, 8, '0')                                 AS promo_id,
    'CODE' || LPAD((SEQ4() + 1)::VARCHAR, 8, '0')                                AS promo_code,
    'Promotion ' || (SEQ4() + 1)::VARCHAR                                         AS promo_name,
    'Auto-generated promotion ' || (SEQ4() + 1)::VARCHAR                          AS promo_description,
    CASE UNIFORM(1, 3, RANDOM())
        WHEN 1 THEN 'percentage'
        WHEN 2 THEN 'flat'
        ELSE 'free_delivery'
    END                                                                             AS discount_type,
    CASE UNIFORM(1, 3, RANDOM())
        WHEN 1 THEN UNIFORM(10, 50, RANDOM())::NUMBER(10,2)    -- percentage
        WHEN 2 THEN UNIFORM(20, 200, RANDOM())::NUMBER(10,2)   -- flat rupees
        ELSE 0                                                  -- free delivery
    END                                                                             AS discount_value,
    CASE UNIFORM(1, 2, RANDOM()) WHEN 1 THEN 'quickbite' ELSE 'restaurant' END       AS promo_funder,
    (UNIFORM(0, 300, RANDOM()))::NUMBER(10,2)                                      AS min_order_value,
    UNIFORM(100, 100000, RANDOM())                                                 AS max_redemptions,
    UNIFORM(1, 5, RANDOM())                                                        AS max_redemptions_per_customer,
    (RANDOM() < 0.20)::BOOLEAN                                                     AS is_new_customer_only,
    PARSE_JSON('null')                                                              AS eligible_cuisine_types,
    DATEADD(DAY, UNIFORM(0, 1460, RANDOM()), '2020-01-01'::DATE)                  AS valid_from,
    DATEADD(DAY, UNIFORM(30, 180, RANDOM()),
        DATEADD(DAY, UNIFORM(0, 1460, RANDOM()), '2020-01-01'::DATE))             AS valid_to,
    (RANDOM() < 0.70)::BOOLEAN                                                     AS is_active,
    DATEADD(SECOND, UNIFORM(0, 126144000, RANDOM()), '2020-01-01'::TIMESTAMP_NTZ) AS updated_at,
    DATEADD(SECOND, UNIFORM(0, 126144000, RANDOM()), '2020-01-01'::TIMESTAMP_NTZ) AS _fivetran_synced
FROM TABLE(GENERATOR(ROWCOUNT => 10000));
