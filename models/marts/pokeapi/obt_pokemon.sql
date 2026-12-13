-- OBT de Pokémon: una fila por Pokémon y 21 columnas.
-- Tipos, habilidades y estadísticas tienen tope (2, 3 y 6), así que se pivotean
-- a columnas fijas sin perder información. moves[] no tiene tope y queda fuera.

with pokemon as (

    select * from {{ ref('stg_pokeapi__pokemon') }}

),

types as (

    select
        pokemon_id,
        max(type_name) filter (where slot = 1) as type_1,
        max(type_name) filter (where slot = 2) as type_2
    from {{ ref('int_pokeapi__pokemon_types') }}
    group by pokemon_id

),

abilities as (

    select
        pokemon_id,
        max(ability_name) filter (where not is_hidden and slot = 1) as ability_1,
        max(ability_name) filter (where not is_hidden and slot = 2) as ability_2,
        max(ability_name) filter (where is_hidden)                  as ability_hidden
    from {{ ref('int_pokeapi__pokemon_abilities') }}
    group by pokemon_id

),

stats as (

    select
        pokemon_id,
        max(base_stat) filter (where stat_name = 'hp')              as hp,
        max(base_stat) filter (where stat_name = 'attack')          as attack,
        max(base_stat) filter (where stat_name = 'defense')         as defense,
        max(base_stat) filter (where stat_name = 'special-attack')  as special_attack,
        max(base_stat) filter (where stat_name = 'special-defense') as special_defense,
        max(base_stat) filter (where stat_name = 'speed')           as speed,
        sum(base_stat)                                              as total_base_stats
    from {{ ref('int_pokeapi__pokemon_stats') }}
    group by pokemon_id

)

select
    -- identidad
    pokemon.pokemon_id,
    pokemon.pokemon_name,
    pokemon.species_name,

    -- medidas
    pokemon.height_m,
    pokemon.weight_kg,
    pokemon.base_experience,
    case
        when pokemon.base_experience >= 200 then 'Legendary'
        when pokemon.base_experience >= 100 then 'Strong'
        else 'Normal'
    end as power_tier,

    -- tipos y habilidades (pivoteados)
    types.type_1,
    types.type_2,
    abilities.ability_1,
    abilities.ability_2,
    abilities.ability_hidden,

    -- estadísticas base (pivoteadas)
    stats.hp,
    stats.attack,
    stats.defense,
    stats.special_attack,
    stats.special_defense,
    stats.speed,
    stats.total_base_stats,

    -- linaje
    pokemon.extracted_at,
    pokemon._airbyte_raw_id

from pokemon
left join types     on types.pokemon_id = pokemon.pokemon_id
left join abilities on abilities.pokemon_id = pokemon.pokemon_id
left join stats     on stats.pokemon_id = pokemon.pokemon_id
