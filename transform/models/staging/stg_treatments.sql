{{ config(materialized='view') }}

-- Insulin, carbs, and device events -- one row per event, whatever its type.
--
-- Every event type in Nightscout arrives through the same endpoint with a
-- different field set, so most columns here are NULL for most rows. That is
-- expected and is not flattened away at this layer: splitting events into
-- boluses / carbs / basals is a modelling decision, and it belongs in
-- intermediate/, downstream of this faithful view.

{%- set treatment_columns %}
    '_id': 'VARCHAR',
    'eventType': 'VARCHAR',
    'created_at': 'VARCHAR',
    'timestamp': 'VARCHAR',
    'insulin': 'DOUBLE',
    'carbs': 'DOUBLE',
    'protein': 'DOUBLE',
    'fat': 'DOUBLE',
    'duration': 'DOUBLE',
    'absolute': 'DOUBLE',
    'rate': 'DOUBLE',
    'percent': 'DOUBLE',
    'temp': 'VARCHAR',
    'insulinType': 'VARCHAR',
    'automatic': 'BOOLEAN',
    'enteredBy': 'VARCHAR',
    'notes': 'VARCHAR',
    'reason': 'VARCHAR',
    'glucose': 'DOUBLE',
    'glucoseType': 'VARCHAR',
    'utcOffset': 'BIGINT',
    'syncIdentifier': 'VARCHAR'
{%- endset %}

with current_load as (

    select
        *,
        _dlt_load_id as load_id
    from {{ read_raw('treatments', treatment_columns ~ ", '_dlt_load_id': 'VARCHAR'") }}

), legacy_load as (

{% if var('include_legacy') %}
    select
        *,
        '0' as load_id
    from {{ read_legacy('treatments', treatment_columns) }}
{% else %}
    select * from current_load where false
{% endif %}

), combined as (

    select * from current_load
    union all by name
    select * from legacy_load

)

select
    _id                                     as treatment_id,
    eventType                               as event_type,

    -- `created_at` is present on every event type; `timestamp` is not. Where
    -- both exist they agree, so created_at is the safe single source.
    cast(created_at as timestamp)            as event_at,

    insulin                                 as insulin_units,
    carbs                                   as carbs_g,
    protein                                 as protein_g,
    fat                                     as fat_g,

    -- Minutes. Non-null only for interval events (temp basals, suspends),
    -- which is what makes those events intervals rather than points.
    duration                                as duration_minutes,

    -- Temp basal delivery rate in units/hour. `absolute` is the resolved rate;
    -- `percent` expresses the same thing relative to the scheduled basal.
    absolute                                as basal_rate_u_hr,
    percent                                 as basal_percent,
    temp                                    as basal_temp_kind,
    rate                                    as rate,

    insulinType                             as insulin_type,
    automatic                               as is_automatic,
    enteredBy                               as entered_by,
    notes                                   as notes,
    reason                                  as reason,
    glucose                                 as fingerstick_mg_dl,
    glucoseType                             as fingerstick_source,
    utcOffset                               as utc_offset_minutes

from combined

qualify row_number() over (
    partition by _id
    order by load_id desc
) = 1
