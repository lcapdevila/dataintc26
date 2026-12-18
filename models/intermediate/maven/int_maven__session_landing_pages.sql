-- Una fila por sesión con su página de entrada y cuántas páginas vio.
-- Una sesión con una sola pageview es un rebote (bounce).

with pageviews as (

    select * from {{ ref('stg_maven__pageviews') }}

)

select
    website_session_id,
    arg_min(pageview_url, website_pageview_id)  as landing_page,
    count(*)                                    as pageview_count,
    count(*) = 1                                as is_bounce
from pageviews
group by website_session_id
