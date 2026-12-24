"""
Configura Metabase por API, de forma idempotente (se puede correr varias veces):

1. Crea el usuario admin si Metabase está recién instalado.
2. Registra MotherDuck (md:airbyte_curso) con el driver DuckDB.
3. Crea la colección, las tarjetas y el dashboard
   "Maven Fuzzy Factory — Dashboard de Ecommerce" con tres filtros: Fecha, Canal y
   Tipo de día (calendario comercial de EE.UU., de la fuente Nager.Date).

Uso (desde la raíz del repo, con .venv):
    source .env
    python metabase/setup_dashboard.py --only-connection   # pasos 1 y 2
    python metabase/setup_dashboard.py                     # todo (requiere los marts de dbt)

Lee la configuración de .env y no imprime secretos.
"""

from __future__ import annotations

import os
import sys
import time
import uuid
from pathlib import Path

import httpx
from dotenv import load_dotenv

REPO_DIR = Path(__file__).resolve().parent.parent
load_dotenv(REPO_DIR / ".env")

URL = os.getenv("METABASE_URL", "http://localhost:3000")
EMAIL = os.environ["METABASE_ADMIN_EMAIL"]
PASSWORD = os.environ["METABASE_ADMIN_PASSWORD"]
DB_NAME = "Maven Fuzzy Factory DWH"
COLLECTION = "Maven Fuzzy Factory"
DASHBOARD = "Maven Fuzzy Factory — Dashboard de Ecommerce"
OBT = "main_marts.obt_orders_enriched"
CHANNELS = "main_marts.fct_channel_performance"
DAILY = "main_marts.fct_daily_sales"

client = httpx.Client(base_url=URL, timeout=120)


# ── Sesión y base de datos ──────────────────────────────────────────────────


def login() -> None:
    props = client.get("/api/session/properties").json()
    if props.get("setup-token") and not props.get("has-user-setup"):
        client.post(
            "/api/setup",
            json={
                "token": props["setup-token"],
                "user": {"email": EMAIL, "password": PASSWORD, "first_name": "Admin", "last_name": "Pipeline"},
                "prefs": {"site_name": "Maven Fuzzy Factory", "site_locale": "es", "allow_tracking": False},
            },
        ).raise_for_status()
        print("Admin de Metabase creado")
    session = client.post("/api/session", json={"username": EMAIL, "password": PASSWORD})
    session.raise_for_status()
    client.headers["X-Metabase-Session"] = session.json()["id"]


def ensure_database() -> int:
    for db in client.get("/api/database").json()["data"]:
        if db["name"] == DB_NAME:
            return db["id"]
    created = client.post(
        "/api/database",
        json={
            "engine": "duckdb",
            "name": DB_NAME,
            "details": {
                "database_file": "md:airbyte_curso",
                # Los campos secretos del driver se envían como <nombre>-value. Con
                # "motherduck_token" a secas el token no llega y MotherDuck intenta
                # un login interactivo en el navegador.
                "motherduck_token-value": os.environ["MOTHERDUCK_TOKEN"],
                "old_implicit_casting": True,
                "read_only": False,
            },
            "is_full_sync": True,
        },
    )
    created.raise_for_status()
    print(f"Base '{DB_NAME}' registrada en Metabase")
    return created.json()["id"]


def sync_and_wait(db_id: int, needed: dict[str, list[str]], timeout: int = 600) -> dict[str, dict]:
    """Pide un sync de schema y espera a que aparezcan las tablas y columnas necesarias."""
    client.post(f"/api/database/{db_id}/sync_schema").raise_for_status()
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        meta = client.get(f"/api/database/{db_id}/metadata", params={"include_hidden": "true"}).json()
        tables = {f"{t['schema']}.{t['name']}": t for t in meta["tables"]}
        if all(
            n in tables and set(cols) <= {f["name"] for f in tables[n]["fields"]}
            for n, cols in needed.items()
        ):
            return tables
        time.sleep(5)
    raise TimeoutError(f"Metabase no vio las tablas y columnas {needed} después del sync")


def field_id(tables: dict, table: str, column: str) -> int:
    return next(f["id"] for f in tables[table]["fields"] if f["name"] == column)


