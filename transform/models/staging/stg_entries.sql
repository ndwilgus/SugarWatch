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

), typed as (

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
    utcOffset                       as utc_offset_minutes,

    -- Which uploader's copy this is: picks the survivor below, and tells
    -- sensors apart where two were worn at once (seed sensor_overlaps).
    "date" is not null              as has_integer_date

from combined

-- Extraction windows overlap on purpose, so the same reading lands in several
-- files. This is where that is resolved; schema.yml asserts it worked.
qualify row_number() over (
    partition by _id
    order by load_id desc
) = 1

-- The same reading can be posted more than once under different `_id`s, so
-- the dedupe above misses it. Since 2026-05 a second uploader posts every
-- reading a few seconds off the first, with `date` as fractional ms (landing
-- in `date▶v_double`), and at the sensor limits it can disagree on value
-- (400/401, 39/40). There are also occasional plain double-POSTs.
--
-- The sensor reads every ~5 minutes, so readings from one device less than
-- 2 minutes apart are copies of one reading. Chain them into groups by the
-- gap to the previous reading (not fixed clock buckets, which split copies
-- that straddle a boundary) and keep one per group.
), gaps as (

    select
        *,
        coalesce(
            reading_at - lag(reading_at) over (
                partition by device order by reading_at, entry_id
            ),
            interval 2 minute
        ) >= interval 2 minute      as starts_group
    from typed

), grouped as (

    select
        *,
        sum(starts_group::int) over (
            partition by device
            order by reading_at, entry_id
            rows unbounded preceding
        )                           as group_id
    from gaps

)

select * exclude (starts_group, group_id)
from grouped
-- Survivor: a copy with a value, then the whole-ms uploader's copy (more
-- precise, and consistent with the history before 2026-05), then the earliest.
qualify row_number() over (
    partition by device, group_id
    order by
        glucose_mg_dl is null,
        not has_integer_date,
        reading_at,
        entry_id
) = 1
