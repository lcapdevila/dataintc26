-- Estrella · ¿Qué naves pilotó cada personaje y cuánto vale esa flota?
-- Compilar con: dbt compile --select flota_por_personaje

select
    characters.character_name,
    count(*)                                    as starships,
    string_agg(starships.starship_name, ', ')   as starship_names,
    sum(facts.cost_in_credits)                  as fleet_cost
from {{ ref('bridge_starship_pilot') }} as bridge
inner join {{ ref('dim_character') }} as characters
    on characters.character_key = bridge.character_key
inner join {{ ref('fct_starships') }} as facts
    on facts.starship_key = bridge.starship_key
inner join {{ ref('dim_starship') }} as starships
    on starships.starship_key = facts.starship_key
where facts.date_key = (select max(date_key) from {{ ref('fct_starships') }})
  and not characters.is_inferred
group by characters.character_name
order by fleet_cost desc nulls last
