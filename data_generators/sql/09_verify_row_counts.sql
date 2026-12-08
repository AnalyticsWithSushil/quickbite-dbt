-- ============================================================
-- Step 9: Verification - check row counts after generation
-- Run after all generation scripts complete.
-- ============================================================

USE DATABASE RAW;

SELECT 'CITIES'             AS table_name, COUNT(*) AS row_count FROM RAW.QUICKBITE_GEOGRAPHY.CITIES
UNION ALL
SELECT 'AREAS',                            COUNT(*)              FROM RAW.QUICKBITE_GEOGRAPHY.AREAS
UNION ALL
SELECT 'RESTAURANTS',                      COUNT(*)              FROM RAW.QUICKBITE_RESTAURANTS.RESTAURANTS
UNION ALL
SELECT 'MENU_ITEMS',                       COUNT(*)              FROM RAW.QUICKBITE_RESTAURANTS.MENU_ITEMS
UNION ALL
SELECT 'CUSTOMERS',                        COUNT(*)              FROM RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
UNION ALL
SELECT 'CUSTOMER_ADDRESSES',              COUNT(*)              FROM RAW.QUICKBITE_CUSTOMERS.CUSTOMER_ADDRESSES
UNION ALL
SELECT 'DELIVERY_PARTNERS',               COUNT(*)              FROM RAW.QUICKBITE_DELIVERY.DELIVERY_PARTNERS
UNION ALL
SELECT 'ORDERS',                           COUNT(*)              FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
UNION ALL
SELECT 'ORDER_ITEMS',                      COUNT(*)              FROM RAW.QUICKBITE_TRANSACTIONAL.ORDER_ITEMS
UNION ALL
SELECT 'DELIVERIES',                       COUNT(*)              FROM RAW.QUICKBITE_DELIVERY.DELIVERIES
UNION ALL
SELECT 'PAYMENTS',                         COUNT(*)              FROM RAW.QUICKBITE_PAYMENTS.PAYMENTS
UNION ALL
SELECT 'RATINGS',                          COUNT(*)              FROM RAW.QUICKBITE_ENGAGEMENT.RATINGS
UNION ALL
SELECT 'PROMOTIONS',                       COUNT(*)              FROM RAW.QUICKBITE_PROMOTIONS.PROMOTIONS
UNION ALL
SELECT 'PROMO_REDEMPTIONS',               COUNT(*)              FROM RAW.QUICKBITE_PROMOTIONS.PROMO_REDEMPTIONS
UNION ALL
SELECT 'SUPPORT_TICKETS',                 COUNT(*)              FROM RAW.QUICKBITE_SUPPORT.SUPPORT_TICKETS
ORDER BY 1;

-- Sample data quality checks
SELECT
    order_status,
    COUNT(*)                                    AS orders,
    ROUND(AVG(total_amount), 2)                 AS avg_order_value,
    SUM(total_amount) / 1e9                     AS gmv_billions_inr
FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
GROUP BY 1
ORDER BY 2 DESC;

-- FK sanity check: orders referencing non-existent customers
SELECT COUNT(*) AS orphan_orders
FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS o
LEFT JOIN RAW.QUICKBITE_CUSTOMERS.CUSTOMERS c ON o.customer_id = c.customer_id
WHERE c.customer_id IS NULL
LIMIT 1;
