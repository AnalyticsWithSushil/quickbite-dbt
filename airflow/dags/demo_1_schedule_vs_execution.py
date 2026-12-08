"""
Demo: schedule vs. actual execution time.

Schedule "0 3 * * *" means Airflow waits for the interval
[3am day N, 3am day N+1) to fully elapse, then runs a DagRun whose
logical_date is 3am day N -- even though the run itself physically
executes at 3am day N+1 (or later, whenever the scheduler gets to it).

Trigger this DAG manually and compare the printed logical_date /
data_interval_start / data_interval_end against the wall-clock time
the task actually prints for "now".

Note: a manually-triggered run with no explicit logical date has no
"logical_date" key in context at all (not even None) -- Airflow 3 only
sets it for scheduled runs or manual runs where one was passed in. This
is the same reason a Jinja template like `{{ ds }}` raises "'ds' is
undefined" on an untargeted manual trigger elsewhere (see
demo_6_safe_backfill.py) -- it's a deliberate guardrail, not a bug: a
date-partitioned pipeline should fail loudly rather than silently
guessing "today".
"""
from datetime import datetime, timezone

from airflow import DAG
from airflow.providers.standard.operators.python import PythonOperator


def show_schedule_vs_execution(**context):
    run_after = context["dag_run"].run_after
    logical_date = context.get("logical_date")
    data_interval_start = context.get("data_interval_start")
    data_interval_end = context.get("data_interval_end")
    now = datetime.now(timezone.utc)

    if logical_date is None:
        print("This run has no logical_date -- it's a manual trigger with no date specified.")
        print(f"run_after (earliest wall-clock time allowed to run): {run_after}")
        print(f"actual wall-clock time right now:                 {now}")
        return

    print(f"logical_date (the interval this run represents): {logical_date}")
    print(f"data_interval_start:                              {data_interval_start}")
    print(f"data_interval_end:                                {data_interval_end}")
    print(f"run_after (earliest wall-clock time allowed to run): {run_after}")
    print(f"actual wall-clock time right now:                 {now}")
    print(f"gap between logical_date and actual execution:    {now - logical_date}")


with DAG(
    dag_id="demo_1_schedule_vs_execution",
    description="Shows the gap between a DAG's logical_date and when it actually runs",
    start_date=datetime(2026, 3, 1),
    schedule="0 3 * * *",
    catchup=False,
    tags=["demo", "concept:schedule-vs-execution"],
) as dag:
    PythonOperator(
        task_id="print_schedule_vs_execution",
        python_callable=show_schedule_vs_execution,
    )
