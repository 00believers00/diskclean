"""Side-effect-free smoke test: lists tools and calls disk_summary only."""
import asyncio
import json
import sys
from pathlib import Path

from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

ROOT = Path(__file__).resolve().parents[1]
EXPECTED = {
    "disk_summary": set(),
    "scan": {"refresh"},
    "list_pins": set(),
    "report": {"refresh"},
    "preview_clean": {"ids"},
    "clean": {"ids", "confirm_token"},
}


async def main() -> int:
    params = StdioServerParameters(
        command=sys.executable, args=["-m", "diskclean_mcp.server"], cwd=str(ROOT))
    async with stdio_client(params) as (r, w):
        async with ClientSession(r, w) as s:
            await s.initialize()
            tools = {t.name: t for t in (await s.list_tools()).tools}
            for name, args in EXPECTED.items():
                assert name in tools, f"missing tool {name}"
                got = set(tools[name].input_schema.get("properties", {}))
                assert got == args, f"{name}: args {got} != {args}"
            print("tools:", sorted(tools))
            res = await s.call_tool("disk_summary", {})
            data = json.loads(res.content[0].text)
            assert "freeKB" in data, data
            print("disk_summary:", json.dumps(data))
    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
