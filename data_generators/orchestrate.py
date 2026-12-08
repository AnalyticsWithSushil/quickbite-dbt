"""
QuickBite data generator: loads a small development dataset into the RAW database.

Steps (run in this order the first time):
    python orchestrate.py --step schemas   # 00: create RAW schemas
    python orchestrate.py --step tables    # 01: create raw tables
    python orchestrate.py --step dev       # 10: load >= 5,000 rows per table (50k orders)

Or run all three at once:
    python orchestrate.py                  # same as --step all

Set your Snowflake connection with environment variables first (see config.py).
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


# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

def step_schemas():
    run_sql_file(SQL_DIR / "00_create_schemas.sql", "schemas")


def step_tables():
    run_sql_file(SQL_DIR / "01_create_tables.sql", "tables")


def step_dev():
    """
    Dev quick-load: truncates all tables and inserts >= 5,000 rows per table.
    Runs in about 3 to 5 minutes on an XS warehouse.
    Needs step_schemas and step_tables to have run first.
    """
    run_sql_file(SQL_DIR / "10_quickload_dev_5k.sql", "dev")


STEPS = {
    "schemas": step_schemas,
    "tables":  step_tables,
    "dev":     step_dev,
}

ALL_STEPS = ["schemas", "tables", "dev"]


def main():
    parser = argparse.ArgumentParser(description="QuickBite data generator (5k dev load)")
    parser.add_argument("--step", choices=["all"] + list(STEPS.keys()), default="all")
    args = parser.parse_args()

    steps = ALL_STEPS if args.step == "all" else [args.step]
    for step in steps:
        log.info("=" * 60)
        log.info("STARTING STEP: %s", step.upper())
        log.info("=" * 60)
        STEPS[step]()


if __name__ == "__main__":
    main()
