# SugarWatch

A personal data pipeline for diabetes data: CGM readings and insulin/carb
events from [Nightscout](https://nightscout.github.io/), modelled into the
metrics that actually matter — time in range, glucose variability, and how
meals and insulin move the curve.

Runs entirely on a laptop. No cloud account, no bill.

## Architecture

```
Nightscout API
     │  extract/  — dlt, day-windowed, no interpretation
     ▼
raw/            — gzipped JSONL, partitioned by load date, append-only
     │  DuckDB reads the files in place
     ▼
sugarwatch.duckdb
     │  transform/ — dbt: staging → intermediate → marts
     ▼
marts           — daily_glucose_stats, and more to come
     │
     ▼
reports/        — Evidence static site
```

The property worth protecting: **delete `sugarwatch.duckdb` and everything
downstream rebuilds from `raw/` alone.** Extraction never interprets the data
and never rewrites a file, so any modelling mistake is fixed by editing SQL and
re-running, never by re-fetching. That is the whole reason the landing zone
exists as a separate layer instead of loading straight into the database.

### Why these pieces

| Layer | Choice | Why |
|---|---|---|
| Extract | Python + [dlt](https://dlthub.com) | Handles schema drift, atomic writes, and load bookkeeping so the extractor stays about the API and nothing else. |
| Landing | Gzipped JSONL | Treatments are heterogeneous — a bolus and a site change share an endpoint but not a schema. Parquet would force a schema at write time, which is exactly the interpretation this layer must not do. |
| Warehouse | [DuckDB](https://duckdb.org) | Embedded, columnar, reads JSON in place, and has a native `ASOF JOIN` — which is the correct join for hanging sparse treatment events off a dense reading series. |
| Transform | [dbt](https://docs.getdbt.com) | Lineage, tests, and incremental materialisation. The tests are load-bearing here, not decorative: overlapping windows guarantee duplicates. |
| Report | [Evidence](https://evidence.dev) | Markdown plus SQL compiled to a static site. The output is a report, not an ops console. |

## Setup

Requires [uv](https://docs.astral.sh/uv/). The system Python on macOS is 3.9,
which is too old — `uv` will fetch its own 3.12.

```bash
brew install uv
uv sync
cp .env.example .env      # then fill in NIGHTSCOUT_URL
```

## Running

```bash
./run.sh                              # last 3 days, then build and test
./run.sh --start 2024-01-01 --end 2026-08-26   # backfill
```

Or the steps separately:

```bash
uv run python -m extract --days 7
cd transform && DBT_PROFILES_DIR=. uv run dbt build
duckdb sugarwatch.duckdb -c "select * from daily_glucose_stats order by reading_date desc limit 14"
```

### Configuration worth knowing about

`transform/dbt_project.yml` holds two vars you will want to set:

- **`local_timezone`** — what defines a "day". An overnight low at 1am belongs
  to that night, not the next UTC day. Set it to where you live.
- **`include_legacy`** — see below.

## The GCS archive

This project previously ran on GCP. That implementation is preserved at the
`gcp-archive` tag:

```bash
git show gcp-archive:terraform/bigquery.tf     # the original BigQuery schemas
git checkout gcp-archive                       # the whole thing
```

The GCS buckets hold history that predates this pipeline, and BigQuery never
accumulated it (the loader ran with `WRITE_TRUNCATE`, so each load replaced the
table). To fold that archive in:

```bash
gsutil -m cp -r gs://bg_readings/**    raw/legacy/entries/
gsutil -m cp -r gs://treatments_lake/** raw/legacy/treatments/
```

then set `include_legacy: true` in `transform/dbt_project.yml`. The staging
models union it with current data and deduplicate on `_id`, preferring the
newer copy where a record appears in both.

## Roadmap

- `int_basal_timeline` — temp basals carry a `duration`, making them intervals
  that overlap and implicitly cancel each other. Resolving them into a
  continuous delivery timeline is the prerequisite for insulin-on-board. See
  `transform/models/intermediate/README.md`.
- `int_meal_excursions` — carb entries joined to the glucose curve that follows,
  via `ASOF JOIN`.
- Move extraction to a GitHub Actions cron. Nightscout instances have finite
  retention, so once the archive here is the only copy, a pull that silently
  stops because the laptop was asleep becomes data loss rather than an
  inconvenience.
- Evidence report in `reports/`.
