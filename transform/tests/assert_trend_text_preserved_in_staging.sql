with raw_text_trend as (
    select distinct
        _id,
        "trend▶v_text" as raw_trend_text
    from {{ read_raw('entries', "'_id': 'VARCHAR', 'trend▶v_text': 'VARCHAR'") }}
    where "trend▶v_text" is not null
)
select
    r._id,
    r.raw_trend_text,
    s.trend_direction
from raw_text_trend r
join {{ ref('stg_entries') }} s
    on s.entry_id = r._id
where s.trend_direction is null
or s.trend_direction = 'NONE'