"""
Pipeline ELT de Maven Fuzzy Factory, orquestado con Prefect 3. Integra dos fuentes:

    MySQL (órdenes, sesiones, productos) ─┐
                                          ├─ Airbyte → MotherDuck → dbt build → validación → Metabase
    API Nager.Date (feriados de EE.UU.) ──┘

Las dos syncs de Airbyte corren en paralelo; dbt espera a que terminen ambas.

Uso (desde la raíz del repo, con .venv activado):

    prefect server start                               # UI en http://127.0.0.1:4200
    python orchestration/ecommerce_pipeline.py               # una ejecución
    python orchestration/ecommerce_pipeline.py --serve       # deployment con schedule diario
    prefect deployment run "Ecommerce ELT Pipeline/ecommerce-daily" --watch

La configuración se lee de .env (ver .env.example). No hay secretos en el código.
"""

from __future__ import annotations

import os
import sys
import time
from pathlib import Path

import duckdb
import httpx
from dotenv import load_dotenv
from prefect import flow, get_run_logger, task
from prefect.schedules import Cron
from prefect_dbt import PrefectDbtRunner, PrefectDbtSettings

REPO_DIR = Path(__file__).resolve().parent.parent
load_dotenv(REPO_DIR / ".env")

AIRBYTE_API_URL = os.getenv("AIRBYTE_API_URL", "http://localhost:8000/api/public/v1")
AIRBYTE_CONNECTION_ID = os.getenv("AIRBYTE_CONNECTION_ID")
AIRBYTE_HOLIDAYS_CONNECTION_ID = os.getenv("AIRBYTE_HOLIDAYS_CONNECTION_ID")
DBT_PROJECT_DIR = Path(os.getenv("DBT_PROJECT_DIR", REPO_DIR))
DBT_PROFILES_DIR = Path(os.getenv("DBT_PROFILES_DIR", REPO_DIR))
METABASE_URL = os.getenv("METABASE_URL")

TERMINAL_FAILURES = {"failed", "cancelled", "incomplete"}


def _airbyte_token(client: httpx.Client) -> str:
    """Airbyte OSS 1.x+ usa credenciales de aplicación (abctl local credentials)."""
    base = AIRBYTE_API_URL.split("/api/public/v1")[0]
    response = client.post(
        f"{base}/api/v1/applications/token",
        json={
            "client_id": os.environ["AIRBYTE_CLIENT_ID"],
            "client_secret": os.environ["AIRBYTE_CLIENT_SECRET"],
            "grant-type": "client_credentials",
        },
    )
    response.raise_for_status()
    return response.json()["access_token"]


@task(name="Airbyte · sync", task_run_name="Airbyte · sync {source_name}", retries=2, retry_delay_seconds=60)
def sync_airbyte(connection_id: str, source_name: str, poll_seconds: int = 15, timeout_minutes: int = 90) -> dict:
    """Crea un job de sync con la API pública (POST /jobs) y espera a que termine."""
    logger = get_run_logger()
    with httpx.Client(timeout=60) as client:
        headers = {"Authorization": f"Bearer {_airbyte_token(client)}"}
        created = client.post(
            f"{AIRBYTE_API_URL}/jobs",
            json={"jobType": "sync", "connectionId": connection_id},
            headers=headers,
        )
        if created.status_code == 409:
            # Ya hay un sync corriendo para esta connection: se espera ese job.
            running = client.get(
                f"{AIRBYTE_API_URL}/jobs",
                params={"connectionId": connection_id, "status": "running", "limit": 1},
                headers=headers,
            )
            running.raise_for_status()
            job_id = running.json()["data"][0]["jobId"]
            logger.warning(f"Ya había un sync en curso; se espera el job {job_id}")
        else:
            created.raise_for_status()
            job_id = created.json()["jobId"]
            logger.info(f"Job de Airbyte {job_id} creado para la connection {connection_id}")

        deadline = time.monotonic() + timeout_minutes * 60
        status = None
        while time.monotonic() < deadline:
            # El token dura poco; se renueva en cada consulta.
            headers = {"Authorization": f"Bearer {_airbyte_token(client)}"}
            job = client.get(f"{AIRBYTE_API_URL}/jobs/{job_id}", headers=headers)
            job.raise_for_status()
            job = job.json()
            if job["status"] != status:
                status = job["status"]
                logger.info(f"Job {job_id}: {status}")
            if status == "succeeded":
                logger.info(
                    f"Sync OK · {job.get('rowsSynced', 0):,} filas · "
                    f"{job.get('bytesSynced', 0) / 1e6:,.1f} MB · duración {job.get('duration')}"
                )
                return {
                    "source": source_name, "job_id": job_id,
                    "rows_synced": job.get("rowsSynced", 0), "duration": job.get("duration"),
                }
            if status in TERMINAL_FAILURES:
                raise RuntimeError(f"El job de Airbyte {job_id} terminó como {status}")
            time.sleep(poll_seconds)
    raise TimeoutError(f"El job de Airbyte {job_id} no terminó en {timeout_minutes} minutos")


@task(name="dbt build", retries=1, retry_delay_seconds=30)
def dbt_build(select: str | None = None) -> None:
    """Corre dbt build (modelos + tests en orden del DAG). Un nodo fallido hace fallar la task."""
    logger = get_run_logger()
    settings = PrefectDbtSettings(project_dir=DBT_PROJECT_DIR, profiles_dir=DBT_PROFILES_DIR)
    runner = PrefectDbtRunner(settings=settings, raise_on_failure=True)
    runner.invoke(["deps"])
    command = ["build"] + (["--select", select] if select else [])
    logger.info(f"Ejecutando: dbt {' '.join(command)}")
    runner.invoke(command)


