<p align="center"><img src="docs/images/logo.png" alt="DiskClean" width="320"></p>

# macOS Disk Cleanup

**English** | [ไทย](README.th.md)

> Find out where your Mac's disk space really went, and reclaim it safely: report scripts, dry-run-first cleanup scripts, and a SwiftUI menu-bar app.

Developer machines quietly fill up with toolchain leftovers: Android NDKs, Flutter SDKs, simulator runtimes, `node_modules`, Gradle and Homebrew caches. This repo measures them, tells you which are safe to delete, and does the deleting for the project-level ones (Flutter, Node, Rust builds) with a dry run first.

In the author's last real run it took free space from 77 GiB to 183 GiB, a gain of **106 GB**. Every size quoted in this repo was measured on a real machine, not guessed.

## What it does

- **Report scripts** (Python 3, no dependencies) scan well-known space hogs and print sizes plus the command to reclaim each one.
- **Clean scripts** (bash) remove build output from every Flutter, Node and Rust project under a folder you choose.
- **DiskCleanUI** is a native menu-bar and window app that scans, groups results by risk tier, and cleans with a *Dry run* switch.
- **MCP server** (Python, run with `uv`) lets an AI assistant query disk space and clean it, with a preview and a confirm token before anything is deleted: [docs/mcp.md](docs/mcp.md).
- **Reference docs** explain why `df` and `du` often disagree, so you read the numbers correctly before deleting: [docs/reading-disk-usage.md](docs/reading-disk-usage.md).

<!-- TODO: add a screenshot of DiskCleanUI, e.g. docs/images/app.png -->

## Requirements

- macOS 13 or later (Apple Silicon tested)
- Python 3 for the report scripts
- Swift 5.9+ toolchain (Xcode or Command Line Tools) to build the app
- Optional: **Full Disk Access** for your terminal, so `~/Library/Application Support/MobileSync` and similar folders can be scanned. Without it everything still runs, you just see `Operation not permitted` for those paths.

## Install / build

```bash
git clone <this-repo-url> macos-disk-cleanup
cd macos-disk-cleanup

# build the app (creates DiskCleanUI/DiskClean.app, ad-hoc signed)
cd DiskCleanUI && bash make_app.sh
open DiskClean.app
```

The scripts need no install; run them straight from the checkout.

## Quick start

```bash
python3 scripts/report/disk_report.py
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry run first, always
bash scripts/clean/clean_node.sh ~/Projects         # asks y/n before deleting
bash scripts/clean/clean_node.sh --lang th ~/Projects   # print Thai (en or th), on any of the three
cd DiskCleanUI && bash make_app.sh
```

The rest of the commands and options are in [docs/cli.md](docs/cli.md) and [docs/app.md](docs/app.md).

## Safety model

1. **Dry run first.** `clean_flutter.sh -n` and the app's *Dry run* switch list what would go without deleting anything.
2. **Pinned-version detection.** Android NDKs and fvm Flutter SDKs pile up silently, but projects pin specific versions (`ndkVersion` in `build.gradle`, `.fvmrc`). The tools find those pins and keep every pinned version plus the newest; only the rest is removable.
3. **Tiers.** Everything is classed as safe (regenerates by itself), rebuildable (needs a re-download or rebuild), or partial (you choose).
4. **Never auto-delete.** The app shows these as manual-only items (read-only, no checkbox), and its last-line check refuses any path outside your home folder, any top-level user folder, and anything on this list. The scripts never touch them either:
   - `~/Downloads` (usually contains real work files, not only installers)
   - `Docker.raw` (deleting it loses all images *and* volumes, which may hold real databases)
   - the app-support folder of any app that is currently running
   - pinned Flutter SDKs and pinned NDK versions
   - cloud on-demand placeholders (e.g. `~/Library/CloudStorage/*`), which take no real disk space anyway
   - anything outside your home folder (e.g. `/usr/local/share/dotnet`) that needs `sudo`

## Documentation

- [Command line](docs/cli.md): the report scripts, the clean scripts and their flags, and how the output language is chosen.
- [The app](docs/app.md): DiskCleanUI, scanning, Dry run, and the Versions section.
- [MCP server](docs/mcp.md): let an AI assistant query and clean disk space, how to install it, and how deleting is guarded.
- [Cleanup recipes](docs/recipes.md): where the space usually goes, plus copy-paste commands for each risk tier.
- [Reading disk usage correctly](docs/reading-disk-usage.md): the `df /` trap, sparse files, `du` overcounting hardlinks, root-only space, APFS snapshots and containers.
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md). History: [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
