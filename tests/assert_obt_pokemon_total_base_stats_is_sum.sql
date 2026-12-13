-- total_base_stats se calcula sobre las filas de int_pokeapi__pokemon_stats y las
-- 6 columnas se pivotean por separado. Si ambos caminos no coinciden, el pivot
-- perdió o duplicó alguna estadística.
-- Falla si devuelve filas.

select
    pokemon_id,
    pokemon_name,
    total_base_stats,
    hp + attack + defense + special_attack + special_defense + speed as pivoted_total
from {{ ref('obt_pokemon') }}
where total_base_stats is distinct from
      (hp + attack + defense + special_attack + special_defense + speed)
