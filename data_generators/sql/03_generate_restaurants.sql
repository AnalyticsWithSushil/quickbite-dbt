-- Step 3: Insert Restaurants batch using Snowflake session variables for offset and batch size.
-- Co-authored with CoCo

-- ============================================================
-- Step 3: Restaurants (500,000 rows) and Menu Items (10,000,000 rows)
-- Set offset_val and batch_size before running the INSERT.
-- ============================================================

-- RESTAURANTS BATCH TEMPLATE (5 batches of 100,000)
-- Adjust these values per batch: batch 1 → offset=0, batch 2 → offset=100000, etc.
SET offset_val  = 0;
SET batch_size  = 100000;

INSERT INTO RAW.QUICKBITE_RESTAURANTS.RESTAURANTS
SELECT
    'RST' || LPAD((SEQ4() + $offset_val)::VARCHAR, 8, '0'),
    'Restaurant_' || LPAD((SEQ4() + $offset_val)::VARCHAR, 8, '0'),
    LPAD((UNIFORM(1, 20, RANDOM()))::VARCHAR, 2, '0'),
    'AREA' || LPAD((UNIFORM(1, 1000, RANDOM()))::VARCHAR, 6, '0'),
    CASE UNIFORM(1, 14, RANDOM())
        WHEN 1  THEN 'north_indian' WHEN 2  THEN 'south_indian'
        WHEN 3  THEN 'chinese'      WHEN 4  THEN 'fast_food'
        WHEN 5  THEN 'pizza'        WHEN 6  THEN 'biryani'
        WHEN 7  THEN 'desserts'     WHEN 8  THEN 'beverages'
        WHEN 9  THEN 'continental'  WHEN 10 THEN 'mughlai'
        WHEN 11 THEN 'thai'         WHEN 12 THEN 'italian'
        WHEN 13 THEN 'mexican'      ELSE 'other'
    END,
    CASE UNIFORM(1,4,RANDOM())
        WHEN 1 THEN 'platinum' WHEN 2 THEN 'gold'
        WHEN 3 THEN 'silver'   ELSE 'bronze'
    END,
    (RANDOM()<0.92)::BOOLEAN,
    (RANDOM()<0.85)::BOOLEAN,
    (RANDOM()<0.15)::BOOLEAN,
    UNIFORM(10,60,RANDOM()),
    (UNIFORM(50,300,RANDOM()))::NUMBER(10,2),
    (UNIFORM(200,1500,RANDOM()))::NUMBER(10,2),
    CASE UNIFORM(1,4,RANDOM()) WHEN 1 THEN 0.25 WHEN 2 THEN 0.22 WHEN 3 THEN 0.20 ELSE 0.18 END,
    ROUND(NORMAL(4.0,0.6,RANDOM()),1),
    UNIFORM(0,50000,RANDOM()),
    DATEADD(SECOND,UNIFORM(0,157680000,RANDOM()),'2015-01-01'::TIMESTAMP_NTZ),
    DATEADD(SECOND,UNIFORM(0,126144000,RANDOM()),'2020-01-01'::TIMESTAMP_NTZ),
    CURRENT_TIMESTAMP()
FROM TABLE(GENERATOR(ROWCOUNT => $batch_size));
