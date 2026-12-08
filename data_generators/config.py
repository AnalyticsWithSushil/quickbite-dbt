"""
Snowflake connection config and row-count targets for each source table.
Edit ROW_COUNTS to scale up or down before running orchestrate.py.
"""

import os

# ---------------------------------------------------------------------------
# Snowflake connection
# ---------------------------------------------------------------------------
SNOWFLAKE_ACCOUNT   = os.getenv("SNOWFLAKE_ACCOUNT",   "YZPXZVX-GX03116")
SNOWFLAKE_USER      = os.getenv("SNOWFLAKE_USER",       "dbt")
SNOWFLAKE_PASSWORD  = os.getenv("SNOWFLAKE_PASSWORD")
SNOWFLAKE_ROLE      = os.getenv("SNOWFLAKE_ROLE",       "ACCOUNTADMIN")
SNOWFLAKE_DATABASE  = os.getenv("SNOWFLAKE_DATABASE",   "RAW")
SNOWFLAKE_WAREHOUSE = os.getenv("SNOWFLAKE_WAREHOUSE",  "DBT_WH")

# ---------------------------------------------------------------------------
# Target row counts  (set to desired scale before running)
# ---------------------------------------------------------------------------
ROW_COUNTS = {
    # Reference / dimension tables
    "cities":              20,
    "areas":            1_000,
    "promotions":      10_000,
    "payment_methods":     10,

    # Medium-scale dimensions
    "restaurants":    500_000,
    "menu_items":  10_000_000,
    "customers":  100_000_000,
    "delivery_partners": 5_000_000,

    # Large fact tables  (5-6 billion each)
    "orders":         5_000_000_000,
    "order_items":   15_000_000_000,   # ~3 items per order
    "deliveries":     4_000_000_000,   # ~80% of orders
    "payments":       5_000_000_000,
    "ratings":        3_000_000_000,   # ~60% of delivered orders
    "promo_redemptions": 1_000_000_000,
    "support_tickets":  100_000_000,
}

# Insert batch size per SQL statement (Snowflake handles up to 500M well per GENERATOR call)
BATCH_SIZE = 500_000_000

# Number of parallel threads for fact table generation
PARALLEL_THREADS = 4

# Date range for transactional data
DATE_START = "2020-01-01"
DATE_END   = "2024-12-31"
DATE_DAYS  = 1826   # 5 years

# Schema names in RAW database
SCHEMAS = {
    "customers":    "QUICKBITE_CUSTOMERS",
    "transactional":"QUICKBITE_TRANSACTIONAL",
    "payments":     "QUICKBITE_PAYMENTS",
    "delivery":     "QUICKBITE_DELIVERY",
    "engagement":   "QUICKBITE_ENGAGEMENT",
    "geography":    "QUICKBITE_GEOGRAPHY",
    "restaurants":  "QUICKBITE_RESTAURANTS",
    "promotions":   "QUICKBITE_PROMOTIONS",
    "support":      "QUICKBITE_SUPPORT",
}