# ── Tarjetas ────────────────────────────────────────────────────────────────


def dimension_tag(name: str, label: str, fid: int, widget: str) -> dict:
    return {
        "id": str(uuid.uuid5(uuid.NAMESPACE_URL, f"mff/{name}/{fid}")),
        "name": name,
        "display-name": label,
        "type": "dimension",
        "dimension": ["field", fid, None],
        "widget-type": widget,
    }


TITLES = {
    "ordenes": "Órdenes", "ingresos_brutos_usd": "Ingresos brutos", "margen_usd": "Margen",
    "ticket_promedio_usd": "Ticket promedio", "mes": "Mes", "ingresos_usd": "Ingresos",
    "dispositivo": "Dispositivo", "conversion_pct": "Conversión", "producto": "Producto",
    "dia": "Día", "canal": "Canal", "fuente": "Fuente", "campania": "Campaña",
    "sesiones": "Sesiones", "ingreso_por_sesion_usd": "Ingreso por sesión",
    "evento": "Feriado o evento", "efecto_pct": "Efecto vs. línea base",
    "linea_base_usd": "Línea base (días normales)",
}


def columns(usd: tuple = (), pct: tuple = (), decimals: int | None = None) -> dict:
    """column_settings de Metabase: títulos en español, USD y porcentajes."""
    settings = {}
    for name, title in TITLES.items():
        cfg = {"column_title": title}
        if name in usd:
            cfg |= {"number_style": "currency", "currency": "USD", "currency_style": "symbol"}
        if name in pct:
            cfg |= {"suffix": " %"}
        if decimals is not None and (name in usd or name in pct):
            cfg["decimals"] = decimals
        settings[f'["name","{name}"]'] = cfg
    return settings


