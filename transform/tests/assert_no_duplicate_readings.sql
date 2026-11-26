-- The same reading can be posted more than once under different `_id`s, a
-- few seconds apart. stg_entries collapses readings from one device that are
-- less than 2 minutes apart; this fails if any slip through.
select
    device,
    reading_at,
    prev_reading_at
from (
    select
        device,
        reading_at,
        lag(reading_at) over (partition by device order by reading_at) as prev_reading_at
    from {{ ref('stg_entries') }}
)
where reading_at - prev_reading_at < interval 2 minute
