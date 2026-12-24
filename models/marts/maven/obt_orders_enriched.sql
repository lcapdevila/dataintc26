-- OBT de órdenes: una fila por orden con el contexto de la sesión, el producto
-- principal, los ítems, los reembolsos y el calendario comercial de EE.UU. (feriados
-- de Nager.Date). Es la tabla base del dashboard.

with orders as (

    select * from {{ ref('stg_maven__orders') }}

),

sessions as (

    select * from {{ ref('stg_maven__sessions') }}

),

landing_pages as (

    select * from {{ ref('int_maven__session_landing_pages') }}

),

products as (

    select * from {{ ref('stg_maven__products') }}

),

items as (

    select
        order_id,
        count(*)                                        as item_count,
        count(*) filter (where not is_primary_item)     as cross_sell_items
    from {{ ref('stg_maven__order_items') }}
    group by order_id

),

refunds as (

    select * from {{ ref('int_maven__order_refunds') }}

),

calendar as (

    select * from {{ ref('int_nager__holiday_calendar') }}

)

select
    -- orden
    orders.order_id,
    orders.created_at,
    orders.order_date,
    orders.order_month,
    orders.user_id,

    -- medidas (USD)
    orders.price_usd,
    orders.cogs_usd,
    orders.margin_usd,
    coalesce(refunds.refund_amount_usd, 0)                      as refund_amount_usd,
    orders.price_usd - coalesce(refunds.refund_amount_usd, 0)   as net_revenue_usd,

    -- ítems
    orders.items_purchased,
    items.item_count,
    items.cross_sell_items,
    items.cross_sell_items > 0                                  as has_cross_sell,
    coalesce(refunds.refunded_items, 0)                         as refunded_items,
    refunds.order_id is not null                                as has_refund,

    -- producto principal
    orders.primary_product_id,
    products.product_name                                       as primary_product_name,

    -- sesión de origen
    orders.website_session_id,
    sessions.channel_group,
    sessions.utm_source,
    sessions.utm_campaign,
    sessions.device_type,
    sessions.is_repeat_session,
    landing_pages.landing_page,

    -- calendario comercial de EE.UU. (segunda fuente: Nager.Date)
    coalesce(calendar.is_us_federal_holiday, false)            as is_us_federal_holiday,
    calendar.us_holiday_name,
    calendar.retail_event,
    coalesce(calendar.is_holiday_season, false)                as is_holiday_season,
    coalesce(calendar.day_type, 'Día normal')                  as day_type,

    -- segmentación
    case
        when orders.price_usd >= 100 then 'High Value'
        when orders.price_usd >= 50  then 'Medium Value'
        else 'Low Value'
    end                                                         as order_tier

from orders
left join sessions      on sessions.website_session_id = orders.website_session_id
left join landing_pages on landing_pages.website_session_id = orders.website_session_id
left join products      on products.product_id = orders.primary_product_id
left join items         on items.order_id = orders.order_id
left join refunds       on refunds.order_id = orders.order_id
left join calendar      on calendar.date = orders.order_date
