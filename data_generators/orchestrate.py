"""
Orchestration script for QuickBite data generation.
Connects to Snowflake and executes all SQL generation scripts in order.
Large-table INSERT templates are looped from Python for maximum portability.

Usage:
    python orchestrate.py --step all          # run everything
    python orchestrate.py --step schemas      # step 0 only
    python orchestrate.py --step tables       # step 1 only
    python orchestrate.py --step reference    # step 2: cities/areas/promos/payment methods
    python orchestrate.py --step restaurants  # step 3: 500K restaurants + 10M menu items
    python orchestrate.py --step customers    # step 4: 100M customers + 5M delivery partners
    python orchestrate.py --step orders       # step 5: 5B orders
    python orchestrate.py --step items        # step 6: 15B order items
    python orchestrate.py --step facts        # step 7: deliveries/payments/ratings
    python orchestrate.py --step promo        # step 8: promo redemptions + support tickets
    python orchestrate.py --step verify       # step 9: row count checks
"""

import snowflake.connector
import argparse
import logging
import sys
import time
from pathlib import Path

import config

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    handlers=[logging.StreamHandler(sys.stdout)],
)
log = logging.getLogger(__name__)

SQL_DIR = Path(__file__).parent / "sql"


# ---------------------------------------------------------------------------
# Snowflake helpers
# ---------------------------------------------------------------------------

def get_connection():
    return snowflake.connector.connect(
        account=config.SNOWFLAKE_ACCOUNT,
        user=config.SNOWFLAKE_USER,
        password=config.SNOWFLAKE_PASSWORD,
        role=config.SNOWFLAKE_ROLE,
        database=config.SNOWFLAKE_DATABASE,
        warehouse=config.SNOWFLAKE_WAREHOUSE,
        session_parameters={
            "STATEMENT_TIMEOUT_IN_SECONDS": 86400,
            "QUERY_TAG": "quickbite_data_generator",
        },
    )


def exec_sql(cur, stmt: str, label: str = "", idx: int = 0, total: int = 0) -> int:
    """Execute a single SQL statement and return rowcount."""
    progress = f"[{idx}/{total}] " if total else ""
    log.info("  %s%s  %.80s...", label, progress, stmt.strip().replace("\n", " "))
    cur.execute(stmt)
    rows = cur.rowcount or 0
    if rows > 0:
        log.info("    done - {:,} rows".format(rows))
    else:
        log.info("    done")
    return rows


def split_sql(sql: str) -> list:
    """
    Split a SQL file into statements on semicolons, skipping comment lines.
    Does NOT split inside $$ blocks (preserved for EXECUTE IMMEDIATE if used).
    """
    statements = []
    current: list = []
    in_dollar = False

    for line in sql.splitlines():
        stripped = line.strip()

        if not in_dollar and stripped.startswith("--"):
            continue  # skip comment-only lines

        dollar_count = line.count("$$")
        if dollar_count % 2 == 1:   # odd toggles dollar-block state
            if not in_dollar:
                in_dollar = True
                current.append(line)
                continue
            else:
                current.append(line)
                in_dollar = False
                stmt = "\n".join(current).strip()
                if stmt:
                    statements.append(stmt)
                current = []
                continue

        if in_dollar:
            current.append(line)
        elif ";" in line:
            parts = line.split(";")
            for part in parts[:-1]:
                current.append(part)
                stmt = "\n".join(current).strip()
                if stmt:
                    statements.append(stmt)
                current = []
            if parts[-1].strip():
                current.append(parts[-1])
        else:
            current.append(line)

    remainder = "\n".join(current).strip()
    if remainder:
        statements.append(remainder)

    return [s for s in statements if s.strip()]


def run_sql_file(sql_file: Path, label: str = "") -> None:
    """Execute every statement in a plain SQL file (no template substitution)."""
    label = label or sql_file.stem
    log.info("=== %s: loading %s", label, sql_file.name)
    start = time.time()
    statements = split_sql(sql_file.read_text())
    log.info("    %d statements parsed", len(statements))
    conn = get_connection()
    try:
        cur = conn.cursor()
        for idx, stmt in enumerate(statements, 1):
            exec_sql(cur, stmt, label=f"[{label}]", idx=idx, total=len(statements))
    finally:
        conn.close()
    log.info("=== %s done in %.1fs", label, time.time() - start)


