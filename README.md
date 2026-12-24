# dataintc26g1_t5 · Pipeline ELT con Airbyte, dbt, Prefect y Metabase

Tareas de las clases 5, 6 y 7 y proyecto final de **Introducción a la Integración de Datos** (MIA 03, FP-UNA).

Proyecto dbt que transforma, en tres capas, los datos que Airbyte cargó en MotherDuck. Desde la clase 7 incluye un pipeline completo sobre el ecommerce Maven Fuzzy Factory, orquestado con Prefect. El proyecto final le suma una segunda fuente, los feriados de EE.UU. de la API Nager.Date, para medir el efecto de feriados, Black Friday y Cyber Monday en las ventas:

```
APIs (PokeAPI, SWAPI) ────────┐
MySQL (Maven Fuzzy Factory) ──┼→ Airbyte → MotherDuck → dbt → Metabase
API Nager.Date (feriados) ────┘     └──────── Prefect ────────┘
```

## Fuentes

Definidas en [`models/staging/_sources.yml`](models/staging/_sources.yml).

| Source dbt | Base de MotherDuck | Tabla cruda | Filas | Contenido |
|---|---|---|---|---|
| `pokeapi` | `airbyte_curso` | `main.pokemon` | 1 | charizard; tipos, habilidades y estadísticas como JSON |
| `swapi` | `starwars` | `main.people` | 10 | personajes; todo como texto, relaciones como URLs |
| `swapi` | `starwars` | `main.starships` | 10 | naves; números como texto (`1,600`, `30-165`, `unknown`) |
| `maven_fuzzy_factory` | `airbyte_curso` | `main.website_sessions`, `website_pageviews`, `orders`, `order_items`, `order_item_refunds`, `products` | 1.735.068 | ecommerce replicado desde MySQL |
| `nager_date` | `airbyte_curso` | `main.public_holidays` | 64 | feriados de EE.UU. de 2012 a 2015, de la API Nager.Date, con un conector propio de Airbyte |

## Modelos

| Capa | Materialización | Schema | Modelos |
|---|---|---|---|
| **staging** | view | `main_staging` | `stg_pokeapi__pokemon`, `stg_swapi__people`, `stg_swapi__starships` · ecommerce: `stg_maven__sessions`, `stg_maven__pageviews`, `stg_maven__orders`, `stg_maven__order_items`, `stg_maven__refunds`, `stg_maven__products` · feriados: `stg_nager__public_holidays` |
| **intermediate** | view | `main_intermediate` | `int_swapi__starship_pilots`, `int_pokeapi__pokemon_types`, `int_pokeapi__pokemon_abilities`, `int_pokeapi__pokemon_stats` · ecommerce: `int_maven__order_refunds`, `int_maven__session_landing_pages` · feriados: `int_nager__holiday_calendar` |
| **marts** | table | `main_marts` | Estrella SWAPI: `fct_starships` (incremental), `dim_starship`, `dim_character`, `bridge_starship_pilot`, `dim_date` · OBTs: `obt_starships`, `obt_pokemon` · ecommerce: `obt_orders_enriched`, `fct_daily_sales`, `fct_channel_performance`, `fct_product_performance` |

Los modelos se crean en la base `airbyte_curso`. Los schemas siguen la regla por defecto de dbt, `<schema del target>_<schema del modelo>`: `main` + `staging` da `main_staging`.

### Decisiones de diseño

