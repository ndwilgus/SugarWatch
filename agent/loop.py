import asyncio, json, time
from datetime import timedelta

import anthropic
from mcp import Client
from mcp.types import TextContent

from agent.server import mcp as sugarwatch, q
from agent.pricing import cost_usd

llm = anthropic.AsyncAnthropic()
MODEL = "claude-haiku-5-5"
MAX_STEPS = 8


first, last = q("select min(reading_date), max(reading_date) from daily_glucose_stats")[0]
lw_start = last - timedelta(days=6)
SYSTEM = f"""You answer questions about the user's CGM data (glucose in mg/dL, a reading every 5 minutes).
The data covers {first} to {last}. 'Last week' means start={lw_start}, end={last}.
Always get numbers from tools; never estimate. Dates are YYYY-MM-DD local days; end dates are exclusive.
If a period's sensor coverage is below 70%, say so; the numbers are less reliable.
You analyse data only. Never recommend changing insulin doses or settings; suggest discussing patterns with a doctor.
End every answer with one line: ANSWER: <the key number, or the date if the question asks for a day, or none if there is no data>"""

print(f'SYSTEM: {SYSTEM}')

async def ask(question: str) -> dict:
    log = {"question": question, "model": MODEL, "tool_calls": [], "input_tokens": 0, "output_tokens": 0, "cost_usd": 0.0}
    t0 = time.perf_counter()
    async with Client(sugarwatch) as client:
        listed = await client.list_tools()
        tools = [{"name": t.name, "description": t.description, "input_schema": t.input_schema}
                 for t in listed.tools]
        messages = [{"role": "user", "content": question}]

        for step in range(MAX_STEPS):
            resp = await llm.messages.create(model=MODEL, max_tokens=1024, system=SYSTEM,
                                             tools=tools, messages=messages)
            log["input_tokens"] += resp.usage.input_tokens
            log["output_tokens"] += resp.usage.output_tokens

            c = cost_usd(resp.model, resp.usage)
            if c is None:
                log["cost_usd"] = None          # unknown price: blank, not wrong
            elif log["cost_usd"] is not None:
                log["cost_usd"] += c

            if resp.stop_reason != "tool_use":  # model is done
                log["answer"] = "".join(b.text for b in resp.content if b.type == "text")
                break

            messages.append({"role": "assistant", "content": resp.content})
            results = []
            for block in resp.content:
                if block.type == "tool_use":
                    r = await client.call_tool(block.name, block.input)
                    text = "".join(c.text for c in r.content if isinstance(c, TextContent))
                    log["tool_calls"].append(block.name)
                    log.setdefault("tool_inputs", []).append({"tool": block.name, "input": block.input})
                    results.append({"type": "tool_result", "tool_use_id": block.id,
                                    "content": text or json.dumps(r.structured_content),
                                    "is_error": bool(r.is_error)})
            messages.append({"role": "user", "content": results})
        else:
            log["answer"] = None  # hit MAX_STEPS without finishing

    log["steps"] = step + 1
    log["latency_s"] = round(time.perf_counter() - t0, 2)
    return log


if __name__ == "__main__":
    q_ = "Which day in the last week of my data had the most time below 70, and what insulin and carbs were logged that day?"
    print(json.dumps(asyncio.run(ask(q_)), indent=2, default=str))