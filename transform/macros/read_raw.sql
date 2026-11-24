{#
  Reads the raw landing zone for one table as a DuckDB relation.

  The column list is declared explicitly rather than inferred. This matters
  because treatments are heterogeneous: a file containing only boluses has no
  `absolute` or `rate` column at all, so schema inference produces a different
  shape depending on which files happen to exist. With an explicit schema,
  absent fields read as NULL and the model's contract is stable no matter what
  landed. Fields not declared here are dropped at the staging boundary -- the
  raw files still hold everything, so adding one later is a re-run, not a
  re-extract.

  The `*.jsonl*` glob matches both .jsonl and .jsonl.gz, so this keeps working
  whichever way dlt's compression setting is configured.
#}
{% macro read_raw(table, columns_sql) %}
    read_json(
        '{{ var("raw_path") }}/{{ table }}/**/*.jsonl*',
        format = 'newline_delimited',
        columns = { {{ columns_sql }} }
    )
{% endmacro %}


{#
  The pre-migration GCS archive: plain JSONL, no dlt bookkeeping columns. Kept
  as a separate source rather than rewritten into dlt's layout, so the archive
  stays byte-identical to what was actually captured at the time.
#}
{% macro read_legacy(table, columns_sql) %}
    read_json(
        '{{ var("raw_path") }}/legacy/{{ table }}/**/*.jsonl*',
        format = 'newline_delimited',
        columns = { {{ columns_sql }} }
    )
{% endmacro %}
