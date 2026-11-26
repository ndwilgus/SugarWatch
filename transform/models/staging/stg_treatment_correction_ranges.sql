{{ config(materialized='view') }}

-- One row per element of a treatment's correctionRange list ([low, high]).
-- dlt unpacks lists into a child table linked by _dlt_parent_id -> _dlt_id.
-- _dlt_id identifies one *copy* of a parent row, and overlapping extraction
-- windows create several copies, so map back to the stable Nightscout _id.

with ranges as (

    select _dlt_parent_id, _dlt_list_idx, value
    from {{ read_raw('treatments▶correctionRange',
        "'_dlt_parent_id': 'VARCHAR', '_dlt_list_idx': 'BIGINT', 'value': 'DOUBLE'") }}

), parents as (

    select _dlt_id, _id
    from {{ read_raw('treatments', "'_dlt_id': 'VARCHAR', '_id': 'VARCHAR'") }}

)

select distinct
    p._id               as treatment_id,
    r._dlt_list_idx     as list_index,
    r.value             as glucose_mg_dl
from ranges r
join parents p
    on r._dlt_parent_id = p._dlt_id