# MCP server

**English** | [ไทย](mcp.th.md)

## What it is

`mcp/` holds a [Model Context Protocol](https://modelcontextprotocol.io) server that lets an AI assistant look at your disk and, with your approval, clean it. It is a thin wrapper over the DiskClean app's scanner, so it knows which toolchain versions your projects pin and will not touch them. It speaks MCP over `stdio` and has six tools.

It needs:

- [`uv`](https://docs.astral.sh/uv/). The server needs Python 3.10 or newer, and the system `python3` on macOS is 3.9. `uv` fetches a suitable CPython by itself, so you install nothing else.
- DiskCleanUI **built first**, because the server calls the app's headless `--scan --json` and `--clean --json` modes.

## Install

```bash
git clone git@github.com:00believers00/diskclean.git
cd diskclean
brew install uv                    # or: curl -LsSf https://astral.sh/uv/install.sh | sh
(cd DiskCleanUI && bash make_app.sh)
```

The first run of the server creates `mcp/.venv` and downloads its dependencies. To check it by hand:

```bash
cd mcp && uv run python tests/smoke.py
```

## Configure

Replace `/absolute/path/to/diskclean` with your clone. The command was run from an unrelated working directory to confirm it does not depend on where the client starts it.

### Claude Code

```bash
claude mcp add diskclean -- uv --directory /absolute/path/to/diskclean/mcp run diskclean-mcp
```

### Claude Desktop

Add this to `~/Library/Application Support/Claude/claude_desktop_config.json`, then restart Claude Desktop:

```json
{
  "mcpServers": {
    "diskclean": {
      "command": "uv",
      "args": ["--directory", "/absolute/path/to/diskclean/mcp", "run", "diskclean-mcp"]
    }
  }
}
```

If Claude Desktop cannot find `uv`, use its full path (`which uv`) as `command`.

## Tools

| Tool | Arguments | Cost | What it does |
|---|---|---|---|
| `disk_summary` | none | instant | `df` on `/System/Volumes/Data`, plus the cached scan's totals and age |
| `scan` | `refresh=False` | about 25-28 s; instant from cache (under 10 min) | Items grouped by tier: safe, rebuildable, partial. Locked items are pinned |
| `list_pins` | none | instant with a cache | Pinned and locked items with `pinnedBy`, plus each group's missing pins |
| `report` | `refresh=False` | **minutes**; cached for 1 hour | Runs `scripts/report/disk_report.py --json` |
| `preview_clean` | `ids` | seconds | Dry run: what would go, the total, skipped ids, and a `confirm_token` |
| `clean` | `ids`, `confirm_token` | seconds to minutes | **Permanently deletes** |

## How deleting works

1. `scan` returns items, each with an `id`.
2. `preview_clean` with some of those ids is a dry run. It returns what would be removed, the total size, any skipped ids, and a `confirm_token`.
3. The assistant shows you that list and total, and waits for your yes.
4. `clean` with the same `ids` and the `confirm_token` deletes them. A successful clean removes the scan cache, so the next `scan` is fresh.

What is refused, and why:

- **Paths.** Tools take item ids only. `preview_clean(["/etc"])` is refused with "only item ids returned by scan are accepted". Ids containing `/` or `,`, or starting with `-`, are rejected.
- **A different set of ids.** The `confirm_token` is issued for exactly the ids that were previewed. A wrong token is refused, and so is the right token with an extra id ("ids do not match the previewed set"). The model cannot delete anything it did not first show you.
- **A reused or old token.** Tokens are single-use and expire after 10 minutes. The token is consumed before the run, so a clean that fails needs a fresh preview.
- **Locked and manual items.** Pinned items and sudo-only items are refused by the app whatever is passed. `preview_clean` on a pinned item returns it as `skipped: locked` and issues no token.

## Caching and environment

Caches live in `~/Library/Caches/diskclean/` (`scan.json` and `report.json`). Every cached response reports its age in seconds; pass `refresh=True` to force a new run.

| Variable | Meaning |
|---|---|
| `DISKCLEAN_REPO` | Repo root, if the server cannot find it |
| `DISKCLEAN_APP` | Path to the DiskClean app binary |

## Troubleshooting

- **A tool says the app is not built.** Run `cd DiskCleanUI && bash make_app.sh`, or set `DISKCLEAN_APP`.
- **"requires a different Python" or syntax errors.** The server is running under the system `python3` (3.9). Start it through `uv run`, as in the commands above, so `uv` supplies Python 3.10 or newer.
- **`report` seems stuck.** It takes minutes. Use `disk_summary` or `scan` for a quick answer.

### Writing a client

Failures arrive as MCP errors with `is_error` set, so check that flag rather than looking for an `error` key in the body. A refused or expired `confirm_token`, ids that do not match the preview, a missing app or a timeout all raise. A `skipped` entry is not an error: it is how the server reports that an item is pinned, unknown or sudo-only, and the response is still a success. Relay it to the user instead of treating it as a failure.

← [README](../README.md)
