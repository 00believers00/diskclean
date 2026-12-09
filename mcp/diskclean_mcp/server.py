"""DiskClean MCP server (stdio).

Wraps the DiskClean app's headless mode and the report script. The only way to
delete anything is preview_clean -> clean with a single-use confirm token.
"""
from __future__ import annotations

import hashlib
import json
import os
import secrets
import subprocess
import time
from pathlib import Path
from typing import Any

from mcp.server.mcpserver import MCPServer

mcp = MCPServer("diskclean")

REPO = Path(os.environ.get("DISKCLEAN_REPO") or Path(__file__).resolve().parents[2])
APP = Path(
    os.environ.get("DISKCLEAN_APP")
    or REPO / "DiskCleanUI/DiskClean.app/Contents/MacOS/DiskCleanUI"
)
REPORT_SCRIPT = REPO / "scripts/report/disk_report.py"
CACHE_DIR = Path.home() / "Library/Caches/diskclean"
SCAN_TTL = 600  # seconds a scan cache counts as fresh
REPORT_TTL = 3600
TOKEN_TTL = 600
SCAN_TIMEOUT = 300
REPORT_TIMEOUT = 1800

# token -> {"ids": frozenset, "expires": float}
_PREVIEWS: dict[str, dict[str, Any]] = {}


def _err(msg: str, stderr: str = "") -> dict:
    return {"error": msg, "stderr": (stderr or "")[:2000]}


def _missing_app() -> dict | None:
    if not APP.is_file() or not os.access(APP, os.X_OK):
        return _err(
            f"DiskClean app binary not found at {APP}. Run "
            "`cd DiskCleanUI && bash make_app.sh` (or set DISKCLEAN_APP)."
        )
    return None


