{{ config(materialized='view') }}

-- One row per Loop override (Temporary Override event): when it ran, what it
-- was called, and the correction range it set. Times stay in UTC here;
-- local-time conversion is a mart concern.

with ranges as (

    -- Pivot [low, high] list rows into columns.
    select
        treatment_id,
        max(case when list_index = 0 then glucose_mg_dl end) as target_low_mg_dl,
        max(case when list_index = 1 then glucose_mg_dl end) as target_high_mg_dl
    from {{ ref('stg_treatment_correction_ranges') }}
    group by treatment_id

)

select
    t.treatment_id,
    t.reason                                                   as override_name,
    t.event_at                                                 as started_at,
    t.duration_minutes,
    t.event_at + to_minutes(cast(t.duration_minutes as bigint)) as ended_at,
    r.target_low_mg_dl,
    r.target_high_mg_dl
from {{ ref('stg_treatments') }} t
left join ranges r
    on r.treatment_id = t.treatment_id
where t.event_type = 'Temporary Override'