-- Cada año del calendario tiene 10 feriados federales (11 desde 2021, con
-- Juneteenth), exactamente un Black Friday en viernes y un Cyber Monday en lunes,
-- y una temporada navideña de 26 a 32 días. Si la API cambia el nombre de
-- Thanksgiving o de Christmas, los eventos derivados desaparecen y el test falla.

with by_year as (

    select
        year(date)                                                                      as year,
        count(*) filter (where is_us_federal_holiday)                                   as federal_days,
        count(*) filter (where retail_event = 'Black Friday' and isodow(date) = 5)      as black_fridays,
        count(*) filter (where retail_event = 'Cyber Monday' and isodow(date) = 1)      as cyber_mondays,
        count(*) filter (where is_holiday_season)                                       as season_days
    from {{ ref('int_nager__holiday_calendar') }}
    group by 1

)

select *
from by_year
where federal_days not between 10 and 11
   or black_fridays <> 1
   or cyber_mondays <> 1
   or season_days not between 26 and 32
