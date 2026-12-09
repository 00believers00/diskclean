# Changelog

**English** | [ไทย](CHANGELOG.th.md)

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- DiskCleanUI is now bilingual, English and Thai. Text rendered in a view uses `L("English", "ไทย")`, and strings kept on scan results (item names, notes, lock reasons, group headings) use the new `LocText` type, which stores both languages and resolves at render time. Switching language therefore updates everything immediately, with no rescan.
- An **EN / ไทย** segmented control in the main window toolbar. On first run the app follows the system language (Thai if the preferred language is Thai, English otherwise); the choice is saved in `UserDefaults` as `interfaceLanguage`. The menu bar panel deliberately has no switch.
- A DiskClean logo (`docs/images/logo.png`) at the top of both READMEs, and an app icon (`DiskCleanUI/AppIcon.icns`) set through `CFBundleIconFile` and copied by `make_app.sh`. The window toolbar shows the icon.
- Thai translations of `CONTRIBUTING`, `CHANGELOG` and the bug report and feature request issue templates, each linked from its English counterpart.
- `clean_flutter.sh`, `clean_node.sh` and `clean_rust.sh` now print English or Thai instead of Thai only, through `say` and `t` helpers in the new `scripts/clean/_lang.sh`, which the scripts source. Each script gained a `--lang en|th` flag. The language comes from `--lang` or the `DISKCLEAN_LANG` environment variable, then from `LC_ALL`, `LC_MESSAGES` or `LANG` (Thai if any asks for Thai), then defaults to English. An unknown value exits with status 2. Existing flags are unchanged. Comments inside the scripts stay Thai, since they are for the maintainer.
- `docs/cli.md`, `docs/app.md` and `docs/recipes.md`, each with a Thai twin (`.th.md`): the command-line scripts and flags, DiskCleanUI, and the copy-paste cleanup recipes by risk tier. The READMEs link to them from a new Documentation index.
- An MCP server in `mcp/` (Python, `mcp` 2.x, run with `uv`, over `stdio`) so an AI assistant can query and clean disk space. Six tools: `disk_summary`, `scan`, `list_pins`, `report`, `preview_clean` and `clean`. It is a thin wrapper over the app's scanner rather than a second implementation of the pin logic. Documented in `docs/mcp.md` and `docs/mcp.th.md`.
- `clean` takes item ids, never paths, and a `confirm_token` issued by `preview_clean` for exactly the same ids. Tokens are single-use and expire after 10 minutes. A wrong token, or the right token with an extra id, is refused, so the model cannot delete anything it did not first put in front of the user. Locked (pinned) and sudo-only items are refused by the app whatever is passed.
- Headless modes in DiskCleanUI: `--scan --json` and `--clean --json`, with `--lang en|th` (English by default). They are what the MCP server calls.
- `disk_report.py --json` prints the report as JSON, for the `report` tool.
- A `mcp-smoke` CI job (macos-latest, `astral-sh/setup-uv`) that starts the MCP server and checks its tool list and `disk_summary`. It deletes nothing.

### Changed
- UI labels reworded so they no longer collide in English and match the README: `ล็อกไว้` is now "Locked" (was "Pinned", which clashed with the word *pin*), `ข้อมูลจริง` is now "Your data" (was "In use", which clashed with "Used"), and the `partial` tier reads "Partly deletable".
- The lock reason now uses the singular for one project ("pinned by 1 project") and the plural otherwise ("pinned by 3 projects").
- `clean_flutter.sh -h` now prints a proper bilingual usage block, in the selected language. It used to print the script's own top comment block with `sed -n '2,13p'`.
- The READMEs were split into linked docs. `README.md` went from 289 lines to 77 and `README.th.md` from 290 to 80. The reference material moved verbatim into `docs/cli.md`, `docs/app.md` and `docs/recipes.md` (and their Thai twins). The READMEs keep what it does, requirements, install, a five-command **Quick start** (replacing `## Usage`), the full **Safety model**, a Documentation index and the licence. The reason: an MCP server and its docs are coming next, which would have pushed the READMEs past 400 lines.

