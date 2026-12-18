-- Ventas diarias: una fila por día con sesiones, órdenes, ingresos y reembolsos.
-- Las órdenes y los reembolsos se cuentan en el día en que ocurren. Los días salen
-- de las tres fuentes: hay reembolsos posteriores a la última sesión del dataset.
-- La conversión se calcula como sum(orders) / sum(sessions) al agregar; no se
-- guarda una tasa por día para evitar promediar tasas.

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

)

select
    dates.date_key,
    all_days.date,
    coalesce(sessions.sessions, 0)              as sessions,
    coalesce(orders.orders, 0)                  as orders,
    coalesce(orders.items_sold, 0)              as items_sold,
    coalesce(orders.revenue_usd, 0)             as revenue_usd,
    coalesce(orders.cogs_usd, 0)                as cogs_usd,
    coalesce(orders.margin_usd, 0)              as margin_usd,
    coalesce(refunds.refunded_items, 0)         as refunded_items,
    coalesce(refunds.refund_amount_usd, 0)      as refund_amount_usd,
    coalesce(orders.revenue_usd, 0)
        - coalesce(refunds.refund_amount_usd, 0) as net_revenue_usd
from all_days
left join sessions on sessions.date = all_days.date
left join orders   on orders.date = all_days.date
left join refunds  on refunds.date = all_days.date
left join {{ ref('dim_date') }} as dates on dates.date = all_days.date
