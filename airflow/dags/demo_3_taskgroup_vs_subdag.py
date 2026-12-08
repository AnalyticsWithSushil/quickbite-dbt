"""
Demo: TaskGroup (the modern replacement for SubDAGs).

A TaskGroup is *only* a UI grouping -- every task inside it is still a
normal task in this same DAG, run by the same scheduler/executor, in the
same DagRun. Compare that to the old SubDagOperator approach (removed in
recent Airflow), where the nested DAG got its own DagRun and its own
scheduling/executor cycle -- while the parent task sat occupying a worker
slot waiting on it, which is exactly what caused SubDAG deadlocks.

Expand "extract_and_load" in the Graph view to see the grouped tasks.
"""
from datetime import datetime

from airflow import DAG
from airflow.providers.standard.operators.python import PythonOperator
from airflow.sdk import TaskGroup


def extract(source):
    print(f"extracting from {source}")


def load(source):
    print(f"loading {source} into warehouse")


with DAG(
    dag_id="demo_3_taskgroup_vs_subdag",
    description="Shows TaskGroup usage as the SubDAG replacement",
    start_date=datetime(2026, 3, 1),
    schedule=None,
    catchup=False,
    tags=["demo", "concept:taskgroup"],
) as dag:
    with TaskGroup(group_id="extract_and_load") as extract_and_load:
        for source in ["customers", "orders", "deliveries"]:
            extract_task = PythonOperator(
                task_id=f"extract_{source}",
                python_callable=extract,
                op_kwargs={"source": source},
            )
            load_task = PythonOperator(
                task_id=f"load_{source}",
                python_callable=load,
                op_kwargs={"source": source},
            )
            extract_task >> load_task

    build_marts = PythonOperator(
        task_id="build_marts",
        python_callable=lambda: print("all sources loaded, building marts"),
    )

    extract_and_load >> build_marts