def card_specs(tables: dict) -> list[dict]:
    fecha_obt = dimension_tag("fecha", "Fecha", field_id(tables, OBT, "order_date"), "date/all-options")
    canal_obt = dimension_tag("canal", "Canal", field_id(tables, OBT, "channel_group"), "string/=")
    fecha_ch = dimension_tag("fecha", "Fecha", field_id(tables, CHANNELS, "session_month"), "date/all-options")
    canal_ch = dimension_tag("canal", "Canal", field_id(tables, CHANNELS, "channel_group"), "string/=")
    tipo_obt = dimension_tag("tipo", "Tipo de día", field_id(tables, OBT, "day_type"), "string/=")
    fecha_day = dimension_tag("fecha", "Fecha", field_id(tables, DAILY, "date"), "date/all-options")
    tipo_day = dimension_tag("tipo", "Tipo de día", field_id(tables, DAILY, "day_type"), "string/=")
    obt_tags = {"fecha": fecha_obt, "canal": canal_obt, "tipo": tipo_obt}
    ch_tags = {"fecha": fecha_ch, "canal": canal_ch}
    day_tags = {"fecha": fecha_day, "tipo": tipo_day}
    where = "where {{fecha}} and {{canal}} and {{tipo}}"
    where_ch = "where {{fecha}} and {{canal}}"

    return [
        {
            "key": "orders", "name": "Órdenes", "display": "scalar", "tags": obt_tags,
            "sql": f"select count(*) as ordenes\nfrom {OBT}\n{where}",
            "settings": {"scalar.field": "ordenes", "column_settings": columns()},
        },
        {
            "key": "revenue", "name": "Ingresos brutos", "display": "scalar", "tags": obt_tags,
            "sql": f"select sum(price_usd) as ingresos_brutos_usd\nfrom {OBT}\n{where}",
            "settings": {"column_settings": columns(usd=("ingresos_brutos_usd",), decimals=0)},
        },
        {
            "key": "margin", "name": "Margen antes de reembolsos", "display": "scalar", "tags": obt_tags,
            "sql": f"select sum(margin_usd) as margen_usd\nfrom {OBT}\n{where}",
            "settings": {"column_settings": columns(usd=("margen_usd",), decimals=0)},
        },
        {
            "key": "aov", "name": "Ticket promedio", "display": "scalar", "tags": obt_tags,
            "sql": f"select round(sum(price_usd) / count(*), 2) as ticket_promedio_usd\nfrom {OBT}\n{where}",
            "settings": {"column_settings": columns(usd=("ticket_promedio_usd",), decimals=2)},
        },
        {
            "key": "monthly", "name": "Ingresos y margen por mes", "display": "line", "tags": obt_tags,
            "sql": (
                "select order_month as mes,\n       sum(price_usd) as ingresos_usd,\n       sum(margin_usd) as margen_usd\n"
                f"from {OBT}\n{where}\ngroup by 1\norder by 1"
            ),
            "settings": {
                "graph.dimensions": ["mes"], "graph.metrics": ["ingresos_usd", "margen_usd"],
                "graph.x_axis.title_text": "Mes de la orden", "graph.y_axis.title_text": "USD",
                "series_settings": {
                    "ingresos_usd": {"title": "Ingresos", "line.missing": "zero"},
                    "margen_usd": {"title": "Margen", "line.missing": "zero"},
                },
                "column_settings": columns(usd=("ingresos_usd", "margen_usd"), decimals=0),
            },
        },
        {
            "key": "device", "name": "Conversión por dispositivo", "display": "bar", "tags": ch_tags,
            "sql": (
                "-- Conversión = sesiones con al menos una orden / sesiones (no se promedian tasas)\n"
                "select device_type as dispositivo,\n"
                "       round(100.0 * sum(sessions_with_order) / nullif(sum(sessions), 0), 2) as conversion_pct\n"
                f"from {CHANNELS}\n{where_ch}\ngroup by 1\norder by 2 desc"
            ),
            "settings": {
                "graph.dimensions": ["dispositivo"], "graph.metrics": ["conversion_pct"],
                "graph.x_axis.title_text": "Dispositivo", "graph.y_axis.title_text": "Conversión (%)",
                "graph.show_values": True, "column_settings": columns(pct=("conversion_pct",)),
            },
        },
        {
            "key": "products", "name": "Ingresos por producto principal", "display": "row", "tags": obt_tags,
            "sql": (
                "select primary_product_name as producto,\n       sum(price_usd) as ingresos_usd\n"
                f"from {OBT}\n{where}\ngroup by 1\norder by 2 desc"
            ),
            "settings": {
                "graph.dimensions": ["producto"], "graph.metrics": ["ingresos_usd"], "graph.show_values": True,
                "graph.x_axis.title_text": "Producto principal de la orden", "graph.y_axis.title_text": "USD",
                "column_settings": columns(usd=("ingresos_usd",), decimals=0),
            },
        },
        {
            "key": "daily", "name": "Ventas diarias", "display": "line", "tags": obt_tags,
            "description": "Sin filtros de fecha ni de tipo de día muestra los últimos 30 días del "
            "dataset; con alguno de ellos, todos los días que lo cumplen. Respeta también el filtro Canal.",
            "sql": (
                "select order_date as dia,\n       sum(price_usd) as ingresos_usd,\n       count(*) as ordenes\n"
                f"from {OBT}\n{where}\n"
                f"  and (order_date > (select max(order_date) - 30 from {OBT})\n"
                "       [[or {{fecha}}]] [[or {{tipo}}]])\ngroup by 1\norder by 1"
            ),
            "settings": {
                "graph.dimensions": ["dia"], "graph.metrics": ["ingresos_usd"],
                "graph.x_axis.title_text": "Día", "graph.y_axis.title_text": "USD",
                "series_settings": {"ingresos_usd": {"title": "Ingresos", "line.missing": "interpolate"}},
                "column_settings": columns(usd=("ingresos_usd",), decimals=0),
            },
        },
        {
            "key": "holiday_lift", "name": "Efecto de feriados y eventos en las ventas", "display": "row",
            "tags": day_tags,
            "description": "Ingresos del día frente a su línea base: días normales del mismo día de la "
            "semana, de 1 a 4 semanas antes y después. Se suma antes de dividir.",
            "sql": (
                "-- Efecto = ingresos / línea base - 1, sumando antes de dividir (no se promedian tasas)\n"
                "select coalesce(retail_event, us_holiday_name) as evento,\n"
                "       round(100.0 * (sum(revenue_usd) / nullif(sum(baseline_revenue_usd), 0) - 1), 1) as efecto_pct\n"
                f"from {DAILY}\n"
                "where (retail_event is not null or is_us_federal_holiday)\n"
                "  and sessions > 0 and baseline_revenue_usd > 0\n"
                "  and {{fecha}} and {{tipo}}\n"
                "group by 1\norder by 2 desc"
            ),
            "settings": {
                "graph.dimensions": ["evento"], "graph.metrics": ["efecto_pct"], "graph.show_values": True,
                "graph.x_axis.title_text": "Feriado o evento", "graph.y_axis.title_text": "Efecto en ingresos (%)",
                "series_settings": {"efecto_pct": {"title": "Efecto vs. línea base"}},
                "column_settings": columns(pct=("efecto_pct",), decimals=0),
            },
        },
        {
            "key": "retail_events", "name": "Black Friday y Cyber Monday por año", "display": "bar",
            "tags": day_tags,
            "description": "Ingresos de cada Black Friday y Cyber Monday frente a su línea base.",
            "sql": (
                "select cast(year(date) as varchar) || ' · ' || retail_event as evento,\n"
                "       sum(revenue_usd) as ingresos_usd,\n"
                "       sum(baseline_revenue_usd) as linea_base_usd\n"
                f"from {DAILY}\n"
                "where retail_event is not null and {{fecha}} and {{tipo}}\n"
                "group by date, retail_event\norder by date"
            ),
            "settings": {
                "graph.dimensions": ["evento"], "graph.metrics": ["ingresos_usd", "linea_base_usd"],
                "graph.show_values": True,
                "graph.x_axis.title_text": "Año y evento", "graph.y_axis.title_text": "USD",
                "series_settings": {
                    "ingresos_usd": {"title": "Ingresos del día", "color": "#509EE3"},
                    "linea_base_usd": {"title": "Línea base (días normales)", "color": "#C7CFD4"},
                },
                "column_settings": columns(usd=("ingresos_usd", "linea_base_usd"), decimals=0),
            },
        },
        {
            "key": "channels", "name": "Performance por canal y campaña", "display": "table", "tags": ch_tags,
            "sql": (
                "-- Conversión = sesiones con al menos una orden / sesiones (no se promedian tasas)\n"
                "select channel_group as canal,\n       utm_source as fuente,\n       utm_campaign as campania,\n"
                "       sum(sessions) as sesiones,\n       sum(orders) as ordenes,\n"
                "       round(100.0 * sum(sessions_with_order) / nullif(sum(sessions), 0), 2) as conversion_pct,\n"
                "       sum(revenue_usd) as ingresos_usd,\n"
                "       round(sum(revenue_usd) / nullif(sum(sessions), 0), 2) as ingreso_por_sesion_usd\n"
                f"from {CHANNELS}\n{where_ch}\ngroup by 1, 2, 3\norder by ingresos_usd desc"
            ),
            "settings": {
                "column_settings": columns(usd=("ingresos_usd", "ingreso_por_sesion_usd"), pct=("conversion_pct",), decimals=2),
            },
        },
    ]


