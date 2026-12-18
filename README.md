# dataintc26g1_t5 · Pipeline ELT con Airbyte, dbt, Prefect y Metabase

Tareas de las clases 5, 6 y 7 de **Introducción a la Integración de Datos** (MIA 03, FP-UNA).

Proyecto dbt que transforma, en tres capas, los datos que Airbyte cargó en MotherDuck. Desde la clase 7 incluye un pipeline completo sobre el ecommerce Maven Fuzzy Factory, orquestado con Prefect:

```
APIs (PokeAPI, SWAPI) ─┐
MySQL (Maven Fuzzy Factory) ─┴→ Airbyte → MotherDuck → dbt → Metabase
                                  └──────── Prefect ────────┘
```

## Fuentes

Definidas en [`models/staging/_sources.yml`](models/staging/_sources.yml).

| Source dbt | Base de MotherDuck | Tabla cruda | Filas | Contenido |
|---|---|---|---|---|
| `pokeapi` | `airbyte_curso` | `main.pokemon` | 1 | charizard; tipos, habilidades y estadísticas como JSON |
| `swapi` | `starwars` | `main.people` | 10 | personajes; todo como texto, relaciones como URLs |
| `swapi` | `starwars` | `main.starships` | 10 | naves; números como texto (`1,600`, `30-165`, `unknown`) |
| `maven_fuzzy_factory` | `airbyte_curso` | `main.website_sessions`, `website_pageviews`, `orders`, `order_items`, `order_item_refunds`, `products` | 1.735.068 | ecommerce replicado desde MySQL |

## Modelos

| Capa | Materialización | Schema | Modelos |
|---|---|---|---|
| **staging** | view | `main_staging` | `stg_pokeapi__pokemon`, `stg_swapi__people`, `stg_swapi__starships` · ecommerce: `stg_maven__sessions`, `stg_maven__pageviews`, `stg_maven__orders`, `stg_maven__order_items`, `stg_maven__refunds`, `stg_maven__products` |
| **intermediate** | view | `main_intermediate` | `int_swapi__starship_pilots`, `int_pokeapi__pokemon_types`, `int_pokeapi__pokemon_abilities`, `int_pokeapi__pokemon_stats` · ecommerce: `int_maven__order_refunds`, `int_maven__session_landing_pages` |
| **marts** | table | `main_marts` | Estrella SWAPI: `fct_starships` (incremental), `dim_starship`, `dim_character`, `bridge_starship_pilot`, `dim_date` · OBTs: `obt_starships`, `obt_pokemon` · ecommerce: `obt_orders_enriched`, `fct_daily_sales`, `fct_channel_performance`, `fct_product_performance` |

Los modelos se crean en la base `airbyte_curso`. Los schemas siguen la regla por defecto de dbt, `<schema del target>_<schema del modelo>`: `main` + `staging` da `main_staging`.

### Decisiones de diseño

- **Staging limpia una sola fuente.** Saca los ids de las URLs de SWAPI y convierte texto a número (`1,600` → 1600, `1000km` → 1000, `30-165` → 165, `unknown` y `n/a` → NULL) con las macros de [`macros/swapi_parsing.sql`](macros/swapi_parsing.sql).
- **Intermediate desanida el JSON.** Los arrays de PokeAPI pasan a una fila por elemento. Los pilotos de SWAPI se arman uniendo lo que declaran ambos lados de la relación (`starships.pilots` y `people.starships`).
- **Miembros inferidos.** La sync de SWAPI trajo solo la primera página de cada endpoint, así que hay pilotos y naves referenciados pero no cargados. Entran a `dim_character` y `dim_starship` con solo el id e `is_inferred = true`, y se completan cuando la sync traiga las demás páginas.
- **Enfoque híbrido.** La estrella es la base y las OBTs la capa de consumo: `obt_starships` se construye sobre `fct_starships`, `dim_starship` y el puente. Los pilotos (relación muchos a muchos sin tope) solo se consultan bien en la estrella. En PokeAPI los arrays tienen tope (2 tipos, 3 habilidades, 6 estadísticas), así que `obt_pokemon` los pivotea sin perder datos.
- **`fct_starships` es un snapshot periódico incremental.** Airbyte sobreescribe la tabla cruda en cada sync (Full Refresh · Overwrite). El modelo guarda una foto por nave y día, y si se corre dos veces el mismo día reemplaza la foto de ese día.

Las queries analíticas de la Tarea 4 están en [`analyses/`](analyses/) y usan `ref()`.

## Calidad de datos

`dbt build` corre **144 tests** y todos pasan:

| Tipo | Cantidad | Ejemplos |
|---|---|---|
| Genéricos de dbt | 105 | `unique` y `not_null` en todas las claves, `relationships` de hechos y puentes hacia sus dimensiones y de órdenes → sesiones → productos, `accepted_values` en `gender`, `power_tier`, `device_type` y `channel_group` |
| `dbt_utils` | 7 | `unique_combination_of_columns` en el grano de `fct_starships`, `fct_channel_performance`, el puente y los modelos intermediate |
| `dbt_expectations` | 26 | ver abajo |
| Singulares | 6 | en [`tests/`](tests/) |

