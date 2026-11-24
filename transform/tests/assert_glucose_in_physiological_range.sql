-- Catches the single most likely units bug in this dataset: mmol/L values
-- landing in a column that the rest of the pipeline reads as mg/dL. A real
-- mg/dL reading essentially never falls below 20, and mmol/L values top out
-- around 30, so anything in single digits means the units are wrong rather
-- than the person being in danger.
--
-- Returns offending rows; dbt fails the test if any come back.

select
    entry_id,
    reading_at,
    glucose_mg_dl
from {{ ref('stg_entries') }}
where glucose_mg_dl is not null
  and (glucose_mg_dl < 20 or glucose_mg_dl > 700)
