-- Performance por producto: una fila por producto, contando todas sus ventas
-- (como producto principal o como venta cruzada) y sus reembolsos.

with items as (

    select * from {{ ref('stg_maven__order_items') }}

),

refunds as (

    select
        items.product_id,
        count(*)                            as refunded_items,
        sum(refunds.refund_amount_usd)      as refund_amount_usd
    from {{ ref('stg_maven__refunds') }} as refunds
    inner join items on items.order_item_id = refunds.order_item_id
    group by items.product_id

),

sales as (

    select
        product_id,
        count(*)                                    as units_sold,
        count(*) filter (where is_primary_item)     as units_as_primary,
        count(*) filter (where not is_primary_item) as units_as_cross_sell,
        sum(price_usd)                              as revenue_usd,
        sum(cogs_usd)                               as cogs_usd,
        sum(margin_usd)                             as margin_usd
    from items
    group by product_id

)

select
    products.product_id,
    products.product_name,
    products.launched_on,
    sales.units_sold,
    sales.units_as_primary,
    sales.units_as_cross_sell,
    sales.revenue_usd,
    sales.cogs_usd,
    sales.margin_usd,
    coalesce(refunds.refunded_items, 0)     as refunded_items,
    coalesce(refunds.refund_amount_usd, 0)  as refund_amount_usd
from {{ ref('stg_maven__products') }} as products
left join sales   on sales.product_id = products.product_id
left join refunds on refunds.product_id = products.product_id
