import asyncio, json, re
from pathlib import Path

import duckdb

from agent.loop import ask

W0, W1 = "2026-10-18", "2026-10-25"   # <- set to a 7-day window with good coverage
L0, L1 = " 2023-08-21", "2023-08-28"   # <- set to a week with coverage under 70%

HERE = Path(__file__).resolve().parent
con = duckdb.connect(str(HERE.parent.parent / "sugarwatch.duckdb"), read_only=True)
cases = json.loads((HERE / "cases.json").read_text())


async def main():
    passed = 0
    for case in cases:
        fmt = lambda s: s.format(w0=W0, w1=W1, l0=L0, l1=L1)
        truth = con.execute(fmt(case["truth_sql"])).fetchone()[0] if case["truth_sql"] else None
        run = await ask(fmt(case["question"]))
        
        answer = run.get("answer") or ""
        atype = case.get("answer_type", "number")

        if atype == "text":
            got = "text"
            ok = any(w.lower() in answer.lower() for w in case["must_mention_any"])
        elif atype == "date":
            m = re.search(r"ANSWER:\s*(\d{4}-\d{2}-\d{2}|none)", answer, re.I)
            got = m.group(1).lower() if m else None
            ok = got == str(truth)
        else:
            m = re.search(r"ANSWER:\s*(-?[\d.]+|none)", answer, re.I)
            got = m.group(1).lower() if m else None
            if truth is None:
                ok = got == "none"
            else:
                ok = got not in (None, "none") and abs(float(got) - float(truth)) <= case.get("tolerance", 1)

        ok = ok and all(t in run["tool_calls"] for t in case["expect_tools"])

        passed += ok
        run.update(case_id=case["id"], truth=truth, got=got, passed=ok)
        with open("agent/runs.jsonl", "a") as f:
            f.write(json.dumps(run, default=str) + "\n")
        print(f"{'✅' if ok else '❌'} {case['id']}: expected {truth}, got {got}, tools {run['tool_calls']}")

    print(f"\nPass rate: {passed}/{len(cases)} = {100 * passed / len(cases):.0f}%")


asyncio.run(main())