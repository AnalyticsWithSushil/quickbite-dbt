"""
Demo: triggering dbt from Airflow, and what a DAG must account for.

This mirrors quickbite_dbt_daily.py but the comments call out each concern
explicitly. See that DAG for the "real" production version.

Concerns baked in below:
  1. Environment isolation  -> explicit DBT_PROFILES_DIR/PATH, explicit --target
  2. Deps freshness         -> `dbt deps` always runs before `build`
  3. Idempotency            -> relies on the dbt models themselves being
                                incremental-safe; the DAG can't fix a
                                non-idempotent model, but it should never
                                fight the model by e.g. running build twice
                                concurrently (see max_active_runs below)
  4. Failure granularity    -> --fail-fast stops the whole build at the first
                                error; splitting by --select per layer gives
                                more targeted retries/alerts than one big task
  5. Concurrency/warehouse  -> max_active_runs=1 + threads set in profiles.yml
                                stop concurrent runs from hammering Snowflake
  6. Secrets                -> credentials come from DBT_PROFILES_DIR's
                                profiles.yml (or env vars), never hardcoded
                                in this file
"""
from datetime import datetime, timedelta

from airflow import DAG
from airflow.providers.standard.operators.bash import BashOperator

DBT_PROJECT_DIR = "/home/insightstack/Food-Delivery-Analytics-Platform-1/dbt"
DBT_PROFILES_DIR = "/home/insightstack/.dbt"
DBT_BIN = "/home/insightstack/.local/bin/dbt"
DBT_TARGET = "dev"

BASH_ENV = {
    "DBT_PROFILES_DIR": DBT_PROFILES_DIR,
    "PATH": "/home/insightstack/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
    "HOME": "/home/insightstack",
}

default_args = {
    "owner": "insightstack",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
}

with DAG(
    dag_id="demo_4_dbt_trigger_considerations",
    description="Annotated dbt-trigger pattern showing what a DAG must account for",
    start_date=datetime(2026, 3, 1),
    schedule=None,
    catchup=False,
    max_active_runs=1,  # concern 5: never run two builds against the same warehouse concurrently
    default_args=default_args,
    tags=["demo", "concept:dbt-trigger"],
) as dag:
    dbt_deps = BashOperator(
        task_id="dbt_deps",
        bash_command=f"cd {DBT_PROJECT_DIR} && {DBT_BIN} deps --profile quickbite_food_delivery --target {DBT_TARGET}",
        env=BASH_ENV,
        append_env=True,
    )

    # split by layer instead of one giant `dbt build` -- if staging fails,
    # marts never even attempt to run, and the failure is scoped to a layer
    dbt_build_staging = BashOperator(
        task_id="dbt_build_staging",
        bash_command=(
            f"cd {DBT_PROJECT_DIR} && {DBT_BIN} build --fail-fast "
            f"--select staging.* --profile quickbite_food_delivery --target {DBT_TARGET}"
        ),
        env=BASH_ENV,
        append_env=True,
    )

    dbt_build_intermediate = BashOperator(
        task_id="dbt_build_intermediate",
        bash_command=(
            f"cd {DBT_PROJECT_DIR} && {DBT_BIN} build --fail-fast "
            f"--select intermediate.* --profile quickbite_food_delivery --target {DBT_TARGET}"
        ),
        env=BASH_ENV,
        append_env=True,
    )

    dbt_build_marts = BashOperator(
        task_id="dbt_build_marts",
        bash_command=(
            f"cd {DBT_PROJECT_DIR} && {DBT_BIN} build --fail-fast "
            f"--select marts.* --profile quickbite_food_delivery --target {DBT_TARGET}"
        ),
        env=BASH_ENV,
        append_env=True,
    )

    dbt_deps >> dbt_build_staging >> dbt_build_intermediate >> dbt_build_marts
