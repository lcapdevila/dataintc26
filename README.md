# dataintc26g1_t5 · Proyecto dbt sobre datos de Airbyte

Tarea de las clases 5 y 6 de **Introducción a la Integración de Datos** (MIA 03, FP-UNA).

Proyecto dbt que transforma, en tres capas, los datos que Airbyte cargó en MotherDuck:

```
APIs (PokeAPI, SWAPI) → Airbyte → MotherDuck → dbt → BI
```

## Fuentes

Definidas en [`models/staging/_sources.yml`](models/staging/_sources.yml).

| Source dbt | Base de MotherDuck | Tabla cruda | Filas | Contenido |
|---|---|---|---|---|
| `pokeapi` | `airbyte_curso` | `main.pokemon` | 1 | charizard; tipos, habilidades y estadísticas como JSON |
| `swapi` | `starwars` | `main.people` | 10 | personajes; todo como texto, relaciones como URLs |
| `swapi` | `starwars` | `main.starships` | 10 | naves; números como texto (`1,600`, `30-165`, `unknown`) |

## Modelos

| Capa | Materialización | Schema | Modelos |
|---|---|---|---|
| **staging** | view | `staging` | `stg_pokeapi__pokemon`, `stg_swapi__people`, `stg_swapi__starships` |
| **intermediate** | view | `intermediate` | `int_swapi__starship_pilots`, `int_pokeapi__pokemon_types`, `int_pokeapi__pokemon_abilities`, `int_pokeapi__pokemon_stats` |
| **marts** | table | `marts` | Estrella SWAPI: `fct_starships` (incremental), `dim_starship`, `dim_character`, `bridge_starship_pilot`, `dim_date` · OBTs: `obt_starships`, `obt_pokemon` |

Los modelos se crean en la base `airbyte_curso`, en un schema por capa.

### Decisiones de diseño

- **Staging limpia una sola fuente.** Saca los ids de las URLs de SWAPI y convierte texto a número (`1,600` → 1600, `1000km` → 1000, `30-165` → 165, `unknown` y `n/a` → NULL) con las macros de [`macros/swapi_parsing.sql`](macros/swapi_parsing.sql).
- **Intermediate desanida el JSON.** Los arrays de PokeAPI pasan a una fila por elemento. Los pilotos de SWAPI se arman uniendo lo que declaran ambos lados de la relación (`starships.pilots` y `people.starships`).
- **Miembros inferidos.** La sync de SWAPI trajo solo la primera página de cada endpoint, así que hay pilotos y naves referenciados pero no cargados. Entran a `dim_character` y `dim_starship` con solo el id e `is_inferred = true`, y se completan cuando la sync traiga las demás páginas.
- **Enfoque híbrido.** La estrella es la base y las OBTs la capa de consumo: `obt_starships` se construye sobre `fct_starships`, `dim_starship` y el puente. Los pilotos (relación muchos a muchos sin tope) solo se consultan bien en la estrella. En PokeAPI los arrays tienen tope (2 tipos, 3 habilidades, 6 estadísticas), así que `obt_pokemon` los pivotea sin perder datos.
- **`fct_starships` es un snapshot periódico incremental.** Airbyte sobreescribe la tabla cruda en cada sync (Full Refresh · Overwrite). El modelo guarda una foto por nave y día, y si se corre dos veces el mismo día reemplaza la foto de ese día.

Las queries analíticas de la Tarea 4 están en [`analyses/`](analyses/) y usan `ref()`.

## Calidad de datos

`dbt build` corre **83 tests** y todos pasan:

| Tipo | Cantidad | Ejemplos |
|---|---|---|
| Genéricos de dbt | 53 | `unique` y `not_null` en todas las claves, `relationships` del hecho y el puente hacia sus dimensiones, `accepted_values` en `gender` y `power_tier` |
| `dbt_utils` | 6 | `unique_combination_of_columns` en el grano de `fct_starships`, el puente y los modelos intermediate |
| `dbt_expectations` | 20 | ver abajo |
| Singulares | 4 | en [`tests/`](tests/) |

