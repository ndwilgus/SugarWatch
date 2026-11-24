#!/usr/bin/env bash
# Full pipeline: extract -> transform -> test.
#
# Safe to run repeatedly. Extraction windows overlap and staging deduplicates,
# so a re-run after a failure is always the right first move.
set -euo pipefail

cd "$(dirname "$0")"

if [ -f .env ]; then
    set -a; source .env; set +a
fi

echo "==> Extracting from Nightscout"
uv run python -m extract "$@"

echo "==> Building models"
cd transform
DBT_PROFILES_DIR=. uv run dbt build

echo "==> Done. Query it with:  duckdb sugarwatch.duckdb"
