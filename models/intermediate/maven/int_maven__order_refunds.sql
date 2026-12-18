-- Reembolsos agregados por orden: una orden puede tener varios ítems reembolsados.

select
    order_id,
    count(*)                    as refunded_items,
    sum(refund_amount_usd)      as refund_amount_usd
from {{ ref('stg_maven__refunds') }}
group by order_id
