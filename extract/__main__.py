"""CLI for the Nightscout extractor.

Backfill a range:   python -m extract --start 2024-01-01 --end 2026-08-26
Nightly catch-up:   python -m extract --days 3

The default overlaps the last few days on purpose. Nightscout records can be
backdated (a pump uploads late, a manual entry is corrected), so a window that
starts exactly where the last one ended will miss them. Overlap plus
deduplication in staging is cheaper and more reliable than trying to detect
late arrivals.
"""

from __future__ import annotations

import argparse
from datetime import date, datetime, timedelta, timezone

from extract.nightscout import run


def _parse_day(value: str) -> date:
    return datetime.strptime(value, "%Y-%m-%d").date()


def main() -> None:
    parser = argparse.ArgumentParser(prog="extract")
    parser.add_argument("--start", type=_parse_day, help="inclusive, YYYY-MM-DD")
    parser.add_argument("--end", type=_parse_day, help="exclusive, YYYY-MM-DD")
    parser.add_argument(
        "--days",
        type=int,
        default=3,
        help="fetch the last N days ending tomorrow; ignored if --start is given",
    )
    args = parser.parse_args()

    # "Tomorrow" as the exclusive upper bound so today's partial day is included.
    tomorrow = datetime.now(timezone.utc).date() + timedelta(days=1)

    end = args.end or tomorrow
    start = args.start or (end - timedelta(days=args.days))

    if start >= end:
        parser.error(f"--start ({start}) must be before --end ({end})")

    print(f"Fetching [{start}, {end}) -- {(end - start).days} day windows")
    run(start, end)


if __name__ == "__main__":
    main()
