"""Extract Nightscout entries and treatments into the raw landing zone.

Design rules for this layer:

1. It does not interpret the data. Records are written exactly as the API
   returned them. Every bit of meaning-making happens downstream in SQL, where
   it is testable and re-runnable.
2. It fetches in explicit day windows. A window is deterministic and
   idempotent: re-running any given day produces the same records, so a failed
   or partial run is fixed by running it again rather than by reasoning about
   what got through.
3. Output is append-only. Nothing here ever rewrites or deletes an existing
   file. Deduplication is a transform concern (see stg_entries / stg_treatments).
"""

from __future__ import annotations

import os
from datetime import date, datetime, timedelta, timezone
from typing import Any, Iterator

import dlt
from dlt.sources.helpers import requests

# Nightscout clamps `count` server-side, but a day of CGM data is ~288 readings
# and a heavy treatment day is well under a thousand, so a single request per
# day window always returns the whole window. If that ever stops being true the
# assertion in _fetch_window will catch it rather than silently truncating.
MAX_PER_WINDOW = 20_000

BASE_URL = os.environ.get("NIGHTSCOUT_URL", "").rstrip("/")
API_TOKEN = os.environ.get("NIGHTSCOUT_TOKEN") or None


def _day_windows(start: date, end: date) -> Iterator[tuple[datetime, datetime]]:
    """Yield [00:00, 24:00) UTC bounds for each day in [start, end)."""
    current = start
    while current < end:
        lo = datetime.combine(current, datetime.min.time(), tzinfo=timezone.utc)
        yield lo, lo + timedelta(days=1)
        current += timedelta(days=1)


def _fetch_window(path: str, params: dict[str, Any]) -> list[dict[str, Any]]:
    if not BASE_URL:
        raise RuntimeError(
            "NIGHTSCOUT_URL is not set. Copy .env.example to .env and fill it in."
        )
    query = {"count": MAX_PER_WINDOW, **params}
    if API_TOKEN:
        query["token"] = API_TOKEN

    response = requests.get(f"{BASE_URL}/api/v1/{path}.json", params=query)
    response.raise_for_status()
    records = response.json()

    if len(records) >= MAX_PER_WINDOW:
        raise RuntimeError(
            f"{path} window {params} returned {len(records)} records, at or above "
            f"the {MAX_PER_WINDOW} cap. The window is being truncated silently; "
            f"narrow it to sub-day chunks before trusting this data."
        )
    return records


@dlt.resource(name="entries", write_disposition="append")
def entries(start: date, end: date) -> Iterator[dict[str, Any]]:
    """CGM readings. Dense and regular: roughly one every five minutes.

    Filtered on `date` (epoch milliseconds) rather than `dateString`, because
    the epoch field is unambiguous about timezone and the string field is not.
    """
    for lo, hi in _day_windows(start, end):
        yield from _fetch_window(
            "entries",
            {
                "find[date][$gte]": int(lo.timestamp() * 1000),
                "find[date][$lt]": int(hi.timestamp() * 1000),
            },
        )


@dlt.resource(name="treatments", write_disposition="append")
def treatments(start: date, end: date) -> Iterator[dict[str, Any]]:
    """Insulin, carbs, and device events. Sparse, irregular, heterogeneous.

    A bolus, a carb entry, a temp basal, and a site change all arrive from this
    one endpoint with different field sets, which is why the landing zone is
    JSONL rather than Parquet. Filtered on `created_at` because `timestamp` is
    absent on some event types.
    """
    for lo, hi in _day_windows(start, end):
        yield from _fetch_window(
            "treatments",
            {
                "find[created_at][$gte]": lo.isoformat().replace("+00:00", "Z"),
                "find[created_at][$lt]": hi.isoformat().replace("+00:00", "Z"),
            },
        )


@dlt.source(name="nightscout")
def nightscout_source(start: date, end: date):
    return [entries(start, end), treatments(start, end)]


def run(start: date, end: date) -> None:
    pipeline = dlt.pipeline(
        pipeline_name="nightscout",
        destination="filesystem",
        dataset_name="raw",
    )
    info = pipeline.run(
        nightscout_source(start, end),
        loader_file_format="jsonl",
    )
    print(info)