def ensure_collection() -> int:
    for c in client.get("/api/collection").json():
        if c.get("name") == COLLECTION and not c.get("archived"):
            return c["id"]
    return client.post("/api/collection", json={"name": COLLECTION, "description": "Pipeline ELT del curso"}).json()["id"]


def upsert_card(spec: dict, db_id: int, collection_id: int) -> int:
    body = {
        "name": spec["name"],
        "description": spec.get("description"),
        "display": spec["display"],
        "collection_id": collection_id,
        "visualization_settings": spec["settings"],
        "dataset_query": {
            "type": "native",
            "database": db_id,
            "native": {"query": spec["sql"], "template-tags": spec["tags"]},
        },
    }
    existing = client.get(f"/api/collection/{collection_id}/items", params={"models": "card"}).json()["data"]
    match = next((c for c in existing if c["name"] == spec["name"]), None)
    if match:
        client.put(f"/api/card/{match['id']}", json=body).raise_for_status()
        return match["id"]
    created = client.post("/api/card", json=body)
    created.raise_for_status()
    return created.json()["id"]


# ── Dashboard ───────────────────────────────────────────────────────────────

# Grilla de 24 columnas: KPIs arriba, tendencia y detalle abajo.
LAYOUT = {
    "orders":   dict(row=0, col=0, size_x=6, size_y=3),
    "revenue":  dict(row=0, col=6, size_x=6, size_y=3),
    "margin":   dict(row=0, col=12, size_x=6, size_y=3),
    "aov":      dict(row=0, col=18, size_x=6, size_y=3),
    "monthly":  dict(row=3, col=0, size_x=16, size_y=7),
    "device":   dict(row=3, col=16, size_x=8, size_y=7),
    "products": dict(row=10, col=0, size_x=12, size_y=7),
    "daily":    dict(row=10, col=12, size_x=12, size_y=7),
    "holiday_lift":  dict(row=17, col=0, size_x=12, size_y=8),
    "retail_events": dict(row=17, col=12, size_x=12, size_y=8),
    "channels": dict(row=25, col=0, size_x=24, size_y=9),
}
PARAMETERS = [
    {"id": "fecha", "name": "Fecha", "slug": "fecha", "type": "date/all-options", "sectionId": "date"},
    {"id": "canal", "name": "Canal", "slug": "canal", "type": "string/=", "sectionId": "string"},
    {"id": "tipo", "name": "Tipo de día", "slug": "tipo_de_dia", "type": "string/=", "sectionId": "string"},
]


