-- Dimensión de fechas conformada: la comparten todos los hechos del proyecto.
-- El rango se configura con las vars dim_date_start y dim_date_end.

with days as (

    select cast(range as date) as date_day
    from range(
        date '{{ var("dim_date_start") }}',
        date '{{ var("dim_date_end") }}' + interval 1 day,
        interval 1 day
    )

)

select
    cast(strftime(date_day, '%Y%m%d') as integer)   as date_key,
    date_day                                        as date,
    year(date_day)                                  as year,
    quarter(date_day)                               as quarter,
    month(date_day)                                 as month,
    ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
     'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'][month(date_day)]
                                                    as month_name,
    day(date_day)                                   as day_of_month,
    isodow(date_day)                                as day_of_week,
    ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'][isodow(date_day)]
                                                    as day_name,
    isodow(date_day) in (6, 7)                      as is_weekend
from days
