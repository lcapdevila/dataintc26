-- Páginas vistas: una fila por pageview (≈1,2 millones).

with source as (

    select * from {{ source('maven_fuzzy_factory', 'website_pageviews') }}

)

select
    website_pageview_id,
    cast(created_at as timestamp)   as created_at,
    website_session_id,
    pageview_url,
    _airbyte_extracted_at           as extracted_at
from source
