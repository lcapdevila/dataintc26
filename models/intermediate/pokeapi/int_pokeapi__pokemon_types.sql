-- Un registro por Pokémon y tipo (máximo 2, ordenados por slot).

with pokemon as (

    select pokemon_id, types from {{ ref('stg_pokeapi__pokemon') }}

),

unnested as (

    select
        pokemon_id,
        unnest(json_extract(types, '$[*]')) as type_entry
    from pokemon

)

select
    pokemon_id,
    cast(type_entry ->> 'slot' as integer)  as slot,
    type_entry -> 'type' ->> 'name'         as type_name
from unnested