def run_batched(
    template_sql: str,
    batch_size: int,
    total_rows: int,
    label: str,
    menu_items: bool = False,
) -> None:
    """
    Execute a parameterized INSERT template in batches.
    Template must contain {offset_val} and {batch_size} placeholders.
    """
    total_batches = (total_rows + batch_size - 1) // batch_size
    log.info("=== %s: %d batches x %d rows = %d total",
             label, total_batches, batch_size, total_rows)
    total_inserted = 0
    conn = get_connection()
    try:
        cur = conn.cursor()
        for batch in range(total_batches):
            offset = batch * batch_size + 1
            actual_size = min(batch_size, total_rows - batch * batch_size)
            stmt = template_sql.format(offset_val=offset, batch_size=actual_size)
            log.info("  [%s] batch %d/%d  offset=%d  size=%d",
                     label, batch + 1, total_batches, offset, actual_size)
            cur.execute(stmt)
            rows = cur.rowcount or actual_size
            total_inserted += rows
            log.info("    inserted %d rows  (total so far: {:,})".format(total_inserted))
    finally:
        conn.close()
    log.info("=== %s complete - {:,} total rows in %.1fs".format(
        total_inserted, time.time() - time.time()), label)


# ---------------------------------------------------------------------------
# Step implementations
# ---------------------------------------------------------------------------

def step_schemas():
    run_sql_file(SQL_DIR / "00_create_schemas.sql", "schemas")


def step_tables():
    run_sql_file(SQL_DIR / "01_create_tables.sql", "tables")


def step_reference():
    run_sql_file(SQL_DIR / "02_generate_reference_data.sql", "reference")


def step_restaurants():
    """500K restaurants + 10M menu items using Python-driven batch loops."""
    start = time.time()

    rst_template = (SQL_DIR / "03_generate_restaurants.sql").read_text()

    conn = get_connection()
    try:
        cur = conn.cursor()
        cur.execute("USE DATABASE RAW")

        # Restaurants: 5 batches x 100K
        log.info("=== restaurants: 5 batches x 100,000 rows")
        for batch in range(5):
            offset = batch * 100_000 + 1
            stmt = rst_template.format(offset_val=offset, batch_size=100_000)
            log.info("  restaurant batch %d/5  offset=%d", batch + 1, offset)
            cur.execute(stmt)
            log.info("    %d rows inserted", cur.rowcount or 0)

        # Menu items: 10 batches x 1M
        log.info("=== menu_items: 10 batches x 1,000,000 rows")
        menu_template = """
INSERT INTO RAW.QUICKBITE_RESTAURANTS.MENU_ITEMS
SELECT
    'MI'  || LPAD((SEQ4() + {offset_val})::VARCHAR, 10, '0'),
    'RST' || LPAD((UNIFORM(1, 500000, RANDOM()))::VARCHAR, 8, '0'),
    'Item_' || LPAD((SEQ4() + {offset_val})::VARCHAR, 10, '0'),
    CASE UNIFORM(1,10,RANDOM())
        WHEN 1 THEN 'Starter'    WHEN 2 THEN 'Main Course'
        WHEN 3 THEN 'Dessert'    WHEN 4 THEN 'Beverage'
        WHEN 5 THEN 'Snack'      WHEN 6 THEN 'Bread'
        WHEN 7 THEN 'Rice'       WHEN 8 THEN 'Combo'
        WHEN 9 THEN 'Salad'      ELSE 'Soup'
    END,
    (UNIFORM(50, 800, RANDOM()))::NUMBER(10,2),
    (RANDOM() < 0.45)::BOOLEAN,
    (RANDOM() < 0.90)::BOOLEAN,
    CURRENT_TIMESTAMP()
FROM TABLE(GENERATOR(ROWCOUNT => {batch_size}))
"""
        for batch in range(10):
            offset = batch * 1_000_000 + 1
            stmt = menu_template.format(offset_val=offset, batch_size=1_000_000)
            log.info("  menu_items batch %d/10  offset=%d", batch + 1, offset)
            cur.execute(stmt)
            log.info("    %d rows inserted", cur.rowcount or 0)

    finally:
        conn.close()

    log.info("=== restaurants+menu_items done in %.1fs", time.time() - start)