@task(name="Validar marts")
def validate_marts() -> dict:
    """Contrasta los marts con las tablas raw de las dos fuentes: ninguna orden se pierde y
    todas las fechas de órdenes tienen su día en el calendario de feriados."""
    logger = get_run_logger()
    # dbt-duckdb ya tiene abierta en este proceso una conexión a md:airbyte_curso con
    # otra configuración; por eso se abre una base en memoria y se adjunta MotherDuck.
    con = duckdb.connect()
    con.sql("attach 'md:airbyte_curso' as dwh (read_only)")
    raw_orders, raw_revenue = con.sql("select count(*), sum(price_usd) from dwh.main.orders").fetchall()[0]
    obt_orders, obt_revenue, margin = con.sql(
        "select count(*), sum(price_usd), sum(margin_usd) from dwh.main_marts.obt_orders_enriched"
    ).fetchall()[0]
    daily_revenue = con.sql("select sum(revenue_usd) from dwh.main_marts.fct_daily_sales").fetchall()[0][0]
    raw_holidays = con.sql("select count(*) from dwh.main.public_holidays").fetchall()[0][0]
    stg_holidays = con.sql("select count(*) from dwh.main_staging.stg_nager__public_holidays").fetchall()[0][0]
    uncovered = con.sql(
        "select count(*) from dwh.main_marts.obt_orders_enriched as o "
        "anti join dwh.main_intermediate.int_nager__holiday_calendar as c on c.date = o.order_date"
    ).fetchall()[0][0]
    black_friday = con.sql(
        "select coalesce(sum(price_usd), 0) from dwh.main_marts.obt_orders_enriched where retail_event = 'Black Friday'"
    ).fetchall()[0][0]
    con.close()

    checks = {
        "órdenes raw = OBT": raw_orders == obt_orders,
        "ingreso raw = OBT": round(float(raw_revenue), 2) == round(float(obt_revenue), 2),
        "ingreso OBT = ventas diarias": round(float(obt_revenue), 2) == round(float(daily_revenue), 2),
        "feriados raw = staging": raw_holidays == stg_holidays and raw_holidays > 0,
        "calendario cubre todas las órdenes": uncovered == 0,
    }
    for name, ok in checks.items():
        logger.info(f"{'OK  ' if ok else 'FALLA'} {name}")
    if not all(checks.values()):
        raise ValueError(f"Validación fallida: {checks}")

    kpis = {
        "orders": obt_orders,
        "revenue_usd": round(float(obt_revenue), 2),
        "margin_usd": round(float(margin), 2),
        "aov_usd": round(float(obt_revenue) / obt_orders, 2),
        "holiday_records": raw_holidays,
        "black_friday_revenue_usd": round(float(black_friday), 2),
    }
    logger.info(f"KPIs: {kpis}")
    return kpis


@task(name="Metabase · refrescar metadata", retries=1, retry_delay_seconds=30)
def refresh_metabase() -> None:
    """Pide a Metabase que vuelva a leer el schema de MotherDuck (tablas o columnas nuevas)."""
    logger = get_run_logger()
    if not METABASE_URL:
        logger.info("METABASE_URL no está definido; se omite el paso de Metabase")
        return
    with httpx.Client(base_url=METABASE_URL, timeout=60) as client:
        session = client.post(
            "/api/session",
            json={"username": os.environ["METABASE_ADMIN_EMAIL"], "password": os.environ["METABASE_ADMIN_PASSWORD"]},
        )
        session.raise_for_status()
        headers = {"X-Metabase-Session": session.json()["id"]}
        database_id = os.environ["METABASE_DATABASE_ID"]
        client.post(f"/api/database/{database_id}/sync_schema", headers=headers).raise_for_status()
        logger.info(f"Metabase: sync de schema solicitado para la base {database_id}")


@flow(name="Ecommerce ELT Pipeline", log_prints=True)
def ecommerce_pipeline(run_extract: bool = True, dbt_select: str | None = None, run_metabase: bool = True) -> dict:
    """MySQL + Nager.Date → Airbyte → MotherDuck → dbt build → validación → Metabase.

    Args:
        run_extract: si es False, se saltea Airbyte (útil al desarrollar modelos).
        dbt_select: selector de dbt, por ejemplo "+obt_orders_enriched". None = todo el proyecto.
        run_metabase: refrescar la metadata de Metabase al final.
    """
    syncs = None
    if run_extract:
        # Las dos extracciones son independientes: se lanzan juntas y dbt espera a ambas.
        futures = [
            sync_airbyte.submit(AIRBYTE_CONNECTION_ID, source_name="MySQL Maven Fuzzy Factory"),
            sync_airbyte.submit(AIRBYTE_HOLIDAYS_CONNECTION_ID, source_name="Nager.Date feriados EE.UU."),
        ]
        syncs = [future.result() for future in futures]
    dbt_build(select=dbt_select)
    kpis = validate_marts()
    if run_metabase:
        refresh_metabase()
    return {"status": "success", "syncs": syncs, "kpis": kpis}


@flow(name="dbt Only Pipeline", log_prints=True)
def dbt_only_pipeline(dbt_select: str | None = None) -> dict:
    """Solo dbt, sin repetir la extracción."""
    dbt_build(select=dbt_select)
    return {"status": "success", "kpis": validate_marts()}


if __name__ == "__main__":
    if "--serve" in sys.argv:
        ecommerce_pipeline.serve(
            name="ecommerce-daily",
            # Sin zona horaria el cron se interpreta en UTC (06:00 UTC = 03:00 en Asunción)
            schedules=[Cron("0 6 * * *", timezone="America/Asuncion")],
            parameters={"run_extract": True, "dbt_select": None, "run_metabase": True},
            tags=["ecommerce", "maven-fuzzy-factory", "nager-date"],
        )
    else:
        print(ecommerce_pipeline())
