-- Cada nave de staging debe tener su foto en fct_starships para el día en que se
-- extrajo. Verifica que la carga incremental (delete+insert) no pierda filas.
-- Falla si devuelve filas.

with starships as (

    select
        starship_id,
        {{ dbt_utils.generate_surrogate_key(['starship_id']) }} as starship_key,
        cast(strftime(extracted_at, '%Y%m%d') as integer)       as date_key
    from {{ ref('stg_swapi__starships') }}

)

select starships.*
from starships
left join {{ ref('fct_starships') }} as facts
    on  facts.starship_key = starships.starship_key
    and facts.date_key = starships.date_key
where facts.starship_key is null
