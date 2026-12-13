-- Puente entre naves y pilotos (muchos a muchos).
-- Ojo: sumar medidas de fct_starships después de cruzar este puente repite cada
-- nave una vez por piloto.

select
    {{ dbt_utils.generate_surrogate_key(['starship_id']) }}  as starship_key,
    {{ dbt_utils.generate_surrogate_key(['character_id']) }} as character_key,
    declared_by_starship,
    declared_by_character
from {{ ref('int_swapi__starship_pilots') }}
