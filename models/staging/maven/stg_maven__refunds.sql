-- Reembolsos: una fila por ítem reembolsado.

with source as (

    select * from {{ source('maven_fuzzy_factory', 'order_item_refunds') }}

)

select
    order_item_refund_id,
    cast(created_at as timestamp)               as created_at,
    order_item_id,
    order_id,
    cast(refund_amount_usd as decimal(10, 2))   as refund_amount_usd,
    cast(created_at as date)                    as refund_date,
    _airbyte_extracted_at                       as extracted_at
from source
