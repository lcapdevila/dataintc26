-- Los totales de fct_daily_sales tienen que coincidir con staging: ingresos con las
-- órdenes y reembolsos con los reembolsos. Detecta días perdidos o duplicados al
-- unir las tres fuentes (hay reembolsos posteriores a la última sesión).
-- Falla si devuelve filas.

with daily as (
    select sum(revenue_usd) as revenue_usd, sum(refund_amount_usd) as refund_amount_usd
    from {{ ref('fct_daily_sales') }}
),

orders as (
    select sum(price_usd) as revenue_usd from {{ ref('stg_maven__orders') }}
),

refunds as (
    select sum(refund_amount_usd) as refund_amount_usd from {{ ref('stg_maven__refunds') }}
)

select
    daily.revenue_usd       as daily_revenue,
    orders.revenue_usd      as orders_revenue,
    daily.refund_amount_usd as daily_refunds,
    refunds.refund_amount_usd as refunds_total
from daily, orders, refunds
where daily.revenue_usd is distinct from orders.revenue_usd
   or daily.refund_amount_usd is distinct from refunds.refund_amount_usd