- **Staging limpia una sola fuente.** Saca los ids de las URLs de SWAPI y convierte texto a número (`1,600` → 1600, `1000km` → 1000, `30-165` → 165, `unknown` y `n/a` → NULL) con las macros de [`macros/swapi_parsing.sql`](macros/swapi_parsing.sql).
- **Intermediate desanida el JSON.** Los arrays de PokeAPI pasan a una fila por elemento. Los pilotos de SWAPI se arman uniendo lo que declaran ambos lados de la relación (`starships.pilots` y `people.starships`).
- **Miembros inferidos.** La sync de SWAPI trajo solo la primera página de cada endpoint, así que hay pilotos y naves referenciados pero no cargados. Entran a `dim_character` y `dim_starship` con solo el id e `is_inferred = true`, y se completan cuando la sync traiga las demás páginas.
- **Enfoque híbrido.** La estrella es la base y las OBTs la capa de consumo: `obt_starships` se construye sobre `fct_starships`, `dim_starship` y el puente. Los pilotos (relación muchos a muchos sin tope) solo se consultan bien en la estrella. En PokeAPI los arrays tienen tope (2 tipos, 3 habilidades, 6 estadísticas), así que `obt_pokemon` los pivotea sin perder datos.
- **`fct_starships` es un snapshot periódico incremental.** Airbyte sobreescribe la tabla cruda en cada sync (Full Refresh · Overwrite). El modelo guarda una foto por nave y día, y si se corre dos veces el mismo día reemplaza la foto de ese día.
- **Proyecto final: una OBT unida a un calendario diario.** La API trae una fila por feriado y alcance (64 filas en 52 fechas). `int_nager__holiday_calendar` la lleva a una fila por día (1.461 días de 2012 a 2015) y calcula Black Friday (Thanksgiving + 1) y Cyber Monday (Thanksgiving + 4), que la API no trae. Recién entonces se une por fecha a `obt_orders_enriched` (31 columnas) y a `fct_daily_sales`, así el join no puede duplicar órdenes. `fct_daily_sales` calcula además una línea base por día: el promedio de los días normales del mismo día de la semana, de 1 a 4 semanas antes y después.

Las queries analíticas de la Tarea 4 están en [`analyses/`](analyses/) y usan `ref()`.

## Calidad de datos

`dbt build` corre **173 tests** y todos pasan:

| Tipo | Cantidad | Ejemplos |
|---|---|---|
| Genéricos de dbt | 124 | `unique` y `not_null` en todas las claves, `relationships` de hechos y puentes hacia sus dimensiones y de órdenes → sesiones → productos, `accepted_values` en `gender`, `power_tier`, `device_type`, `channel_group` y `retail_event` |
| `dbt_utils` | 7 | `unique_combination_of_columns` en el grano de `fct_starships`, `fct_channel_performance`, el puente y los modelos intermediate |
| `dbt_expectations` | 35 | ver abajo |
| Singulares | 7 | en [`tests/`](tests/) |

