-- Dimensión de naves (SCD 1): atributos descriptivos.
-- Las medidas viven en fct_starships. Incluye miembros inferidos: naves que
-- pilotó un personaje cargado pero cuya página de starships no se sincronizó.

with starships as (

    select * from {{ ref('stg_swapi__starships') }}

),

inferred as (

    select distinct starship_id
    from {{ ref('int_swapi__starship_pilots') }}
    where not is_starship_loaded

),

unioned as (

    select
        starship_id,
        starship_name,
        model,
        manufacturer,
        starship_class,
        false as is_inferred
    from starships

    union all by name

    select
        starship_id,
        true as is_inferred
    from inferred

)

select
    {{ dbt_utils.generate_surrogate_key(['starship_id']) }} as starship_key,
    starship_id,
    starship_name,
    model,
    manufacturer,
    starship_class,
    is_inferred
from unioned
