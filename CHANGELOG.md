# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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

