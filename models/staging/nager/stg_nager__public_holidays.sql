-- Feriados de la API Nager.Date: un registro por feriado y alcance.
-- La API repite fecha y nombre cuando un feriado tiene alcances distintos (Good
-- Friday es público en algunos estados y opcional en Texas), así que la clave es
-- un hash de fecha, nombre, tipos y alcance.
-- global = true significa que el feriado rige en todo el país (federal).

with source as (

    select * from {{ source('nager_date', 'public_holidays') }}

)

select
    {{ dbt_utils.generate_surrogate_key(['date', 'name', 'types', 'global']) }}
                                                            as holiday_record_id,
    cast(date as date)                                      as holiday_date,
    name                                                    as holiday_name,
    localname                                               as local_name,
    countrycode                                             as country_code,
    coalesce(global, false)                                 as is_nationwide,
    from_json(types, '["VARCHAR"]')                         as holiday_types,
    list_contains(from_json(types, '["VARCHAR"]'), 'Public') as is_public_holiday,
    coalesce(len(from_json(counties, '["VARCHAR"]')), 0)    as state_count,
    fixed                                                   as is_fixed_date,
    _airbyte_extracted_at                                   as extracted_at
from source
