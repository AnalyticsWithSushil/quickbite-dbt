"""
Demo: Sensors, and the risk of using too many.

`wait_poke_mode` uses mode="poke" (the default): while waiting, it holds
onto a worker slot the *entire* time, sleeping and re-checking. If you had
dozens of these waiting on slow upstreams, they'd starve the worker pool
and stall unrelated tasks across the whole Airflow instance.

`wait_reschedule_mode` waits for the same condition but with
mode="reschedule": between pokes it gives the worker slot back and goes
into an "up_for_reschedule" state, so it doesn't block other tasks while
idle. This (or event-driven Datasets/Assets, like DBT_PACKAGES_DATASET in
quickbite_dbt_daily.py) is what you want at any real scale.

Trigger this DAG and `touch /tmp/demo_sensor_marker` to let both sensors
succeed; otherwise they'll each time out after 60s.
"""
import os
from datetime import datetime, timedelta

from airflow import DAG
from airflow.providers.standard.sensors.python import PythonSensor


def marker_file_exists():
    return os.path.exists("/tmp/demo_sensor_marker")


with DAG(
    dag_id="demo_5_sensor_risk",
    description="Contrasts poke-mode sensors (hold a worker slot) with reschedule-mode sensors",
    start_date=datetime(2026, 3, 1),
    schedule=None,
    catchup=False,
    tags=["demo", "concept:sensors"],
) as dag:
    wait_poke_mode = PythonSensor(
        task_id="wait_poke_mode",
        python_callable=marker_file_exists,
        mode="poke",  # occupies a worker slot for the whole wait -- risky at scale
        poke_interval=10,
        timeout=60,
        soft_fail=True,  # so a missing marker file doesn't fail the demo DAG
    )

    wait_reschedule_mode = PythonSensor(
        task_id="wait_reschedule_mode",
        python_callable=marker_file_exists,
        mode="reschedule",  # releases the worker slot between pokes
        poke_interval=10,
        timeout=60,
        soft_fail=True,
    )
