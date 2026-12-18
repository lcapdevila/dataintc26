-- Performance por canal: una fila por mes, canal, fuente, campaña y dispositivo.
-- Guarda conteos y montos, no tasas: la conversión se calcula al agregar como
-- sum(sessions_with_order) / sum(sessions).

with sessions as (

    select * from {{ ref('stg_maven__sessions') }}

),

orders as (

    select * from {{ ref('stg_maven__orders') }}

)

select
    sessions.session_month,
    sessions.channel_group,
    sessions.utm_source,
    sessions.utm_campaign,
    sessions.device_type,
    count(*)                                        as sessions,
    count(orders.order_id)                          as orders,
    count(distinct orders.website_session_id)       as sessions_with_order,
    coalesce(sum(orders.price_usd), 0)              as revenue_usd,
    coalesce(sum(orders.margin_usd), 0)             as margin_usd
from sessions
left join orders on orders.website_session_id = sessions.website_session_id
group by all
