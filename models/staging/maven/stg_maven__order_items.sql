-- Ítems de cada orden: una fila por producto vendido.

with source as (

    select * from {{ source('maven_fuzzy_factory', 'order_items') }}

)

select
    order_item_id,
    cast(created_at as timestamp)                   as created_at,
    order_id,
    product_id,
    is_primary_item = 1                             as is_primary_item,
    cast(price_usd as decimal(10, 2))               as price_usd,
    cast(cogs_usd as decimal(10, 2))                as cogs_usd,
    cast(price_usd - cogs_usd as decimal(10, 2))    as margin_usd,
    _airbyte_extracted_at                           as extracted_at
from source