def _run_json(cmd: list[str], timeout: int) -> dict:
    """Run a command, return parsed JSON object or an error dict."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired as e:
        se = e.stderr.decode(errors="replace") if isinstance(e.stderr, bytes) else (e.stderr or "")
        return _err(f"timed out after {timeout}s", se)
    except Exception as e:  # noqa: BLE001
        return _err(f"failed to run: {e}")
    try:
        data = json.loads(p.stdout)
    except Exception:
        return _err(f"exit {p.returncode}; output was not valid JSON", p.stderr or p.stdout)
    if not isinstance(data, dict):
        return _err("unexpected JSON shape", p.stderr)
    if "error" in data:
        return _err(str(data["error"]), p.stderr)
    if p.returncode != 0:
        return _err(f"exit {p.returncode}", p.stderr)
    return data


def _cache_read(name: str) -> dict | None:
    try:
        d = json.loads((CACHE_DIR / name).read_text())
        if isinstance(d, dict) and "takenAt" in d and "data" in d:
            return d
    except Exception:
        pass
    return None


def _cache_write(name: str, data: dict) -> dict:
    payload = {"takenAt": time.time(), "data": data}
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        tmp = CACHE_DIR / (name + ".tmp")
        tmp.write_text(json.dumps(payload))
        tmp.replace(CACHE_DIR / name)
    except Exception:
        pass
    return payload


def _age(payload: dict) -> int:
    return max(0, int(time.time() - payload["takenAt"]))


def _get_scan(refresh: bool) -> dict:
    """Return {"data", "cacheAgeSeconds", "fromCache"} or an error dict."""
    if not refresh:
        c = _cache_read("scan.json")
        if c and _age(c) < SCAN_TTL:
            return {"data": c["data"], "cacheAgeSeconds": _age(c), "fromCache": True}
    if (e := _missing_app()):
        return e
    data = _run_json([str(APP), "--scan", "--json"], SCAN_TIMEOUT)
    if "error" in data:
        return data
    p = _cache_write("scan.json", data)
    return {"data": data, "cacheAgeSeconds": _age(p), "fromCache": False}


@mcp.tool()
def disk_summary() -> dict:
    """Instant (well under a second). Free/used/total space of the user data
    volume (/System/Volumes/Data) from `df`. Does NOT scan. If a scan cache
    exists, also includes its totals and age in seconds."""
    try:
        p = subprocess.run(["df", "-k", "/System/Volumes/Data"], capture_output=True,
                           text=True, timeout=10)
        parts = p.stdout.strip().splitlines()[-1].split()
        total, used, avail = int(parts[1]), int(parts[2]), int(parts[3])
    except Exception as e:  # noqa: BLE001
        return _err(f"df failed: {e}")
    out: dict[str, Any] = {
        "volume": "/System/Volumes/Data",
        "totalKB": total, "usedKB": used, "freeKB": avail,
        "freeGB": round(avail / 1024 / 1024, 1),
    }
    c = _cache_read("scan.json")
    if c:
        out["cachedScan"] = {"totals": c["data"].get("totals"), "ageSeconds": _age(c)}
    return out


@mcp.tool()
def scan(refresh: bool = False) -> dict:
    """Scan for reclaimable disk space (items grouped by safety tier: safe,
    rebuildable, partial; locked items are pinned and cannot be cleaned).
    Takes ~25 seconds when it actually scans; instant when served from a
    fresh cache (under 10 minutes old). Set refresh=True to force a rescan.
    Read-only. Item ids returned here are the only ids accepted by
    preview_clean."""
    r = _get_scan(refresh)
    if "error" in r:
        return r
    return {**r["data"], "cacheAgeSeconds": r["cacheAgeSeconds"], "fromCache": r["fromCache"]}


@mcp.tool()
def list_pins() -> dict:
    """List pinned/locked items (things the user has protected, with the
    reasons in `pinnedBy`) plus each group's `missing` entries. Read-only.
    Instant if a scan cache exists, otherwise it scans first (~25s)."""
    r = _get_scan(False)
    if "error" in r:
        return r
    d = r["data"]
    pinned = [
        {k: i.get(k) for k in ("id", "name", "group", "sizeKB", "locked", "lockedReason", "pinnedBy")}
        for i in d.get("items", []) if i.get("locked") or i.get("pinnedBy")
    ]
    missing = [
        {"group": g.get("id"), "title": g.get("title"), "missing": g.get("missing") or []}
        for g in d.get("groups", []) if g.get("missing")
    ]
    return {"pinned": pinned, "groupsMissing": missing, "cacheAgeSeconds": r["cacheAgeSeconds"]}


@mcp.tool()
def report(refresh: bool = False) -> dict:
    """Whole-machine disk usage report by category (largest first), from
    scripts/report/disk_report.py. Read-only but SLOW: an uncached call takes
    several minutes (up to 30). Served instantly from cache (under 1 hour old)
    unless refresh=True. Prefer scan or disk_summary unless the user asks for
    the full report."""
    if not refresh:
        c = _cache_read("report.json")
        if c and _age(c) < REPORT_TTL:
            return {**c["data"], "cacheAgeSeconds": _age(c), "fromCache": True}
    if not REPORT_SCRIPT.is_file():
        return _err(f"report script not found at {REPORT_SCRIPT}")
    data = _run_json(["python3", str(REPORT_SCRIPT), "--json"], REPORT_TIMEOUT)
    if "error" in data:
        return data
    p = _cache_write("report.json", data)
    return {**data, "cacheAgeSeconds": _age(p), "fromCache": False}


def _token(ids: set[str], processed: list[dict]) -> str:
    h = hashlib.sha256()
    h.update(json.dumps({
        "ids": sorted(ids),
        "paths": sorted(p for i in processed for p in i.get("paths", [])),
    }).encode())
    return h.hexdigest()


def _clean_cmd(ids: list[str], execute: bool) -> list[str]:
    cmd = [str(APP), "--clean", "--json", "--ids", ",".join(ids), "--lang", "en"]
    if execute:
        cmd.append("--execute")
    return cmd


def _valid_ids(ids: list[str]) -> str | None:
    if not ids:
        return "ids must be a non-empty list of item ids from scan"
    for i in ids:
        if not isinstance(i, str) or not i or "," in i or "/" in i or i.startswith("-"):
            return f"invalid id {i!r}: only item ids returned by scan are accepted"
    return None


@mcp.tool()
def preview_clean(ids: list[str]) -> dict:
    """Dry run. Shows exactly what clean WOULD delete for the given item ids
    (ids come from scan; never pass paths). Deletes nothing. Takes a few
    seconds. Returns the items and paths, total size, skipped ids (unknown,
    locked or manual items are refused) and a single-use `confirm_token`
    valid for 10 minutes. Show this to the user and get their approval before
    calling clean."""
    if (e := _missing_app()):
        return e
    if (bad := _valid_ids(ids)):
        return _err(bad)
    d = _run_json(_clean_cmd(ids, False), SCAN_TIMEOUT)
    if "error" in d:
        return d
    processed = d.get("processed", [])
    resolved = {i["id"] for i in processed}
    now = time.time()
    for t in [t for t, v in _PREVIEWS.items() if v["expires"] < now]:
        del _PREVIEWS[t]
    out: dict[str, Any] = {
        "wouldRemove": processed,
        "totalKB": sum(i.get("sizeKB", 0) for i in processed),
        "skipped": d.get("skipped", []),
    }
    if resolved:
        tok = _token(resolved, processed) + "-" + secrets.token_hex(4)
        _PREVIEWS[tok] = {"ids": frozenset(resolved), "expires": now + TOKEN_TTL}
        out["confirm_token"] = tok
        out["expiresInSeconds"] = TOKEN_TTL
        out["note"] = "Nothing deleted yet. Call clean with these exact ids and this token after user approval."
    else:
        out["note"] = "Nothing eligible to clean; no confirm_token issued."
    return out


@mcp.tool()
def clean(ids: list[str], confirm_token: str) -> dict:
    """PERMANENTLY DELETES the files for the given item ids. Cannot be undone.
    Requires the confirm_token from a preview_clean call made for exactly the
    same ids, the user must have seen that preview and approved. Tokens are
    single-use and expire after 10 minutes. Takes a few seconds to minutes."""
    redo = "Call preview_clean again and show the user the result."
    v = _PREVIEWS.get(confirm_token)
    if v is None:
        return _err(f"Unknown or already-used confirm_token. {redo}")
    if v["expires"] < time.time():
        del _PREVIEWS[confirm_token]
        return _err(f"confirm_token expired. {redo}")
    if (bad := _valid_ids(ids)):
        return _err(bad)
    if set(ids) != set(v["ids"]):
        return _err(f"ids do not match the previewed set. {redo}")
    if (e := _missing_app()):
        return e
    del _PREVIEWS[confirm_token]  # single use, even if the run fails
    d = _run_json(_clean_cmd(sorted(v["ids"]), True), SCAN_TIMEOUT)
    if "error" in d:
        return d
    _CACHE_INVALIDATE()
    return d


def _CACHE_INVALIDATE() -> None:
    try:
        (CACHE_DIR / "scan.json").unlink()
    except OSError:
        pass


def main() -> None:
    mcp.run(transport="stdio")


if __name__ == "__main__":
    main()