**Tests de [dbt-expectations](https://hub.getdbt.com/metaplane/dbt_expectations/latest/)** (9 tipos):

| Test | Dónde | Qué protege |
|---|---|---|
| `expect_column_values_to_match_regex` | `url` de los sources de SWAPI | El formato de URL del que staging extrae los ids |
| `expect_table_row_count_to_be_between` | staging de SWAPI y PokeAPI, y `stg_maven__sessions` | Que una sync fallida no deje tablas vacías |
| `expect_column_values_to_be_between` | alturas, pesos, costos, `hyperdrive_rating`, `base_stat`, `day_of_week`; precios, margen, reembolsos e ingreso neto de Maven | Rangos válidos después de convertir texto a número; montos no negativos |
| `expect_column_values_to_be_in_set` | `slot` de tipos (1–2) y habilidades (1–3) | El tope de los arrays que la OBT pivotea |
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

## Documentación

Los 26 modelos y todas sus columnas están documentados en los `.yml` de cada capa. Las definiciones que se repiten (claves, linaje de Airbyte, medidas de SWAPI) viven una sola vez en [`models/_docs.md`](models/_docs.md) como bloques `{% docs %}`. Los tests singulares también tienen descripción en [`tests/_singular_tests.yml`](tests/_singular_tests.yml).

![Documentación de obt_starships](docs/docs_obt_starships.png)

![Documentación de obt_orders_enriched](docs/docs_obt_orders_enriched.png)

## DAG

Generado con `dbt docs generate` y `dbt docs serve`. Muestra las 9 fuentes, los 26 modelos, los 2 análisis y los 6 tests singulares, que dependen de los modelos que validan. Las ramas de SWAPI y PokeAPI van arriba y la de Maven Fuzzy Factory abajo:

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

## Pipeline completo (Clase 7)

| Paso | Herramienta | Archivo |
|---|---|---|
| Fuente OLTP | MySQL 8.4 en Docker, con el dataset y el usuario `airbyte_readonly` | [`mysql/setup_mysql.sh`](mysql/setup_mysql.sh) |
| Extracción y carga | Airbyte: connection MySQL → MotherDuck, 6 streams, Full refresh · Overwrite | configurada en la UI; su id va en `AIRBYTE_CONNECTION_ID` |
| Transformación | dbt: modelos `maven` en `main_staging`, `main_intermediate` y `main_marts` | [`models/*/maven/`](models/marts/maven/) |
| Orquestación | Prefect 3: sync de Airbyte → `dbt build` → validación de marts → refresco de Metabase | [`orchestration/ecommerce_pipeline.py`](orchestration/ecommerce_pipeline.py) |
| Visualización | Metabase 0.65.10 + driver DuckDB: dashboard con 9 tarjetas y filtros Fecha y Canal | [`metabase/run_metabase.sh`](metabase/run_metabase.sh), [`metabase/setup_dashboard.py`](metabase/setup_dashboard.py) |

Todas las credenciales salen de `.env` (ver [`.env.example`](.env.example)). Con Airbyte (`abctl`) corriendo:

```bash
source .env

# 1. MySQL local con el dataset (descarga los CSV la primera vez)
bash mysql/setup_mysql.sh

# 2. Metabase (Java 21) y su conexión a MotherDuck; imprime METABASE_DATABASE_ID
bash metabase/run_metabase.sh &
python metabase/setup_dashboard.py --only-connection

# 3. Prefect: servidor y pipeline
prefect server start &
python orchestration/ecommerce_pipeline.py            # una corrida
python orchestration/ecommerce_pipeline.py --serve    # deployment ecommerce-daily, 06:00 todos los días

# 4. Tarjetas y dashboard sobre los marts construidos
python metabase/setup_dashboard.py
```

UIs locales: Airbyte en http://localhost:8000, Prefect en http://127.0.0.1:4200 y Metabase en http://localhost:3000.

### Evidencias de una ejecución exitosa (18/12/2026)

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
├── macros/
│   └── swapi_parsing.sql
├── models/
│   ├── _docs.md                 # bloques de documentación reutilizables
│   ├── staging/
│   │   ├── _sources.yml
│   │   ├── _staging__models.yml
│   │   ├── pokeapi/stg_pokeapi__pokemon.sql
│   │   ├── swapi/stg_swapi__people.sql, stg_swapi__starships.sql
│   │   └── maven/stg_maven__*.sql (6) + _maven__staging.yml
│   ├── intermediate/
│   │   ├── _intermediate__models.yml
│   │   ├── pokeapi/int_pokeapi__pokemon_{types,abilities,stats}.sql
│   │   ├── swapi/int_swapi__starship_pilots.sql
│   │   └── maven/int_maven__{order_refunds,session_landing_pages}.sql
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
└── docs/                        # DAG, documentación de dbt y clase7/ con las evidencias del pipeline
```
