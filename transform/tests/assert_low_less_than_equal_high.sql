select
    treatment_id,
    target_low_mg_dl,
    target_high_mg_dl
from {{ ref('int_overrides') }}
where target_low_mg_dl > target_high_mg_dl