**Tests de [dbt-expectations](https://hub.getdbt.com/metaplane/dbt_expectations/latest/)** (8 tipos):

| Test | Dónde | Qué protege |
|---|---|---|
| `expect_column_values_to_match_regex` | `url` de los sources de SWAPI | El formato de URL del que staging extrae los ids |
| `expect_table_row_count_to_be_between` | los 3 modelos staging | Que una sync fallida no deje tablas vacías |
| `expect_column_values_to_be_between` | alturas, pesos, costos, `hyperdrive_rating`, `base_stat`, `day_of_week` | Rangos válidos después de convertir texto a número |
| `expect_column_values_to_be_in_set` | `slot` de tipos (1–2) y habilidades (1–3) | El tope de los arrays que la OBT pivotea |
| `expect_column_distinct_values_to_equal_set` | `stat_name` | Que existan exactamente las 6 estadísticas que pivotea `obt_pokemon` |
| `expect_column_values_to_not_be_null` + `row_condition` | `starship_name` y `character_name` | Nombres obligatorios, salvo en miembros inferidos |
| `expect_table_column_count_to_equal` | `obt_starships` (19) y `obt_pokemon` (21) | El diseño de columnas de la Tarea 4 |
| `expect_column_values_to_have_consistent_casing` | `starship_class` | La normalización a minúsculas |

**Tests singulares:**

| Test | Regla |
|---|---|
| `assert_starship_pilot_links_are_reciprocal` | Si nave y piloto están cargados, el vínculo aparece en `starships.pilots` y en `people.starships` |
| `assert_obt_starships_pilot_names_within_pilot_count` | `pilot_names` nunca nombra más pilotos que `pilot_count` (detecta duplicados del join con el puente) |
| `assert_obt_pokemon_total_base_stats_is_sum` | `total_base_stats` es la suma de las 6 columnas pivoteadas |
| `assert_fct_starships_has_snapshot_for_every_starship` | La carga incremental no pierde naves |

## Documentación

Los 14 modelos y todas sus columnas están documentados en los `.yml` de cada capa. Las definiciones que se repiten (claves, linaje de Airbyte, medidas de SWAPI) viven una sola vez en [`models/_docs.md`](models/_docs.md) como bloques `{% docs %}`. Los tests singulares también tienen descripción en [`tests/_singular_tests.yml`](tests/_singular_tests.yml).

![Documentación de obt_starships](docs/docs_obt_starships.png)

## DAG

Generado con `dbt docs generate` y `dbt docs serve`. Incluye los tests singulares, que dependen de los modelos que validan:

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

## Estructura

```
.
├── dbt_project.yml
├── profiles.yml
├── packages.yml
├── requirements.txt
├── macros/
│   ├── generate_schema_name.sql
│   └── swapi_parsing.sql
├── models/
│   ├── _docs.md                 # bloques de documentación reutilizables
│   ├── staging/
│   │   ├── _sources.yml
│   │   ├── _staging__models.yml
│   │   ├── pokeapi/stg_pokeapi__pokemon.sql
│   │   └── swapi/stg_swapi__people.sql, stg_swapi__starships.sql
│   ├── intermediate/
│   │   ├── _intermediate__models.yml
│   │   ├── pokeapi/int_pokeapi__pokemon_{types,abilities,stats}.sql
│   │   └── swapi/int_swapi__starship_pilots.sql
│   └── marts/
│       ├── _marts__models.yml
│       ├── shared/dim_date.sql
│       ├── swapi/fct_starships.sql, dim_starship.sql, dim_character.sql,
│       │         bridge_starship_pilot.sql, obt_starships.sql
│       └── pokeapi/obt_pokemon.sql
├── tests/                       # tests singulares + _singular_tests.yml
├── analyses/
└── docs/dag.png, docs_obt_starships.png
```
