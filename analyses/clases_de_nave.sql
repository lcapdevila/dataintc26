-- OBT · ¿Qué clases de nave son más caras y más rápidas?
-- Compilar con: dbt compile --select clases_de_nave

select
    starship_class,
    count(*)                        as starships,
    avg(cost_in_credits)            as avg_cost,
    max(max_atmosphering_speed)     as max_speed
from {{ ref('obt_starships') }}
group by starship_class
order by avg_cost desc nulls last
