{{ config(materialized='table') }}

select
    entry_id,
    reading_at,
    reading_at at time zone '{{ var("local_timezone") }}'                as local_at,
    cast(reading_at at time zone '{{ var("local_timezone") }}' as date)  as reading_date,
    glucose_mg_dl
from {{ ref('stg_entries') }}
where glucose_mg_dl is not null