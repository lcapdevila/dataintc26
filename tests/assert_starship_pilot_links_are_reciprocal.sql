-- Cuando los dos extremos de un vínculo nave ↔ piloto están cargados, SWAPI lo
-- declara en ambos lados (starships.pilots y people.starships). Un vínculo que
-- aparece de un solo lado indica datos inconsistentes en la fuente o un error al
-- desanidar los arrays en int_swapi__starship_pilots.
-- Falla si devuelve filas.

select
    starship_id,
    character_id,
    declared_by_starship,
    declared_by_character
from {{ ref('int_swapi__starship_pilots') }}
where is_starship_loaded
  and is_character_loaded
  and not (declared_by_starship and declared_by_character)
