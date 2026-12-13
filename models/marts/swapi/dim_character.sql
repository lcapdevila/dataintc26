-- Dimensión de personajes (SCD 1).
-- Incluye miembros inferidos: pilotos referenciados por una nave cargada cuya
-- página de people no se sincronizó. Solo tienen el id; el resto se completa
-- cuando la sync traiga las demás páginas.

with characters as (

    select * from {{ ref('stg_swapi__people') }}

),

inferred as (

    select distinct character_id
    from {{ ref('int_swapi__starship_pilots') }}
    where not is_character_loaded

),

unioned as (

    select
        character_id,
        character_name,
        gender,
        birth_year_bby,
        height_cm,
        mass_kg,
        hair_color,
        eye_color,
        skin_color,
        homeworld_id,
        false as is_inferred
    from characters

    union all by name

    select
        character_id,
        true as is_inferred
    from inferred

)

select
    {{ dbt_utils.generate_surrogate_key(['character_id']) }} as character_key,
    character_id,
    character_name,
    gender,
    birth_year_bby,
    height_cm,
    mass_kg,
    hair_color,
    eye_color,
    skin_color,
    homeworld_id,
    is_inferred
from unioned