def step_customers():
    """100M customers + 5M delivery partners."""
    start = time.time()
    conn = get_connection()
    try:
        cur = conn.cursor()
        cur.execute("USE DATABASE RAW")

        cust_tmpl = """
INSERT INTO RAW.QUICKBITE_CUSTOMERS.CUSTOMERS
SELECT
    'C' || LPAD((SEQ4() + {offset_val})::VARCHAR, 10, '0'),
    'Customer_' || LPAD((SEQ4() + {offset_val})::VARCHAR, 10, '0'),
    'user' || (SEQ4() + {offset_val})::VARCHAR || '@example.com',
    '+91' || LPAD((UNIFORM(7000000000,9999999999,RANDOM()))::VARCHAR, 10, '0'),
    LPAD((UNIFORM(1,20,RANDOM()))::VARCHAR, 2, '0'),
    CASE UNIFORM(1,6,RANDOM())
        WHEN 1 THEN 'organic'    WHEN 2 THEN 'paid_social'
        WHEN 3 THEN 'referral'   WHEN 4 THEN 'promo'
        WHEN 5 THEN 'app_store'  ELSE 'unknown'
    END,
    CASE UNIFORM(1,4,RANDOM())
        WHEN 1 THEN 'premium'    WHEN 2 THEN 'regular'
        WHEN 3 THEN 'occasional' ELSE 'new'
    END,
    (RANDOM()<0.88)::BOOLEAN,
    (RANDOM()<0.25)::BOOLEAN,
    DATEADD(SECOND,UNIFORM(0,157680000,RANDOM()),'2015-01-01'::TIMESTAMP_NTZ),
    DATEADD(SECOND,UNIFORM(0,31536000,RANDOM()),'2024-01-01'::TIMESTAMP_NTZ),
    DATEADD(SECOND,UNIFORM(0,126144000,RANDOM()),'2020-01-01'::TIMESTAMP_NTZ),
    CURRENT_TIMESTAMP()
FROM TABLE(GENERATOR(ROWCOUNT => {batch_size}))
"""
        total_customers = config.ROW_COUNTS["customers"]
        batch_size = config.BATCH_SIZE
        total_batches = (total_customers + batch_size - 1) // batch_size

        log.info("=== customers: %d batches x %d", total_batches, batch_size)
        for batch in range(total_batches):
            offset = batch * batch_size + 1
            size   = min(batch_size, total_customers - batch * batch_size)
            stmt   = cust_tmpl.format(offset_val=offset, batch_size=size)
            log.info("  customer batch %d/%d", batch + 1, total_batches)
            cur.execute(stmt)

        dp_tmpl = """
INSERT INTO RAW.QUICKBITE_DELIVERY.DELIVERY_PARTNERS
SELECT
    'DP' || LPAD((SEQ4() + {offset_val})::VARCHAR, 9, '0'),
    'Partner_' || LPAD((SEQ4() + {offset_val})::VARCHAR, 9, '0'),
    '+91' || LPAD((UNIFORM(7000000000,9999999999,RANDOM()))::VARCHAR, 10, '0'),
    CASE UNIFORM(1,4,RANDOM()) WHEN 1 THEN 'bicycle' WHEN 2 THEN 'motorcycle'
        WHEN 3 THEN 'scooter' ELSE 'car' END,
    LPAD((UNIFORM(1,20,RANDOM()))::VARCHAR, 2, '0'),
    (RANDOM()<0.90)::BOOLEAN,
    (RANDOM()<0.85)::BOOLEAN,
    UNIFORM(0,10000,RANDOM()),
    ROUND(NORMAL(4.1,0.5,RANDOM()),2),
    ROUND(UNIFORM(0.60,0.98,RANDOM()),3),
    DATEADD(SECOND,UNIFORM(0,157680000,RANDOM()),'2015-01-01'::TIMESTAMP_NTZ),
    DATEADD(SECOND,UNIFORM(0,126144000,RANDOM()),'2020-01-01'::TIMESTAMP_NTZ),
    CURRENT_TIMESTAMP()
FROM TABLE(GENERATOR(ROWCOUNT => {batch_size}))
"""
        total_dp = config.ROW_COUNTS["delivery_partners"]
        total_dp_batches = (total_dp + batch_size - 1) // batch_size
        log.info("=== delivery_partners: %d batches", total_dp_batches)
        for batch in range(total_dp_batches):
            offset = batch * batch_size + 1
            size   = min(batch_size, total_dp - batch * batch_size)
            stmt   = dp_tmpl.format(offset_val=offset, batch_size=size)
            log.info("  delivery_partners batch %d/%d", batch + 1, total_dp_batches)
            cur.execute(stmt)

    finally:
        conn.close()
    log.info("=== customers+delivery_partners done in %.1fs", time.time() - start)


