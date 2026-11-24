{{ config(materialized='table') }}

-- Nightscout's created_at is UTC; stg_treatments casts it to a naive timestamp.
-- Treat it as UTC, then convert to local wall-clock time.
select
    treatment_id,
    event_type,
    event_at                                                                          as event_at_utc,
    (event_at at time zone 'UTC') at time zone '{{ var("local_timezone") }}'          as local_at,
    cast((event_at at time zone 'UTC') at time zone '{{ var("local_timezone") }}' as date) as event_date,
    insulin_units,
    carbs_g,
    duration_minutes,
    basal_rate_u_hr,
    is_automatic
from {{ ref('stg_treatments') }}