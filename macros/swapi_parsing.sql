{#
    Helpers para limpiar SWAPI, que entrega todos los campos como texto.
#}

{# Id numérico al final de una URL: 'https://swapi.dev/api/people/1/' → 1 #}
{% macro swapi_id_from_url(column_name) -%}
    try_cast(regexp_extract({{ column_name }}, '/([0-9]+)/?$', 1) as integer)
{%- endmacro %}


{#
    Texto → número. Toma el último número del texto:
      '1,600' → 1600 · '1000km' → 1000 · '30-165' → 165 (límite superior del rango)
      'unknown' / 'n/a' / 'none' → NULL
#}
{% macro swapi_number(column_name, data_type='double') -%}
    cast(
        try_cast(
            nullif(regexp_extract(replace({{ column_name }}, ',', ''), '([0-9]+(\.[0-9]+)?)[^0-9]*$', 1), '')
            as double
        ) as {{ data_type }}
    )
{%- endmacro %}


{# Duración → días: '1 week' → 7 · '2 months' → 60 · '1 year' → 365 · 'unknown' → NULL #}
{% macro swapi_duration_to_days(column_name) -%}
    try_cast(regexp_extract(lower({{ column_name }}), '([0-9]+(\.[0-9]+)?)', 1) as double)
    * case regexp_extract(lower({{ column_name }}), '(hour|day|week|month|year)', 1)
        when 'hour'  then 1.0 / 24
        when 'day'   then 1
        when 'week'  then 7
        when 'month' then 30
        when 'year'  then 365
      end
{%- endmacro %}
