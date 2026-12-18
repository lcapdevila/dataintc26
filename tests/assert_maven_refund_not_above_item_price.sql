-- Un reembolso no puede superar el precio del ítem reembolsado.
-- Falla si devuelve filas.

select
    refunds.order_item_refund_id,
    refunds.refund_amount_usd,
    items.price_usd
from {{ ref('stg_maven__refunds') }} as refunds
inner join {{ ref('stg_maven__order_items') }} as items
    on items.order_item_id = refunds.order_item_id
where refunds.refund_amount_usd > items.price_usd
