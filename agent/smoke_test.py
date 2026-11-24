import asyncio

from mcp import Client
from agent.server import mcp


async def main():
    async with Client(mcp) as client:
        tools = await client.list_tools()
        print([t.name for t in tools.tools])
        r = await client.call_tool("data_range", {})
        print(r.structured_content or r.content)


asyncio.run(main())