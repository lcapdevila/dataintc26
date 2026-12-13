-- pilot_count cuenta todos los pilotos que declara la nave y pilot_names solo
-- nombra a los que están cargados, así que nunca puede haber más nombres que
-- pilotos. Si pasa, el join con el puente está duplicando filas.
-- Falla si devuelve filas.

select
    starship_id,
    starship_name,
    pilot_count,
    pilot_names,
    len(string_split(pilot_names, ', ')) as named_pilots
from {{ ref('obt_starships') }}
where pilot_names is not null
  and len(string_split(pilot_names, ', ')) > pilot_count
