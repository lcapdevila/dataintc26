-- Calendario comercial de EE.UU.: una fila por día de los años que trae la fuente.
-- Combina los feriados federales de Nager.Date con dos eventos de retail que se
-- derivan de Thanksgiving (Black Friday = +1 día, Cyber Monday = +4 días) y con la
-- temporada de compras navideña, de Black Friday a Nochebuena.

with holidays as (

    select * from {{ ref('stg_nager__public_holidays') }}

),

federal as (

    -- Un día puede tener más de un registro (Columbus Day trae uno bancario
    -- nacional y otro público estatal): se agrupa por fecha.
    select
        holiday_date                                                    as date,
        string_agg(distinct holiday_name, ' / ' order by holiday_name)  as us_holiday_name
    from holidays
    where is_nationwide
    group by 1

),

anchors as (

    select
        year(holiday_date)                                                  as year,
        min(holiday_date) filter (where holiday_name = 'Thanksgiving Day')   as thanksgiving_date,
        min(holiday_date) filter (where holiday_name = 'Christmas Day')      as christmas_date
    from holidays
    where is_nationwide
    group by 1

),

bounds as (

    select
        make_date(min(year), 1, 1)      as first_day,
        make_date(max(year), 12, 31)    as last_day
    from anchors

),

days as (

    select cast(unnest(generate_series(first_day, last_day, interval 1 day)) as date) as date
    from bounds

),

flagged as (

    select
        days.date,
        federal.date is not null                                    as is_us_federal_holiday,
        federal.us_holiday_name,
        case
            when days.date = anchors.thanksgiving_date + 1 then 'Black Friday'
            when days.date = anchors.thanksgiving_date + 4 then 'Cyber Monday'
        end                                                         as retail_event,
        coalesce(
            days.date between anchors.thanksgiving_date + 1 and anchors.christmas_date - 1,
            false
        )                                                           as is_holiday_season
    from days
    left join anchors on anchors.year = year(days.date)
    left join federal on federal.date = days.date

)

select
    *,
    case
        when retail_event is not null then retail_event
        when is_us_federal_holiday   then 'Feriado federal'
        when is_holiday_season       then 'Temporada navideña'
        else 'Día normal'
    end                                                             as day_type
from flagged
