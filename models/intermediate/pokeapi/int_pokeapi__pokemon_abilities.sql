-- Un registro por Pokémon y habilidad (máximo 3: hasta 2 normales y 1 oculta).

with pokemon as (

    select pokemon_id, abilities from {{ ref('stg_pokeapi__pokemon') }}

),

unnested as (

    select
        pokemon_id,
        unnest(json_extract(abilities, '$[*]')) as ability_entry
    from pokemon

)

select
    pokemon_id,
    cast(ability_entry ->> 'slot' as integer)       as slot,
    ability_entry -> 'ability' ->> 'name'           as ability_name,
    cast(ability_entry ->> 'is_hidden' as boolean)  as is_hidden
from unnested
