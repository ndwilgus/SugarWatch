select column_name
from (describe select * from read_json_auto(
        '{{ var("raw_path") }}/entries/**/*.jsonl*', union_by_name = true, sample_size = -1))
where column_name like '%▶v_%'
  and column_name not in ('trend▶v_text', 'date▶v_double')   -- known and handled in stg_entries