{% docs __overview__ %}
# dataintc26g1_t5 · Transformación con dbt

Proyecto de la materia **Introducción a la Integración de Datos** (MIA 03, FP-UNA).

Transforma los datos que **Airbyte** cargó en **MotherDuck** desde dos fuentes:

| Source | Base de MotherDuck | Tablas |
|---|---|---|
| `pokeapi` | `airbyte_curso` | `pokemon` |
| `swapi` | `starwars` | `people`, `starships` |

Capas:

- **staging** (`stg_`, vistas): renombra, tipa y limpia cada fuente.
- **intermediate** (`int_`, vistas): desanida los arrays JSON y resuelve la relación naves ↔ pilotos.
- **marts** (`dim_`, `fct_`, `bridge_`, `obt_`, tablas): estrella de SWAPI y OBTs de consumo.

Abrí el grafo de linaje con el botón azul de abajo a la derecha.
{% enddocs %}
