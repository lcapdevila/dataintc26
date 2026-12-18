-- Catálogo: 4 productos, con su fecha de lanzamiento.

with source as (

    select * from {{ source('maven_fuzzy_factory', 'products') }}

)

select
    product_id,
    product_name,
    cast(created_at as date)    as launched_on,
    _airbyte_extracted_at       as extracted_at
from source
