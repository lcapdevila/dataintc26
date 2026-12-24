{# Bloques de documentación reutilizables. Se referencian desde los .yml con doc('nombre'). #}

{% docs airbyte_raw_id %}
Identificador único que Airbyte asigna a cada registro cargado. Permite rastrear cualquier fila hasta la tabla cruda.
{% enddocs %}

{% docs extracted_at %}
Momento en que Airbyte extrajo el registro de la API (`_airbyte_extracted_at`). Es la referencia temporal de los snapshots.
{% enddocs %}

{% docs starship_id %}
Id natural de la nave en SWAPI, tomado del último segmento de su URL (`https://swapi.dev/api/starships/12/` → 12).
{% enddocs %}

{% docs character_id %}
Id natural del personaje en SWAPI, tomado del último segmento de su URL (`https://swapi.dev/api/people/1/` → 1).
{% enddocs %}

{% docs pokemon_id %}
Id del Pokémon en PokeAPI (número de la Pokédex nacional).
{% enddocs %}

{% docs starship_key %}
Clave sustituta de la nave: hash MD5 de `starship_id` generado con `dbt_utils.generate_surrogate_key`.
{% enddocs %}

{% docs character_key %}
Clave sustituta del personaje: hash MD5 de `character_id` generado con `dbt_utils.generate_surrogate_key`.
{% enddocs %}

{% docs date_key %}
Clave de fecha en formato entero AAAAMMDD (por ejemplo 20261212). Referencia a `dim_date`.
{% enddocs %}

{% docs is_inferred %}
`true` si el registro es un **miembro inferido**: está referenciado por otra entidad, pero su página no se sincronizó (la sync de SWAPI trae solo la primera página de cada endpoint). Solo tiene el id; el resto de los atributos queda en NULL hasta la próxima sync completa.
{% enddocs %}

{% docs starship_class %}
Clase de nave en minúsculas (`starfighter`, `corvette`...). Se normaliza para que agrupar no duplique clases por diferencias de mayúsculas.
{% enddocs %}

{% docs cost_in_credits %}
Costo en créditos galácticos. NULL cuando SWAPI informa `unknown`.
{% enddocs %}

{% docs length_m %}
Largo de la nave en metros (`1,600` → 1600).
{% enddocs %}

{% docs crew %}
Tripulación necesaria. En rangos como `30-165` se guarda el límite superior.
{% enddocs %}

{% docs passengers %}
Capacidad de pasajeros. NULL cuando SWAPI informa `n/a` o `unknown`.
{% enddocs %}

{% docs cargo_capacity %}
Capacidad de carga en kilos.
{% enddocs %}

{% docs max_atmosphering_speed %}
Velocidad máxima en atmósfera (`1000km` → 1000). NULL en naves que no operan en atmósfera (`n/a`).
{% enddocs %}

{% docs hyperdrive_rating %}
Clase del hiperimpulsor; cuanto menor, más rápido el salto al hiperespacio.
{% enddocs %}

{% docs mglt %}
Megaluz por hora (MGLT): velocidad máxima en el espacio.
{% enddocs %}

{% docs consumables_days %}
Autonomía de víveres en días (1 week = 7, 1 month = 30, 1 year = 365).
{% enddocs %}

{% docs film_count %}
Cantidad de películas en las que aparece (largo del array `films`).
{% enddocs %}

{% docs pilot_count %}
Cantidad de pilotos que declara la nave en `pilots[]`, estén cargados o no.
{% enddocs %}

{# ── Maven Fuzzy Factory ──────────────────────────────────────────────────── #}

{% docs website_session_id %}
Id de la sesión web en la base de origen.
{% enddocs %}

{% docs order_id %}
Id de la orden en la base de origen.
{% enddocs %}

{% docs channel_group %}
Canal de adquisición: `paid_nonbrand` y `paid_brand` (búsqueda paga según la campaña), `paid_social` (socialbook), `organic_search` (sin UTM pero con referer de un buscador) y `direct_type_in` (sin UTM ni referer).
{% enddocs %}

{% docs utm_source %}
Fuente UTM de la sesión (`gsearch`, `bsearch`, `socialbook`); `none` cuando la sesión no trae UTM.
{% enddocs %}

{% docs utm_campaign %}
Campaña UTM (`nonbrand`, `brand`, `pilot`, `desktop_targeted`); `none` cuando la sesión no trae UTM.
{% enddocs %}

{% docs device_type %}
Dispositivo de la sesión: `desktop` o `mobile`.
{% enddocs %}

{% docs price_usd %}
Precio cobrado en USD, antes de reembolsos.
{% enddocs %}

{% docs cogs_usd %}
Costo de la mercadería vendida (COGS) en USD.
{% enddocs %}

{% docs margin_usd %}
Margen bruto en USD: `price_usd - cogs_usd`, antes de reembolsos.
{% enddocs %}

{% docs refund_amount_usd %}
Monto reembolsado en USD.
{% enddocs %}

{% docs is_us_federal_holiday %}
`true` si el día es feriado en todo EE.UU. según Nager.Date (en 2012–2015, 10 por año). Si el feriado cae en fin de semana, se marca el día hábil en que se observa.
{% enddocs %}

{% docs us_holiday_name %}
Nombre del feriado federal de EE.UU. ese día (Thanksgiving Day, Christmas Day...); nulo si no es feriado.
{% enddocs %}

{% docs retail_event %}
Evento de retail derivado de Thanksgiving: `Black Friday` (el viernes siguiente) o `Cyber Monday` (el lunes siguiente); nulo el resto de los días.
{% enddocs %}

{% docs is_holiday_season %}
`true` durante la temporada de compras navideña de EE.UU.: de Black Friday a Nochebuena.
{% enddocs %}

{% docs day_type %}
Tipo de día para comparar ventas, en este orden de prioridad: `Black Friday`, `Cyber Monday`, `Feriado federal`, `Temporada navideña` o `Día normal`.
{% enddocs %}
