with source as (

    select * from {{ source('pokeapi', 'pokemon') }}

),

renamed as (

    select
        -- identidad
        id                              as pokemon_id,
        name                            as pokemon_name,
        species ->> 'name'              as species_name,
        "order"                         as pokedex_order,
        is_default,

        -- medidas (PokeAPI usa decímetros y hectogramos)
        height / 10.0                   as height_m,
        weight / 10.0                   as weight_kg,
        base_experience,

        -- arrays con tope: se desanidan en intermediate
        types,
        abilities,
        stats,

        -- moves no tiene tope (132 en charizard): solo se conserva el conteo
        cast(json_array_length(moves) as integer) as move_count,

        -- linaje
        _airbyte_raw_id,
        _airbyte_extracted_at           as extracted_at

    from source

)

select * from renamed
