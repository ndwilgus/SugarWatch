{{ config(materialized='table') }}

-- One row per day: the standard consensus glucose metrics.
--
-- Thresholds follow the international consensus on time in range (Battelino
-- et al., 2019), which is what clinicians actually report against, so these
-- numbers are comparable to what a Dexcom or Libre report would show.

with readings as (

    select
        -- Convert to local wall-clock time *before* truncating to a date.
        -- Casting a UTC instant straight to a date would put an 8pm MDT
        -- reading on the following day.
        cast(reading_at at time zone '{{ var("local_timezone") }}' as date)
            as reading_date,
        glucose_mg_dl
    from {{ ref('stg_entries') }}
    where glucose_mg_dl is not null

), daily as (

    select
        reading_date,
        count(*)                    as reading_count,
        avg(glucose_mg_dl)          as mean_glucose_mg_dl,
        median(glucose_mg_dl)       as median_glucose_mg_dl,
        stddev_samp(glucose_mg_dl)  as stddev_glucose_mg_dl,
        min(glucose_mg_dl)          as min_glucose_mg_dl,
        max(glucose_mg_dl)          as max_glucose_mg_dl,

        count(*) filter (where glucose_mg_dl < 54)                          as very_low_count,
        count(*) filter (where glucose_mg_dl >= 54  and glucose_mg_dl < 70) as low_count,
        count(*) filter (where glucose_mg_dl >= 70  and glucose_mg_dl <= 180) as in_range_count,
        count(*) filter (where glucose_mg_dl > 180  and glucose_mg_dl <= 250) as high_count,
        count(*) filter (where glucose_mg_dl > 250)                         as very_high_count

    from readings
    group by reading_date

)

select
    reading_date,
    reading_count,

    -- A CGM sampling every five minutes yields 288 readings in a full day.
    -- Anything well below that means sensor warmup, a gap, or a failed
    -- extraction -- and every percentage below should be read in that light,
    -- which is why this sits next to them rather than buried in a test.
    round(reading_count / 288.0 * 100, 1)   as sensor_coverage_pct,

    round(mean_glucose_mg_dl, 1)            as mean_glucose_mg_dl,
    median_glucose_mg_dl,
    round(stddev_glucose_mg_dl, 1)          as stddev_glucose_mg_dl,
    min_glucose_mg_dl,
    max_glucose_mg_dl,

    -- Coefficient of variation: the standard stability measure. Below 36% is
    -- the consensus target for stable glucose.
    round(stddev_glucose_mg_dl / nullif(mean_glucose_mg_dl, 0) * 100, 1)
                                            as coefficient_of_variation_pct,

    -- Glucose Management Indicator: estimated A1c from mean glucose.
    round(3.31 + 0.02392 * mean_glucose_mg_dl, 2) as gmi_pct,

    round(very_low_count  / reading_count * 100, 1) as pct_very_low,
    round(low_count       / reading_count * 100, 1) as pct_low,
    round(in_range_count  / reading_count * 100, 1) as pct_in_range,
    round(high_count      / reading_count * 100, 1) as pct_high,
    round(very_high_count / reading_count * 100, 1) as pct_very_high

from daily
order by reading_date
