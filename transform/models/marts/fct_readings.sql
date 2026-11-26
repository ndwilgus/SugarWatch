{{ config(materialized='table') }}

-- One row per sensor reading. Where two sensors were worn at once (see seed
-- sensor_overlaps), both are kept and labelled; is_primary_sensor marks the
-- one that should feed daily metrics, so nothing downstream double-counts.

select
    e.entry_id,
    e.reading_at,
    e.reading_at at time zone '{{ var("local_timezone") }}'                as local_at,
    cast(e.reading_at at time zone '{{ var("local_timezone") }}' as date)  as reading_date,
    e.glucose_mg_dl,
    o.sensor,
    coalesce(o.is_primary, true)                                          as is_primary_sensor
from {{ ref('stg_entries') }} e
left join {{ ref('sensor_overlaps') }} o
    on  e.reading_at >= o.starts_at
    and e.reading_at <  o.ends_at
    and e.has_integer_date = o.has_integer_date
where e.glucose_mg_dl is not null
