with source as (

    select * from {{ source('swapi', 'people') }}

),

renamed as (

    select
        -- identidad
        {{ swapi_id_from_url('url') }}              as character_id,
        name                                        as character_name,
        gender,

        -- atributos ('unknown' y 'n/a' pasan a NULL)
        -- BBY = años antes de la batalla de Yavin; los ABY quedan negativos
        case when upper(birth_year) like '%ABY' then -1 else 1 end
            * {{ swapi_number('birth_year') }}      as birth_year_bby,
        {{ swapi_number('height') }}                as height_cm,
        {{ swapi_number('mass') }}                  as mass_kg,
        hair_color,
        eye_color,
        skin_color,
        {{ swapi_id_from_url('homeworld') }}        as homeworld_id,

        -- relaciones
        cast(json_array_length(films) as integer)     as film_count,
        cast(json_array_length(starships) as integer) as starship_count,
        starships                                   as starship_urls,

        -- auditoría de la fuente
        try_cast(created as timestamp)              as created_at,
        try_cast(edited as timestamp)               as edited_at,

        -- linaje
        _airbyte_raw_id,
        _airbyte_extracted_at                       as extracted_at

    from source

)

select * from renamed
