from datetime import datetime, timedelta

from airflow import DAG
from airflow.datasets import Dataset
from airflow.providers.standard.operators.bash import BashOperator

DBT_PROJECT_DIR = "/home/insightstack/Food-Delivery-Analytics-Platform-1/dbt"
DBT_PROFILES_DIR = "/home/insightstack/.dbt"
DBT_BIN = "/home/insightstack/.local/bin/dbt"
DBT_PACKAGES_DATASET = Dataset("quickbite://dbt/packages")
DBT_WAREHOUSE_DATASET = Dataset("quickbite://events/build_complete")

BASH_ENV = {
    "DBT_PROFILES_DIR": DBT_PROFILES_DIR,
    "PATH": "/home/insightstack/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
    "HOME": "/home/insightstack",
}

default_args = {
    "owner": "insightstack",
    "depends_on_past": False,
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
}

with DAG(
    dag_id="quickbite_dbt_daily",
    description="Daily dbt build for QuickBite food delivery analytics",
    start_date=datetime(2026, 3, 1),
    schedule="0 3 * * *",
    catchup=False,
    max_active_runs=1,
    default_args=default_args,
    tags=["dbt", "snowflake", "quickbite"],
) as dag:
    dbt_deps = BashOperator(
        task_id="dbt_deps",
        bash_command=f"cd {DBT_PROJECT_DIR} && {DBT_BIN} deps --profile quickbite_food_delivery --target dev",
        outlets=[DBT_PACKAGES_DATASET],
        env=BASH_ENV,
        append_env=True,
    )

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"cd {DBT_PROJECT_DIR} && {DBT_BIN} build --fail-fast --profile quickbite_food_delivery --target dev",
        inlets=[DBT_PACKAGES_DATASET],
        outlets=[DBT_WAREHOUSE_DATASET],
        env=BASH_ENV,
        append_env=True,
    )

    dbt_deps >> dbt_build