### Fixed
- Setting the language for a headless run no longer overwrites the GUI's saved `interfaceLanguage` preference. It uses `I18n.setTransient`, which does not write `UserDefaults`; before, killing the process mid-run could leave the saved language changed.
- The CI build no longer fails with "the compiler is unable to type-check this expression in reasonable time" in `MainWindow.swift`. The text of the missing-pin row was a single large expression (two `L(...)` calls, `prefix(3).joined()`, a ternary and four `+` concatenations). It passed on fast machines and timed out on GitHub's runner. It is now the named function `usedByLine(_:)`, shared by both places that build that line.
- `clean_rust.sh` could run shell code taken from a directory name. It pasted each path found by `find` into an `sh -c` string, so a folder name containing a quote, `;` or `$(...)` would have been executed by a script that runs `rm -rf`. It now reads `find -print0` output through a `read` loop and never builds a command from a path.
- `clean_rust.sh` had no shebang, and deleted immediately with no dry run or prompt, unlike `clean_flutter.sh` and `clean_node.sh`. It now starts with `#!/usr/bin/env bash` and supports `-n` / `--dry-run`, `-y` / `--yes`, `-h` / `--help` and an optional path argument. It lists each `target/` with its size and a total before asking, and still only removes a `target/` that has a `Cargo.toml` beside it.
- `clean_node.sh`: removed an unused `TOTAL_FREED` variable, and the confirmation prompt now uses `read -r` so backslashes in the answer are not altered.
- `clean_flutter.sh` broke on project paths containing spaces or newlines, like `clean_rust.sh` before it. It found `pubspec.yaml` files with `find | xargs -n1 dirname | sort -u` (ShellCheck SC2038); it now uses `find -print0 | sort -z` read through a `while IFS= read -r -d ''` loop. A prefix strip, `${proj#$ROOT/}`, is now `${proj#"$ROOT"/}` so `$ROOT` is not treated as a pattern (SC2295). Neither was silenced with a `shellcheck disable` comment.
- `clean_flutter.sh` used `PROJECTS[$TOTAL]=`, but an array subscript is already an arithmetic context, so the `$` was unnecessary (ShellCheck SC2004). It is now `PROJECTS[TOTAL]=`. This was the last finding in the CI shellcheck job.
- MCP tool failures were returned as successful results containing an `error` field, so MCP's `is_error` flag was false. A client checking that flag could read a refused `clean` as a success and tell the user something was deleted when nothing was. Failures (a bad, used or expired `confirm_token`, ids that do not match the preview, a missing app, a timeout, a non-zero exit) now raise `ToolError`. `skipped` entries deliberately still come back as normal results, since a pinned item being refused is information for the model to relay, not a failure.

## [0.2.0]

### Added
- DiskCleanUI: a **Versions** section (Flutter via fvm, Node via nvm, Android SDK, Go) with pin detection for each. Android now covers `build-tools`, `platforms` and `cmake` as well as NDK; Go covers `/usr/local/go`, `~/sdk`, Homebrew, goenv, gvm and `~/go/bin` tools.
- `engines.node` ranges, `.node-version`, `.nvmrc` and `go.mod` directives count as pins; pinned-but-not-installed versions are listed. `flutter.ndkVersion` is treated as an implicit pin on the active Flutter's NDK.
- Go module and build caches are removed with `go clean -modcache` / `go clean -cache`. Sudo-only items (`/usr/local/go`, system JDKs) appear under *Do it yourself*.

### Changed
- fvm and NDK items moved out of the *Needs rebuild* tier into **Versions**; removal now prefers the manager's own command (`fvm remove`, `sdkmanager --uninstall`) and falls back to deleting the folder.
- The active/global version and the newest of each kind are always locked. There is no switch/activate control for any toolchain.

## [0.1.0] - 2026-12-09

### Added
- Report scripts under `scripts/report/`: `disk_report.py` (full report), `check_system_data.py`, `check_system_data_2.py`, `check_android_flutter.py`.
- Clean scripts under `scripts/clean/`: `clean_flutter.sh` (with `-n` dry run and `-m` manual mode), `clean_node.sh` (with `-y`), `clean_rust.sh`.
- DiskCleanUI, a SwiftUI menu-bar and window app with scan, tiered results, pinned-version detection, a *Dry run* switch and an in-app report view.
- English and Thai READMEs, plus a reference guide on reading disk usage correctly (`docs/`).
- MIT license, contributing guide, issue templates and a CI workflow.

