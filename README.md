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

## DAG

Generado con `dbt docs generate` y `dbt docs serve`:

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
dbt deps     # instala dbt_utils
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
├── analyses/
└── docs/dag.png
```
