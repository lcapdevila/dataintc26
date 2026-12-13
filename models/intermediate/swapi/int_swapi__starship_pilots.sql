-- Relación muchos a muchos naves ↔ pilotos.
-- SWAPI la declara en ambos lados (starships.pilots y people.starships). Como la
-- sync trajo solo la primera página de cada endpoint, se unen los dos lados para
-- no perder vínculos y se marca qué extremo está cargado.

with starships as (

    select starship_id, pilot_urls from {{ ref('stg_swapi__starships') }}

),

people as (

    select character_id, starship_urls from {{ ref('stg_swapi__people') }}

),

from_starships as (

    select
        starship_id,
        unnest(json_extract_string(pilot_urls, '$[*]')) as pilot_url
    from starships

),

from_people as (

    select
        character_id,
        unnest(json_extract_string(starship_urls, '$[*]')) as starship_url
    from people

),

links as (

    select
        starship_id,
        {{ swapi_id_from_url('pilot_url') }}    as character_id,
        'starship'                              as declared_by
    from from_starships

    union all

    select
        {{ swapi_id_from_url('starship_url') }} as starship_id,
        character_id,
        'character'                             as declared_by
    from from_people

),

deduplicated as (

    select
        starship_id,
        character_id,
        bool_or(declared_by = 'starship')   as declared_by_starship,
        bool_or(declared_by = 'character')  as declared_by_character
    from links
    group by starship_id, character_id

)

select
    deduplicated.*,
    starship_id  in (select starship_id from starships)  as is_starship_loaded,
    character_id in (select character_id from people)    as is_character_loaded
from deduplicated
