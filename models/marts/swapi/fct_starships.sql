-- Hecho de naves · snapshot periódico: una fila por nave y día de extracción.
-- Es incremental: Airbyte sobreescribe la tabla cruda en cada sync, y este
-- modelo conserva una foto por día. Si la sync corre dos veces el mismo día,
-- la foto de ese día se reemplaza (unique_key).

{{
    config(
        materialized='incremental',
        incremental_strategy='delete+insert',
        unique_key=['starship_key', 'date_key'],
        on_schema_change='append_new_columns'
    )
}}

select
    {{ dbt_utils.generate_surrogate_key(['starships.starship_id']) }} as starship_key,
    dates.date_key,

    -- medidas
    starships.cost_in_credits,
    starships.length_m,
    starships.crew,
    starships.passengers,
    starships.cargo_capacity,
    starships.max_atmosphering_speed,
    starships.hyperdrive_rating,
    starships.mglt,
    starships.consumables_days,
    starships.film_count,
    starships.pilot_count,

    -- linaje
    starships._airbyte_raw_id,
    starships.extracted_at

from {{ ref('stg_swapi__starships') }} as starships
-- búsqueda de la clave en la dimensión de fechas; si la fecha queda fuera del
-- rango de dim_date, date_key queda NULL y lo detecta el test not_null
left join {{ ref('dim_date') }} as dates
    on dates.date = cast(starships.extracted_at as date)
