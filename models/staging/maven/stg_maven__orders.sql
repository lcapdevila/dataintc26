-- Órdenes: una fila por orden, con el margen bruto antes de reembolsos.

with source as (

    select * from {{ source('maven_fuzzy_factory', 'orders') }}

)

select
    order_id,
    cast(created_at as timestamp)                   as created_at,
    website_session_id,
    user_id,
    primary_product_id,
    items_purchased,
    cast(price_usd as decimal(10, 2))               as price_usd,
    cast(cogs_usd as decimal(10, 2))                as cogs_usd,
    cast(price_usd - cogs_usd as decimal(10, 2))    as margin_usd,
    cast(created_at as date)                        as order_date,
    cast(date_trunc('month', created_at) as date)   as order_month,
    _airbyte_extracted_at                           as extracted_at
from source
