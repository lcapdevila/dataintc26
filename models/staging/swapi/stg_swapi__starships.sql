with source as (

    select * from {{ source('swapi', 'starships') }}

),

renamed as (

    select
        -- identidad
        {{ swapi_id_from_url('url') }}                          as starship_id,
        name                                                    as starship_name,
        model,
        manufacturer,
        lower(starship_class)                                   as starship_class,

        -- medidas: texto → número ('1,600' → 1600, '1000km' → 1000,
        -- '30-165' → 165, 'unknown' y 'n/a' → NULL)
        {{ swapi_number('cost_in_credits', 'bigint') }}         as cost_in_credits,
        {{ swapi_number('length') }}                            as length_m,
        {{ swapi_number('crew', 'bigint') }}                    as crew,
        {{ swapi_number('passengers', 'bigint') }}              as passengers,
        {{ swapi_number('cargo_capacity', 'bigint') }}          as cargo_capacity,
        {{ swapi_number('max_atmosphering_speed', 'bigint') }}  as max_atmosphering_speed,
        {{ swapi_number('hyperdrive_rating') }}                 as hyperdrive_rating,
        {{ swapi_number('mglt', 'bigint') }}                    as mglt,
        {{ swapi_duration_to_days('consumables') }}             as consumables_days,

        -- relaciones
        cast(json_array_length(films) as integer)               as film_count,
        cast(json_array_length(pilots) as integer)              as pilot_count,
        pilots                                                  as pilot_urls,

        -- auditoría de la fuente
        try_cast(created as timestamp)                          as created_at,
        try_cast(edited as timestamp)                           as edited_at,

        -- linaje
        _airbyte_raw_id,
        _airbyte_extracted_at                                   as extracted_at

    from source

)

select * from renamed
