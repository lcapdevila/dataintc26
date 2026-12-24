-- Ventas diarias: una fila por día con sesiones, órdenes, ingresos y reembolsos.
-- Las órdenes y los reembolsos se cuentan en el día en que ocurren. Los días salen
-- de las tres fuentes: hay reembolsos posteriores a la última sesión del dataset.
-- La conversión se calcula como sum(orders) / sum(sessions) al agregar; no se
-- guarda una tasa por día para evitar promediar tasas. Cada día lleva su tipo según
-- el calendario comercial de EE.UU. (feriados de Nager.Date).

with sessions as (

    select session_date as date, count(*) as sessions
    from {{ ref('stg_maven__sessions') }}
    group by 1

),

orders as (

    select
        order_date              as date,
        count(*)                as orders,
        sum(items_purchased)    as items_sold,
        sum(price_usd)          as revenue_usd,
        sum(cogs_usd)           as cogs_usd,
        sum(margin_usd)         as margin_usd
    from {{ ref('stg_maven__orders') }}
    group by 1

),

refunds as (

    select refund_date as date, count(*) as refunded_items, sum(refund_amount_usd) as refund_amount_usd
    from {{ ref('stg_maven__refunds') }}
    group by 1

),

all_days as (

    select date from sessions
    union
    select date from orders
    union
    select date from refunds

),

daily as (

    select
        dates.date_key,
        all_days.date,
        coalesce(sessions.sessions, 0)                      as sessions,
        coalesce(orders.orders, 0)                          as orders,
        coalesce(orders.items_sold, 0)                      as items_sold,
        coalesce(orders.revenue_usd, 0)                     as revenue_usd,
        coalesce(orders.cogs_usd, 0)                        as cogs_usd,
        coalesce(orders.margin_usd, 0)                      as margin_usd,
        coalesce(refunds.refunded_items, 0)                 as refunded_items,
        coalesce(refunds.refund_amount_usd, 0)              as refund_amount_usd,
        coalesce(orders.revenue_usd, 0)
            - coalesce(refunds.refund_amount_usd, 0)        as net_revenue_usd,
        dates.is_weekend,
        coalesce(calendar.is_us_federal_holiday, false)     as is_us_federal_holiday,
        calendar.us_holiday_name,
        calendar.retail_event,
        coalesce(calendar.is_holiday_season, false)         as is_holiday_season,
        coalesce(calendar.day_type, 'Día normal')           as day_type
    from all_days
    left join sessions on sessions.date = all_days.date
    left join orders   on orders.date = all_days.date
    left join refunds  on refunds.date = all_days.date
    left join {{ ref('dim_date') }} as dates on dates.date = all_days.date
    left join {{ ref('int_nager__holiday_calendar') }} as calendar on calendar.date = all_days.date

),

baseline as (

    -- Línea base de cada día: el promedio de los días normales (sin feriado ni
    -- evento, fuera de la temporada navideña) del mismo día de la semana, de 1 a 4
    -- semanas antes y después. Mide el efecto de un feriado sin que lo distorsione el
    -- crecimiento del negocio ni la estacionalidad semanal.
    select
        target.date,
        avg(reference.revenue_usd)  as baseline_revenue_usd,
        avg(reference.sessions)     as baseline_sessions
    from daily as target
    inner join daily as reference
        on  reference.day_type = 'Día normal'
        and reference.sessions > 0
        and isodow(reference.date) = isodow(target.date)
        and abs(reference.date - target.date) between 7 and 28
    group by 1

)

select
    daily.*,
    round(baseline.baseline_revenue_usd, 2)     as baseline_revenue_usd,
    round(baseline.baseline_sessions, 1)        as baseline_sessions
from daily
left join baseline on baseline.date = daily.date
