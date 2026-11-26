-- tests/assert_sensor_coverage_plausible.sql
-- A CGM can't produce more than ~288 readings a day. Coverage well over 100%
-- means duplicated or double-sourced readings.
select reading_date, reading_count, sensor_coverage_pct
from {{ ref('daily_glucose_stats') }}
where sensor_coverage_pct > 105