**Tests de [dbt-expectations](https://hub.getdbt.com/metaplane/dbt_expectations/latest/)** (11 tipos):

| Test | Dónde | Qué protege |
|---|---|---|
| `expect_column_values_to_match_regex` | `url` de los sources de SWAPI; `date` de los feriados crudos | El formato de URL del que staging extrae los ids; fechas `AAAA-MM-DD` antes del cast |
| `expect_table_row_count_to_be_between` | staging de SWAPI y PokeAPI, `stg_maven__sessions` y los feriados crudos (40 a 120) | Que una sync fallida no deje tablas vacías |
| `expect_column_values_to_be_between` | alturas, pesos, costos, `hyperdrive_rating`, `base_stat`, `day_of_week`; precios, margen, reembolsos, ingreso neto y línea base de Maven | Rangos válidos después de convertir texto a número; montos no negativos |
| `expect_column_values_to_be_in_set` | `slot` de tipos (1–2) y habilidades (1–3); `countrycode` de los feriados (`US`); `day_type` en el calendario, la OBT y `fct_daily_sales` | El tope de los arrays que la OBT pivotea; que la API devuelva el país pedido; los 5 tipos de día que usa el filtro del dashboard |
| `expect_table_row_count_to_equal_other_table` | `obt_orders_enriched` contra `stg_maven__orders` | Que el join con el calendario no duplique ni pierda órdenes |
| `expect_column_distinct_values_to_contain_set` | `holiday_name` de `stg_nager__public_holidays` | Que estén Thanksgiving, Christmas, Independence y Memorial Day, de los que depende el calendario |
| `expect_column_distinct_values_to_equal_set` | `stat_name` | Que existan exactamente las 6 estadísticas que pivotea `obt_pokemon` |
| `expect_column_values_to_not_be_null` + `row_condition` | `starship_name` y `character_name` | Nombres obligatorios, salvo en miembros inferidos |
| `expect_table_column_count_to_equal` | `obt_starships` (19) y `obt_pokemon` (21) | El diseño de columnas de la Tarea 4 |
| `expect_column_values_to_have_consistent_casing` | `starship_class` | La normalización a minúsculas |
| `expect_column_pair_values_A_to_be_greater_than_B` | `stg_maven__order_items` | Que cada ítem se venda por encima de su costo |

**Tests singulares:**

| Test | Regla |
|---|---|
| `assert_starship_pilot_links_are_reciprocal` | Si nave y piloto están cargados, el vínculo aparece en `starships.pilots` y en `people.starships` |
| `assert_obt_starships_pilot_names_within_pilot_count` | `pilot_names` nunca nombra más pilotos que `pilot_count` (detecta duplicados del join con el puente) |
| `assert_obt_pokemon_total_base_stats_is_sum` | `total_base_stats` es la suma de las 6 columnas pivoteadas |
| `assert_fct_starships_has_snapshot_for_every_starship` | La carga incremental no pierde naves |
| `assert_maven_daily_revenue_matches_orders` | Ingresos y reembolsos de `fct_daily_sales` cuadran con staging (hay reembolsos después de la última sesión) |
| `assert_maven_refund_not_above_item_price` | Ningún reembolso supera el precio del ítem |
| `assert_holiday_calendar_has_us_retail_events` | Cada año del calendario tiene 10 u 11 feriados federales, un Black Friday en viernes, un Cyber Monday en lunes y una temporada navideña de 26 a 32 días |

## Documentación

Los 28 modelos y todas sus columnas están documentados en los `.yml` de cada capa. Las definiciones que se repiten (claves, linaje de Airbyte, medidas de SWAPI) viven una sola vez en [`models/_docs.md`](models/_docs.md) como bloques `{% docs %}`. Los tests singulares también tienen descripción en [`tests/_singular_tests.yml`](tests/_singular_tests.yml).

![Documentación de obt_starships](docs/docs_obt_starships.png)

![Documentación de obt_orders_enriched](docs/docs_obt_orders_enriched.png)

## DAG

Generado con `dbt docs generate` y `dbt docs serve`. Muestra las 10 fuentes, los 28 modelos, los 2 análisis y los 7 tests singulares, que dependen de los modelos que validan. La rama de SWAPI va arriba; abajo se cruzan las de Maven Fuzzy Factory, PokeAPI y Nager.Date. La de Nager.Date (`nager_date.public_holidays` → `stg_nager__public_holidays` → `int_nager__holiday_calendar`) entra en `obt_orders_enriched` y `fct_daily_sales`:

![DAG del proyecto](docs/dag.png)

## Cómo correrlo

Requisitos: Python 3.10 o superior y una cuenta de MotherDuck con las bases `airbyte_curso` y `starwars` cargadas por Airbyte.

```bash
# 1. Entorno
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# 2. Credenciales: copiar .env.example a .env y completar el token
cp .env.example .env
source .env

# 3. Ejecutar
dbt deps     # instala dbt_utils y dbt_expectations
dbt debug    # valida perfil y conexión
dbt build    # construye los modelos y corre los tests en orden del DAG

# 4. Documentación y linaje
dbt docs generate
dbt docs serve
```

`profiles.yml` está en la raíz del repo y no tiene secretos: lee el token de la variable de entorno `MOTHERDUCK_TOKEN`. El archivo `.env` está en `.gitignore`.

## Pipeline completo (Clase 7 y proyecto final)

| Paso | Herramienta | Archivo |
|---|---|---|
| Fuente 1: OLTP | MySQL 8.4 en Docker, con el dataset y el usuario `airbyte_readonly` | [`mysql/setup_mysql.sh`](mysql/setup_mysql.sh) |
| Fuente 2: API REST | Nager.Date, feriados públicos de EE.UU. de 2012 a 2015, sin autenticación | [`airbyte/nager_date_manifest.yaml`](airbyte/nager_date_manifest.yaml) |
| Extracción y carga | Airbyte: connection MySQL → MotherDuck (6 streams) y connection Nager.Date → MotherDuck (1 stream, conector propio del Connector Builder), ambas Full refresh · Overwrite | configuradas en la UI; sus ids van en `AIRBYTE_CONNECTION_ID` y `AIRBYTE_HOLIDAYS_CONNECTION_ID` |
| Transformación | dbt: modelos `maven` y `nager` en `main_staging`, `main_intermediate` y `main_marts` | [`models/*/maven/`](models/marts/maven/), [`models/*/nager/`](models/intermediate/nager/) |
| Orquestación | Prefect 3: las dos syncs de Airbyte en paralelo → `dbt build` → validación de marts → refresco de Metabase | [`orchestration/ecommerce_pipeline.py`](orchestration/ecommerce_pipeline.py) |
| Visualización | Metabase 0.65.10 + driver DuckDB: dashboard con 11 tarjetas y filtros Fecha, Canal y Tipo de día | [`metabase/run_metabase.sh`](metabase/run_metabase.sh), [`metabase/setup_dashboard.py`](metabase/setup_dashboard.py) |

Todas las credenciales salen de `.env` (ver [`.env.example`](.env.example)). Con Airbyte (`abctl`) corriendo:

```bash
source .env

# 1. MySQL local con el dataset (descarga los CSV la primera vez)
bash mysql/setup_mysql.sh

# 2. Fuente Nager.Date: en Airbyte, Builder → Import YAML con airbyte/nager_date_manifest.yaml,
#    publicar el conector, crear la source (country_code=US, years=2012..2015) y su connection
#    a MotherDuck. Guardar el id de la connection en AIRBYTE_HOLIDAYS_CONNECTION_ID.

# 3. Metabase (Java 21) y su conexión a MotherDuck; imprime METABASE_DATABASE_ID
bash metabase/run_metabase.sh &
python metabase/setup_dashboard.py --only-connection

# 4. Prefect: servidor y pipeline
prefect server start &
python orchestration/ecommerce_pipeline.py            # una corrida
python orchestration/ecommerce_pipeline.py --serve    # deployment ecommerce-daily, 06:00 todos los días

# 5. Tarjetas y dashboard sobre los marts construidos
python metabase/setup_dashboard.py
```

UIs locales: Airbyte en http://localhost:8000, Prefect en http://127.0.0.1:4200 y Metabase en http://localhost:3000.

### Evidencias del proyecto final (19/12/2026)

**Airbyte.** Las connections de MySQL y de Nager.Date, sanas. La de Nager.Date usa el conector propio (etiqueta CUSTOM) y carga 64 feriados por sync:

![Airbyte: connections](docs/proyecto_final/airbyte_connections.png)

![Airbyte: timeline de la connection de Nager.Date](docs/proyecto_final/airbyte_holidays_timeline.png)

**dbt.** Linaje de los marts del ecommerce con las dos fuentes. La rama de Nager.Date pasa por staging y por el calendario, y entra en `obt_orders_enriched` y `fct_daily_sales`:

![dbt: linaje con las dos fuentes](docs/proyecto_final/dbt_lineage.png)

**Prefect.** La corrida `elusive-silkworm` terminó en Completed en 9 min 59 s, con 206 task runs. Las dos syncs arrancan juntas (Nager.Date 60 s, MySQL 8 min 31 s), después `dbt build` (PASS=201), la validación (5 de 5 controles en OK) y el refresco de Metabase:

![Prefect: flow run con las dos syncs en paralelo](docs/proyecto_final/prefect_flow_run.png)

![Prefect: deployment con su schedule](docs/proyecto_final/prefect_deployment.png)

**Metabase.** Dashboard con 11 tarjetas y 3 filtros. Primero sin filtros y después con Tipo de día = Black Friday (784 órdenes y 46.560 USD en tres días). Las tarjetas de canal no responden a ese filtro porque `fct_channel_performance` es mensual:

![Metabase: dashboard sin filtros](docs/proyecto_final/metabase_dashboard.png)

![Metabase: dashboard filtrado por Black Friday](docs/proyecto_final/metabase_dashboard_black_friday.png)

### Evidencias de la Clase 7 (18/12/2026)

**Airbyte.** La connection MySQL → MotherDuck sincroniza los 6 streams. Las dos syncs (manual y desde Prefect) cargaron 1.735.068 registros:

![Airbyte: streams sincronizados](docs/clase7/airbyte_connection_status.png)

![Airbyte: timeline de la connection](docs/clase7/airbyte_connection_timeline.png)

**dbt.** Linaje de los modelos `maven`, de las tablas crudas a los marts. Los modelos se crean en `main_staging`, `main_intermediate` y `main_marts` (ver el campo Relation en la [captura de `obt_orders_enriched`](docs/docs_obt_orders_enriched.png)):

![dbt: linaje de los marts de Maven](docs/clase7/dbt_lineage.png)

**Prefect.** La corrida `light-woodpecker` del deployment `ecommerce-daily` terminó en estado Completed en 10 min 47 s, con 174 task runs: sync de Airbyte → `dbt build` (PASS=170) → validación de marts → refresco de Metabase. La próxima corrida queda programada para las 06:00 (America/Asuncion):

![Prefect: flow run completado](docs/clase7/prefect_flow_run.png)

![Prefect: deployment con su schedule](docs/clase7/prefect_deployment.png)

**Metabase.** Dashboard con 9 tarjetas y 2 filtros, Fecha y Canal. Primero sin filtros y después filtrado por 2014 y `paid_social`:

![Metabase: dashboard sin filtros](docs/clase7/metabase_dashboard.png)

![Metabase: dashboard filtrado](docs/clase7/metabase_dashboard_filtrado.png)

## Estructura

```
.
├── dbt_project.yml
├── profiles.yml
├── packages.yml
├── requirements.txt
├── airbyte/
│   └── nager_date_manifest.yaml # conector declarativo de la API Nager.Date
├── macros/
│   └── swapi_parsing.sql
├── models/
│   ├── _docs.md                 # bloques de documentación reutilizables
│   ├── staging/
│   │   ├── _sources.yml
│   │   ├── _staging__models.yml
│   │   ├── pokeapi/stg_pokeapi__pokemon.sql
│   │   ├── swapi/stg_swapi__people.sql, stg_swapi__starships.sql
│   │   ├── maven/stg_maven__*.sql (6) + _maven__staging.yml
│   │   └── nager/stg_nager__public_holidays.sql + _nager__staging.yml
│   ├── intermediate/
│   │   ├── _intermediate__models.yml
│   │   ├── pokeapi/int_pokeapi__pokemon_{types,abilities,stats}.sql
│   │   ├── swapi/int_swapi__starship_pilots.sql
│   │   ├── maven/int_maven__{order_refunds,session_landing_pages}.sql
│   │   └── nager/int_nager__holiday_calendar.sql + _nager__intermediate.yml
│   └── marts/
│       ├── _marts__models.yml
│       ├── shared/dim_date.sql
│       ├── swapi/fct_starships.sql, dim_starship.sql, dim_character.sql,
│       │         bridge_starship_pilot.sql, obt_starships.sql
│       ├── pokeapi/obt_pokemon.sql
│       └── maven/obt_orders_enriched.sql, fct_daily_sales.sql,
│                 fct_channel_performance.sql, fct_product_performance.sql
├── tests/                       # tests singulares + _singular_tests.yml
├── analyses/
├── mysql/                       # MySQL local: setup, init y carga de CSV
├── orchestration/               # flow y deployment de Prefect
├── metabase/                    # arranque de Metabase y dashboard por API
└── docs/                        # DAG, documentación de dbt, y evidencias en clase7/ y proyecto_final/
```
