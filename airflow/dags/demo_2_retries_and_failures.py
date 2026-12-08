"""
Demo: failure handling and retries.

- `flaky_task` fails deterministically on its first two attempts (using
  try_number from context) and succeeds on the 3rd, so you can watch
  Airflow retry it in the UI (Task Instance -> Try Number).
- `on_failure_callback` / `on_retry_callback` show where you'd hook in
  Slack/PagerDuty alerting.
- `always_notify` uses trigger_rule="all_done" so it runs regardless of
  whether upstream tasks succeeded or failed -- useful for cleanup or
  "pipeline finished" notifications.
"""
from datetime import datetime, timedelta

from airflow import DAG
from airflow.exceptions import AirflowException
from airflow.providers.standard.operators.python import PythonOperator


def on_retry(context):
    ti = context["task_instance"]
    print(f"ALERT (retry): {ti.task_id} failed, retrying (try {ti.try_number})")


def on_failure(context):
    ti = context["task_instance"]
    print(f"ALERT (final failure): {ti.task_id} exhausted all retries")


def flaky_task(**context):
    try_number = context["task_instance"].try_number
    if try_number < 3:
        raise AirflowException(f"Simulated failure on attempt {try_number}")
    print("Succeeded on attempt 3")


def always_notify(**context):
    print("Pipeline finished (success or failure) -- this always runs")


default_args = {
    "owner": "insightstack",
    "retries": 2,
    "retry_delay": timedelta(seconds=30),
    "on_retry_callback": on_retry,
    "on_failure_callback": on_failure,
}

with DAG(
    dag_id="demo_2_retries_and_failures",
    description="Shows retries, retry callbacks, and trigger_rule=all_done",
    start_date=datetime(2026, 3, 1),
    schedule=None,
    catchup=False,
    default_args=default_args,
    tags=["demo", "concept:retries"],
) as dag:
    flaky = PythonOperator(
        task_id="flaky_task",
        python_callable=flaky_task,
    )

    notify = PythonOperator(
        task_id="always_notify",
        python_callable=always_notify,
        trigger_rule="all_done",
    )

    flaky >> notify