def upsert_dashboard(cards: dict[str, tuple[int, dict]], collection_id: int) -> int:
    existing = client.get(f"/api/collection/{collection_id}/items", params={"models": "dashboard"}).json()["data"]
    match = next((d for d in existing if d["name"] == DASHBOARD), None)
    dash_id = match["id"] if match else client.post(
        "/api/dashboard",
        json={
            "name": DASHBOARD,
            "collection_id": collection_id,
        },
    ).json()["id"]
    client.put(
        f"/api/dashboard/{dash_id}",
        json={
            "description": "KPIs, tendencia, productos, efecto de feriados y canales de Maven Fuzzy "
            "Factory. Fecha: fecha de la orden (mes de la sesión en las tarjetas de canal). Tipo de "
            "día: calendario comercial de EE.UU. de Nager.Date (no aplica a las tarjetas de canal).",
        },
    ).raise_for_status()

    dashcards = []
    for i, (key, (card_id, spec)) in enumerate(cards.items(), start=1):
        mappings = [
            {"parameter_id": p, "card_id": card_id, "target": ["dimension", ["template-tag", p]]}
            for p in ("fecha", "canal", "tipo")
            if p in spec["tags"]
        ]
        dashcards.append({"id": -i, "card_id": card_id, "parameter_mappings": mappings, **LAYOUT[key]})
    client.put(f"/api/dashboard/{dash_id}", json={"parameters": PARAMETERS, "dashcards": dashcards}).raise_for_status()
    return dash_id


def main() -> None:
    login()
    db_id = ensure_database()
    print(f"METABASE_DATABASE_ID={db_id}")
    if "--only-connection" in sys.argv:
        return
    tables = sync_and_wait(
        db_id,
        {OBT: ["order_date", "channel_group", "day_type"], CHANNELS: ["session_month", "channel_group"],
         DAILY: ["date", "day_type", "baseline_revenue_usd"]},
    )
    collection_id = ensure_collection()
    cards = {}
    for spec in card_specs(tables):
        cards[spec["key"]] = (upsert_card(spec, db_id, collection_id), spec)
        print(f"Tarjeta '{spec['name']}' → id {cards[spec['key']][0]}")
    wanted = {card_id for card_id, _ in cards.values()}
    for item in client.get(f"/api/collection/{collection_id}/items", params={"models": "card"}).json()["data"]:
        if item["id"] not in wanted:
            client.put(f"/api/card/{item['id']}", json={"archived": True}).raise_for_status()
            print(f"Tarjeta vieja '{item['name']}' archivada")
    dash_id = upsert_dashboard(cards, collection_id)
    print(f"Dashboard → {URL}/dashboard/{dash_id}")


if __name__ == "__main__":
    main()
