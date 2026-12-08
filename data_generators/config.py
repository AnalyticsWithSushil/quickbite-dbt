"""
Snowflake connection settings for the QuickBite data generator.
Set these as environment variables before running orchestrate.py, for example in PowerShell:

    $env:SNOWFLAKE_ACCOUNT  = "<your-account-identifier>"
    $env:SNOWFLAKE_USER     = "<your-user>"
    $env:SNOWFLAKE_PASSWORD = "<your-password>"

Never commit real values to Git.
"""

import os

SNOWFLAKE_ACCOUNT   = os.getenv("SNOWFLAKE_ACCOUNT")
SNOWFLAKE_USER      = os.getenv("SNOWFLAKE_USER")
SNOWFLAKE_PASSWORD  = os.getenv("SNOWFLAKE_PASSWORD")
SNOWFLAKE_ROLE      = os.getenv("SNOWFLAKE_ROLE",      "ACCOUNTADMIN")
SNOWFLAKE_DATABASE  = os.getenv("SNOWFLAKE_DATABASE",  "RAW")
SNOWFLAKE_WAREHOUSE = os.getenv("SNOWFLAKE_WAREHOUSE", "DBT_WH")

if not (SNOWFLAKE_ACCOUNT and SNOWFLAKE_USER and SNOWFLAKE_PASSWORD):
    raise SystemExit("Set SNOWFLAKE_ACCOUNT, SNOWFLAKE_USER and SNOWFLAKE_PASSWORD first (see config.py).")
