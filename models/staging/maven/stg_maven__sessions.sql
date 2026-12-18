-- Sesiones web: una fila por sesión.
-- channel_group resume utm_source, utm_campaign y http_referer en los canales que
-- usa Maven Fuzzy Factory. Sin UTM y sin referer es tráfico directo; sin UTM pero
-- con referer de un buscador es búsqueda orgánica.

with source as (

    select * from {{ source('maven_fuzzy_factory', 'website_sessions') }}

)

select
    website_session_id,
    cast(created_at as timestamp)                   as created_at,
    user_id,
    is_repeat_session = 1                           as is_repeat_session,
    coalesce(utm_source, 'none')                    as utm_source,
    coalesce(utm_campaign, 'none')                  as utm_campaign,
    utm_content,
    device_type,
    http_referer,
    case
        when utm_source is null and http_referer is null then 'direct_type_in'
        when utm_source is null                          then 'organic_search'
        when utm_source = 'socialbook'                   then 'paid_social'
        when utm_campaign = 'brand'                      then 'paid_brand'
        when utm_campaign = 'nonbrand'                   then 'paid_nonbrand'
        else 'other'
    end                                             as channel_group,
    cast(created_at as date)                        as session_date,
    cast(date_trunc('month', created_at) as date)   as session_month,
    _airbyte_extracted_at                           as extracted_at
from source
