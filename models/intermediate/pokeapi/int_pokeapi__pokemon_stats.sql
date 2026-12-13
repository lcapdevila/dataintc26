-- Un registro por Pokémon y estadística base (siempre 6).

with pokemon as (

    select pokemon_id, stats from {{ ref('stg_pokeapi__pokemon') }}

),

unnested as (

    select
        pokemon_id,
        unnest(json_extract(stats, '$[*]')) as stat_entry
    from pokemon

)

select
    pokemon_id,
    stat_entry -> 'stat' ->> 'name'                 as stat_name,
    cast(stat_entry ->> 'base_stat' as integer)     as base_stat,
    cast(stat_entry ->> 'effort' as integer)        as effort
from unnested
