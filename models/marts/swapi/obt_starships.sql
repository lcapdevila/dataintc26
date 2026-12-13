-- OBT de naves: una fila por nave con su último snapshot, sus atributos y un
-- resumen de pilotos. Se construye sobre la estrella (enfoque híbrido): la
-- estrella es la base y la OBT es la capa de consumo para BI.
-- pilots[] no tiene tope, así que no se pivotea: queda como conteo + lista.

with latest_snapshot as (

    select *
    from {{ ref('fct_starships') }}
    qualify row_number() over (partition by starship_key order by date_key desc) = 1

),

pilot_names as (

    select
        bridge.starship_key,
        string_agg(characters.character_name, ', ' order by characters.character_id) as pilot_names
    from {{ ref('bridge_starship_pilot') }} as bridge
    inner join {{ ref('dim_character') }} as characters
        on characters.character_key = bridge.character_key
    where not characters.is_inferred
    group by bridge.starship_key

)

select
    -- identidad
    starships.starship_id,
    starships.starship_name,
    starships.model,
    starships.manufacturer,
    starships.starship_class,

    -- medidas
    snapshot.cost_in_credits,
    snapshot.length_m,
    snapshot.crew,
    snapshot.passengers,
    snapshot.cargo_capacity,
    snapshot.max_atmosphering_speed,
    snapshot.hyperdrive_rating,
    snapshot.mglt,
    snapshot.consumables_days,

    -- relaciones resumidas (pilot_count incluye pilotos no cargados;
    -- pilot_names solo nombra a los cargados)
    snapshot.film_count,
    snapshot.pilot_count,
    pilot_names.pilot_names,

    -- linaje
    snapshot.extracted_at,
    snapshot._airbyte_raw_id

from latest_snapshot as snapshot
inner join {{ ref('dim_starship') }} as starships
    on starships.starship_key = snapshot.starship_key
left join pilot_names
    on pilot_names.starship_key = snapshot.starship_key
