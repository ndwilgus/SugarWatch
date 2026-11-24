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


if __name__ == "__main__":
    mcp.run()  # stdio, for Claude Desktop/Code later