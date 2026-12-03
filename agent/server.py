from pathlib import Path

import duckdb
from mcp.server import MCPServer

DB = Path(__file__).resolve().parent.parent / "sugarwatch.duckdb"
mcp = MCPServer("SugarWatch")


def q(sql: str, params: list | tuple = ()):
    with duckdb.connect(str(DB), read_only=True) as con:
        return con.execute(sql, list(params)).fetchall()


@mcp.tool()
def data_range() -> dict:
    """First and last dates (YYYY-MM-DD) that have any CGM data, and how many days have data."""
    lo, hi, days = q("select min(reading_date), max(reading_date), count(*) from daily_glucose_stats")[0]
    return {"first_date": str(lo), "last_date": str(hi), "days_with_data": days}


@mcp.tool()
def glucose_summary(start: str, end: str) -> dict:
    """Average, min, max and count of CGM readings (mg/dL) from start to end, plus sensor coverage
    (readings captured as a share of the 288 per day a full day would have).
    Dates are local days, YYYY-MM-DD; end is exclusive."""
    avg, lo, hi, n, cov = q(
        """select round(avg(glucose_mg_dl), 1), min(glucose_mg_dl), max(glucose_mg_dl), count(*),
                  round(100.0 * count(*) / (288 * greatest(date_diff('day', cast(? as date), cast(? as date)), 1)), 1)
           from fct_readings
           where reading_date >= cast(? as date) and reading_date < cast(? as date)""",
        [start, end, start, end],
    )[0]
    return {"avg_mg_dl": avg, "min": lo, "max": hi, "readings": n, "coverage_pct": cov}

@mcp.tool()
def time_in_range(start: str, end: str, low: int = 70, high: int = 180) -> dict:
    """Percent of CGM readings below, within, and above the target range from start to end.
    Default range is 70-180 mg/dL. Dates are local days, YYYY-MM-DD; end is inclusive."""
    n, below, within, above = q(
        """select count(*),
                  round(100.0 * avg((glucose_mg_dl < ?)::int), 1),
                  round(100.0 * avg((glucose_mg_dl between ? and ?)::int), 1),
                  round(100.0 * avg((glucose_mg_dl > ?)::int), 1)
           from fct_readings
           where reading_date >= cast(? as date) and reading_date <= cast(? as date)""",
        [low, low, high, high, start, end],
    )[0]
    return {"readings": n, "pct_below": below, "pct_in_range": within, "pct_above": above}

@mcp.tool()
def daily_stats(start: str, end: str) -> list[dict]:
    """One row per day (max 62) from the dbt daily_glucose_stats mart: mean glucose, % in range,
    % below 70, and sensor coverage. Use this for questions about individual days or counting days.
    Dates are local days, YYYY-MM-DD; end is exclusive."""
    rows = q(
        """select reading_date, mean_glucose_mg_dl, pct_in_range, pct_low + pct_very_low, sensor_coverage_pct
           from daily_glucose_stats
           where reading_date >= cast(? as date) and reading_date < cast(? as date)
           order by reading_date limit 62""",
        [start, end],
    )
    return [{"day": str(d), "mean_mg_dl": m, "pct_in_range": r, "pct_below_70": lo, "coverage_pct": c}
            for d, m, r, lo, c in rows]

@mcp.tool()
def lows_by_day(start: str, end: str, threshold: int = 70) -> list[dict]:
    """Up to 10 days with readings below threshold mg/dL, worst first: minutes below and lowest value.
    Dates are local days, YYYY-MM-DD; end is exclusive."""
    rows = q(
        """select reading_date, count(*) * 5 as minutes_below, min(glucose_mg_dl) as lowest
           from fct_readings
           where reading_date >= cast(? as date) and reading_date < cast(? as date) and glucose_mg_dl < ?
           group by reading_date order by minutes_below desc, reading_date limit 10""",
        [start, end, threshold],
    )
    return [{"day": str(d), "minutes_below": m, "lowest": lo} for d, m, lo in rows]

@mcp.tool()
def get_treatments(day: str) -> dict:
    """Insulin and carb entries logged on one local day (YYYY-MM-DD), in time order, with day totals.
    Temp basals and device events are excluded."""
    rows = q(
        """select strftime(local_at, '%H:%M'), event_type, insulin_units, carbs_g
           from fct_treatments
           where event_date = cast(? as date) and (coalesce(insulin_units, 0) > 0 or coalesce(carbs_g, 0) > 0)
           order by local_at limit 100""",
        [day],
    )
    return {
        "entries": [{"time": t, "type": e, "insulin_units": i, "carbs_g": c} for t, e, i, c in rows],
        "total_insulin_units": round(sum(r[2] or 0 for r in rows), 2),
        "total_carbs_g": round(sum(r[3] or 0 for r in rows), 1),
    }


if __name__ == "__main__":
    mcp.run()  # stdio, for Claude Desktop/Code later