def step_orders():
    """5B orders - the largest single generation job."""
    start = time.time()
    order_tmpl = """
INSERT INTO RAW.QUICKBITE_TRANSACTIONAL.ORDERS
WITH base AS (
    SELECT
        SEQ4() + {offset_val}                           AS row_num,
        RANDOM()                                         AS r1,
        UNIFORM(1, 100000000, RANDOM())                 AS cust_num,
        UNIFORM(1, 500000, RANDOM())                    AS rest_num,
        UNIFORM(1, 5000000, RANDOM())                   AS dp_num,
        UNIFORM(1, 20, RANDOM())                        AS city_num,
        UNIFORM(0, 126144000, RANDOM())                 AS sec_offset,
        UNIFORM(50, 2000, RANDOM())                     AS subtotal_raw,
        UNIFORM(0, 100, RANDOM())                       AS promo_roll
    FROM TABLE(GENERATOR(ROWCOUNT => {batch_size}))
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
    CASE WHEN subtotal_raw<150 THEN 40 WHEN subtotal_raw<500 THEN 30 ELSE 0 END::NUMBER(8,2),
    5::NUMBER(8,2),
    CASE WHEN promo_roll<20
         THEN ROUND(subtotal_raw*UNIFORM(0.05,0.30,RANDOM()),2) ELSE 0 END::NUMBER(10,2),
    ROUND(subtotal_raw*0.05,2)::NUMBER(10,2),
    (subtotal_raw +
     CASE WHEN subtotal_raw<150 THEN 40 WHEN subtotal_raw<500 THEN 30 ELSE 0 END + 5 -
     CASE WHEN promo_roll<20 THEN ROUND(subtotal_raw*UNIFORM(0.05,0.30,RANDOM()),2) ELSE 0 END +
     ROUND(subtotal_raw*0.05,2))::NUMBER(12,2),
    CASE WHEN r1<0.72 THEN 'delivered' WHEN r1<0.82 THEN 'cancelled'
         WHEN r1<0.87 THEN 'refunded'  WHEN r1<0.95 THEN 'out_for_delivery'
         WHEN r1<0.98 THEN 'preparing' ELSE 'accepted' END,
    CASE WHEN r1 BETWEEN 0.72 AND 0.82
         THEN CASE UNIFORM(1,5,RANDOM()) WHEN 1 THEN 'customer_cancelled'
                  WHEN 2 THEN 'restaurant_rejected' WHEN 3 THEN 'no_delivery_partner'
                  WHEN 4 THEN 'payment_failed' ELSE 'other' END
         ELSE NULL END,
    (RANDOM()<0.30)::BOOLEAN,
    DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ),
    CASE WHEN r1<0.82 THEN NULL
         ELSE DATEADD(SECOND,UNIFORM(60,300,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)) END,
    CASE WHEN r1<0.82 THEN NULL
         ELSE DATEADD(SECOND,UNIFORM(900,2700,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)) END,
    CASE WHEN r1<0.72 OR (r1>=0.82 AND r1<0.87)
         THEN DATEADD(SECOND,UNIFORM(2100,3600,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
         ELSE NULL END,
    CASE WHEN r1<0.72 OR (r1>=0.82 AND r1<0.87)
         THEN DATEADD(SECOND,UNIFORM(2700,5400,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
         ELSE NULL END,
    CASE WHEN r1>=0.72 AND r1<0.82
         THEN DATEADD(SECOND,UNIFORM(60,1800,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ))
         ELSE NULL END,
    DATEADD(SECOND,UNIFORM(2700,86400,RANDOM()),DATEADD(SECOND,sec_offset,'2020-01-01'::TIMESTAMP_NTZ)),
    CURRENT_TIMESTAMP()
FROM base
"""
    total = config.ROW_COUNTS["orders"]
    batch = config.BATCH_SIZE
    total_batches = (total + batch - 1) // batch
    log.info("=== orders: %d batches x %d = %d total", total_batches, batch, total)
    conn = get_connection()
    try:
        cur = conn.cursor()
        cur.execute("USE DATABASE RAW")
        for b in range(total_batches):
            offset = b * batch + 1
            size   = min(batch, total - b * batch)
            stmt   = order_tmpl.format(offset_val=offset, batch_size=size)
            log.info("  orders batch %d/%d  offset=%d  size=%d", b+1, total_batches, offset, size)
            cur.execute(stmt)
            log.info("    %d rows", cur.rowcount or 0)
    finally:
        conn.close()
    log.info("=== orders done in %.1fs", time.time() - start)


