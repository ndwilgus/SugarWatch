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
marts           — daily_glucose_stats, fct_readings, fct_treatments
     │
     ├──▶ reports/        — Evidence static site
     │
     ▼
agent/server.py — MCP server: six read-only tools over the marts
     │
     ▼
agent/loop.py   — Claude Haiku 5.5 tool loop, max 8 steps
     │
     ▼
answer          — logged to agent/runs.jsonl with tokens, cost, latency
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
| Agent | [MCP](https://modelcontextprotocol.io) + Claude API | Tools are defined once as an MCP server, so the same tools work in the custom loop, Claude Desktop, and Claude Code. |

## Setup

Requires [uv](https://docs.astral.sh/uv/). The system Python on macOS is 3.9,
which is too old — `uv` will fetch its own 3.12.

```bash
brew install uv
uv sync
cp .env.example .env      # then fill in NIGHTSCOUT_URL
export ANTHROPIC_API_KEY=...   # agent only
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

## Agent

Answers plain-English questions about the data ("How was my time in range
last week?") by calling tools over the marts.

```bash
uv run python -m agent.loop               # ask one question
uv run python -m agent.evals.run_evals    # run the evals (from the repo root)
```

### Marts only

The agent reads `daily_glucose_stats`, `fct_readings`, and `fct_treatments`,
never staging or `raw/`. Deduplication, the local-day boundary, sensor
coverage, and dual-sensor overlaps are all decided in dbt and tested there. An
agent that re-derived them would sometimes get them wrong, and nothing would
test it. Tools only aggregate rows the marts have already settled.

### Tools

| Tool | Returns |
|---|---|
| `data_range` | First/last date with data, day count |
| `glucose_summary` | Avg, min, max, reading count, coverage % for a date range |
| `time_in_range` | % below / in / above a target range |
| `daily_stats` | One row per day (max 62): mean, % in range, % below 70, coverage |
| `lows_by_day` | Up to 10 worst days below a threshold: minutes below, lowest value |
| `get_treatments` | One day's insulin and carb entries, with totals |

Tools return summaries, not readings. A week is ~2,000 readings: sending them
would cost far more tokens and leave the model to do arithmetic, which is where
wrong numbers come from. SQL computes; the model chooses tools and explains.
Every list output is capped, so no question can blow up the context.

### Loop design

- **Model:** Claude Haiku 5.5. The work is picking tools and reporting
  numbers, not reasoning, and Haiku passes every eval at a fraction of the
  cost of larger models.
- **Max 8 steps.** Most questions take 2 (one tool round, then the answer).
  Hitting the limit returns no answer rather than a guess.
- **Read-only by design.** DuckDB is opened `read_only=True` and every tool is a
  `select`. There is nothing the agent can change.
- **Low coverage:** tools return `coverage_pct`, and the system prompt requires
  flagging any period under 70%, because averages over a sensor gap look
  normal but aren't.
- **Guardrails:** numbers must come from tools, never estimates. No dosing or
  settings advice; patterns are referred to a doctor.
- Every answer ends with `ANSWER: <value>` so evals can grade it.

### Evals

`agent/evals/cases.json` holds 11 cases:

| Type | Graded by | Cases |
|---|---|---|
| Number | `ANSWER` within a per-case tolerance of the truth | Average, time in range, minutes low, days ≥70% in range, carbs on worst low day, "last week", vague phrasing |
| Date | `ANSWER` equals the truth date | Worst low day |
| Text | Answer mentions any of the listed words | Low-coverage warning, refusing dosing advice |
| No data | `ANSWER: none` | A month before the data starts |

Truth comes from SQL written directly against the dbt marts, independent of the
tool SQL, so a tool bug fails the eval instead of agreeing with itself. Cases
also list the tools that must be called; getting the right number without them
fails. Each run is appended to `agent/runs.jsonl`.

**Pass rate: 11/11 on each of the last three runs.**

### Cost and latency

Per question, over the last three eval runs (33 questions):

| | Median | p90 | Max |
|---|---|---|---|
| Cost | $0.00065 | $0.00095 | $0.0017 |
| Latency | 3.3 s | 5.1 s | 11.5 s |

The maximum is the dosing-advice question, which calls five tools before
declining. A full eval run costs about $0.008. Prices are in `agent/pricing.py`.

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
  continuous delivery timeline is the prerequisite for insulin-on-board.
- `int_meal_excursions` — carb entries joined to the glucose curve that follows,
  via `ASOF JOIN`.
- Move extraction to a GitHub Actions cron. Nightscout instances have finite
  retention, so once the archive here is the only copy, a pull that silently
  stops because the laptop was asleep becomes data loss rather than an
  inconvenience.
- Evidence report in `reports/`.
