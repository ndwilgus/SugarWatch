{{ config(materialized='view') }}

-- CGM readings, one row per reading. Typed, renamed, and deduplicated;
-- otherwise a faithful 1:1 view of what Nightscout returned.

{%- set entry_columns %}
    '_id': 'VARCHAR',
    'sgv': 'BIGINT',
    'date': 'BIGINT',
    -- dlt "variant" column: from 2026-05 the uploader sends `date` with
    -- fractional milliseconds, and dlt routes non-integer values here rather
    -- than into the BIGINT `date` column.
    'date▶v_double': 'DOUBLE',
    'trend▶v_text': 'VARCHAR',
    'dateString': 'VARCHAR',
    'trend': 'BIGINT',
    'direction': 'VARCHAR',
    'device': 'VARCHAR',
    'type': 'VARCHAR',
    'utcOffset': 'BIGINT',
    'sysTime': 'VARCHAR'
{%- endset %}

with current_load as (

    select
        *,
        _dlt_load_id as load_id
    from {{ read_raw('entries', entry_columns ~ ", '_dlt_load_id': 'VARCHAR'") }}

), legacy_load as (

{% if var('include_legacy') %}
    select
        *,
        -- Sorts below every dlt load, so a reading captured both before and
        -- after the migration resolves to the newer copy.
        '0' as load_id
    from {{ read_legacy('entries', entry_columns) }}
{% else %}
    select * from current_load where false
{% endif %}

), combined as (

    select * from current_load
    union all by name
    select * from legacy_load

)

select
    _id                             as entry_id,
    -- sgv = 0 is the sensor's "no value" placeholder (it arrives with
    -- direction 'NOT COMPUTABLE'), not a reading. Only exactly 0 is nulled, so
    -- assert_glucose_in_physiological_range still catches real unit bugs.
    nullif(sgv, 0)                  as glucose_mg_dl,

    -- `date` is epoch milliseconds and is the authoritative instant.
    -- `dateString` and `sysTime` disagree about timezone across uploaders,
    -- so they are deliberately not used to build the timestamp.
    to_timestamp(coalesce("date", "date▶v_double") / 1000.0) as reading_at,

    trend                           as trend_code,
    coalesce(nullif(direction, 'NONE'), "trend▶v_text") as trend_direction,
    device                          as device,
    "type"                          as entry_type,
    utcOffset                       as utc_offset_minutes

from combined

-- Extraction windows overlap on purpose, so the same reading lands in several
-- files. This is where that is resolved; schema.yml asserts it worked.
qualify row_number() over (
    partition by _id
    order by load_id desc
) = 1