def step_items():
    """15B order items derived from orders table via TABLESAMPLE."""
    start = time.time()
    item_tmpl = """
INSERT INTO RAW.QUICKBITE_TRANSACTIONAL.ORDER_ITEMS
WITH sampled AS (
    SELECT order_id, restaurant_id
    FROM RAW.QUICKBITE_TRANSACTIONAL.ORDERS
    TABLESAMPLE BERNOULLI (0.1)
    LIMIT {batch_size}
),
expanded AS (
    SELECT s.order_id, s.restaurant_id,
           g.item_num
    FROM sampled s
    CROSS JOIN (SELECT SEQ4()+1 AS item_num FROM TABLE(GENERATOR(ROWCOUNT=>3))) g
)
SELECT
    'OI' || LPAD((SEQ4() + {offset_val})::VARCHAR, 13, '0'),
    order_id,
    'MI' || LPAD((UNIFORM(1,10000000,RANDOM()))::VARCHAR, 10, '0'),
    restaurant_id,
    'Item_' || LPAD((UNIFORM(1,10000000,RANDOM()))::VARCHAR, 10, '0'),
    CASE UNIFORM(1,10,RANDOM())
        WHEN 1 THEN 'Starter' WHEN 2 THEN 'Main Course' WHEN 3 THEN 'Dessert'
        WHEN 4 THEN 'Beverage' WHEN 5 THEN 'Snack' WHEN 6 THEN 'Bread'
        WHEN 7 THEN 'Rice' WHEN 8 THEN 'Combo' WHEN 9 THEN 'Salad' ELSE 'Soup'
    END,
    (RANDOM()<0.45)::BOOLEAN,
    UNIFORM(1,5,RANDOM()),
    (UNIFORM(50,800,RANDOM()))::NUMBER(10,2),
    CASE WHEN RANDOM()<0.20 THEN (UNIFORM(10,100,RANDOM()))::NUMBER(8,2) ELSE 0 END,
    CURRENT_TIMESTAMP(),
    CURRENT_TIMESTAMP()
FROM expanded
"""
    total = config.ROW_COUNTS["order_items"]
    batch = config.BATCH_SIZE
    total_batches = (total + batch - 1) // batch
    log.info("=== order_items: %d batches", total_batches)
    conn = get_connection()
    try:
        cur = conn.cursor()
        cur.execute("USE DATABASE RAW")
        for b in range(total_batches):
            offset = b * batch + 1
            size   = min(batch // 3, (total - b * batch) // 3)  # 3 items per sampled order
            stmt   = item_tmpl.format(offset_val=offset, batch_size=size)
            log.info("  order_items batch %d/%d", b+1, total_batches)
            cur.execute(stmt)
            log.info("    %d rows", cur.rowcount or 0)
    finally:
        conn.close()
    log.info("=== order_items done in %.1fs", time.time() - start)


def step_facts():
    """Deliveries (4B), Payments (5B), Ratings (3B) derived from orders."""
    run_sql_file(SQL_DIR / "07_generate_deliveries_payments_ratings.sql", "facts")


def step_promo():
    """Promo redemptions (1B) and support tickets (100M)."""
    run_sql_file(SQL_DIR / "08_generate_promo_redemptions_support.sql", "promo")


def step_verify():
    run_sql_file(SQL_DIR / "09_verify_row_counts.sql", "verify")


def step_dev():
    """
    Dev quick-load: truncates all tables and inserts >= 5,000 rows per table.
    Runs in ~3-5 minutes on an XS warehouse.
    Requires step_schemas and step_tables to have been run first.
    """
    run_sql_file(SQL_DIR / "10_quickload_dev_5k.sql", "dev")


# ---------------------------------------------------------------------------
# Main dispatcher
# ---------------------------------------------------------------------------

STEPS = {
    "schemas":     step_schemas,
    "tables":      step_tables,
    "reference":   step_reference,
    "restaurants": step_restaurants,
    "customers":   step_customers,
    "orders":      step_orders,
    "items":       step_items,
    "facts":       step_facts,
    "promo":       step_promo,
    "verify":      step_verify,
    "dev":         step_dev,
}

ALL_STEPS = ["schemas","tables","reference","restaurants","customers",
             "orders","items","facts","promo","verify"]


def main():
    parser = argparse.ArgumentParser(description="QuickBite data generator")
    parser.add_argument("--step", choices=["all"] + list(STEPS.keys()), default="all")
    args = parser.parse_args()

    if args.step == "all":
        for step in ALL_STEPS:
            log.info("=" * 60)
            log.info("STARTING STEP: %s", step.upper())
            log.info("=" * 60)
            STEPS[step]()
    else:
        STEPS[args.step]()


if __name__ == "__main__":
    main()
