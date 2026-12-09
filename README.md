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

## Usage

### Reports

```bash
# Full report (recommended)
python3 scripts/report/disk_report.py > full_report.txt 2>&1 && cat full_report.txt

# Individual parts
python3 scripts/report/check_system_data.py > result.txt 2>&1
python3 scripts/report/check_system_data_2.py > result.txt 2>&1
python3 scripts/report/check_android_flutter.py > result.txt 2>&1
```

### Clean scripts

```bash
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry run first, always
bash scripts/clean/clean_flutter.sh ~/Projects      # really delete
bash scripts/clean/clean_node.sh ~/Projects         # asks y/n before deleting
bash scripts/clean/clean_node.sh -y ~/Projects      # no prompt (non-interactive use)
bash scripts/clean/clean_rust.sh -n ~/Projects      # dry run: list target/ folders and sizes
bash scripts/clean/clean_rust.sh ~/Projects         # asks y/n before deleting (-y skips the prompt)
bash scripts/clean/clean_node.sh --lang th ~/Projects   # print Thai (en or th), on any of the three
```

`clean_flutter.sh` also takes `-m` (manual mode: delete build files without needing the Flutter SDK).

`clean_rust.sh` takes `-n` / `--dry-run`, `-y` / `--yes` and `-h` / `--help`. The path is optional and defaults to `~/Documents`. It only removes `target/` folders that sit next to a `Cargo.toml`.

All three scripts print English or Thai. The language is chosen in this order: `--lang en|th` or the `DISKCLEAN_LANG` environment variable, then the locale (`LC_ALL`, `LC_MESSAGES`, `LANG`; Thai if any of them asks for Thai), then English. `-h` prints its usage in the selected language. An unknown value, such as `--lang xx`, exits with status 2.

### The app

DiskCleanUI lives in the menu bar and opens a window. **Scan** measures real on-disk size (`du -sk`) on `/System/Volumes/Data`, detects pinned versions, and lists everything by tier. Keep **Dry run** on until you have read what it will remove. It scans `~/Documents` for projects. The **Report** section runs `scripts/report/disk_report.py` and shows the output; the app finds the repo through `Contents/Resources/repo_root.txt`, written by `make_app.sh`, so rebuild the app if you move the checkout. The interface is available in English and Thai: switch with the **EN / ไทย** control in the window toolbar, and on first run the app follows your system language.

#### The Versions section

The **Versions** sidebar row (between *Pick yourself* and *Do it yourself*) manages toolchain versions in four groups. A group only appears if that toolchain is installed; its badge shows the offerable total.

| Group | Where it looks | Removal |
|---|---|---|
| Flutter, fvm | `~/fvm/versions`; global = the `~/fvm/default` symlink; pins from `.fvmrc` (`flutter`) and `.fvm/fvm_config.json` (`flutterSdkVersion`) | `fvm remove <version>` |
| Node, nvm | `~/.nvm/versions/node`; default = the file `~/.nvm/alias/default`; pins from `.node-version`, `.nvmrc` and `package.json` `engines.node` ranges | delete the version folder |
| Android SDK | `~/Library/Android/sdk`: `ndk`, `build-tools`, `platforms`, `cmake` | `sdkmanager --uninstall`, falling back to deleting the folder (the log says which was used) |
| Go | `~/sdk/goX.Y.Z`, Homebrew `go` / `go@X.Y`, `~/.goenv`, `~/.gvm`, and the tools in `~/go/bin` (listed one by one) | folder delete, `brew uninstall`, or file delete |

Rules that hold for every group:

- **List and remove only.** There is no switch/activate button. These managers work by rewriting `PATH` in your shell profile, so a GUI switch would either do nothing or leave open terminals out of sync with new ones. In particular nvm is a shell function, and `nvm use` only affects the shell that calls it.
- **Never offered:** the active/global version, the newest of each kind, and any version a project pins. They are shown locked, with the reason; expand the lock row to see "used by <project>".
- **Pins by range.** A `package.json` `engines.node` range pins every installed Node version that satisfies it. A pin whose version is not installed (for example `.node-version` asking for a Node you no longer have) is listed as "pinned but not installed".
- **Android.** `build-tools`, `platforms` and `cmake` are only weakly pinned (`buildToolsVersion`, `compileSdk`, `targetSdk` in Gradle files; most projects let the Android Gradle Plugin choose build-tools). So the app always keeps the newest of each kind plus anything a Gradle file names, and offers only the rest. Projects using `flutter.ndkVersion` have no number written down: it is resolved from the active Flutter SDK, so the app treats it as an implicit pin on that NDK and warns that the NDK group can need a version nothing pins explicitly.
- **Go.** `go.mod` `go` lines are minimums, not exact versions: the app locks only an SDK that matches a directive (`1.21` matches go1.21.x, `1.21.6` matches exactly). A directive newer than every installed SDK is listed under "needs a newer Go than installed". An SDK installed by the `.pkg` (`/usr/local/go`) needs `sudo` to remove, so it appears locked here and as a copy-the-command item under *Do it yourself*, as do system JDKs. Go's **caches are not versions**: the module cache and build cache sit in the normal tiers, and are removed only with `go clean -modcache` / `go clean -cache` (the module cache is read-only, and a plain delete fails partway and leaves it corrupt).

`sdkmanager` is not on `PATH` and needs a JDK: the app looks in `cmdline-tools/*/bin` and uses Android Studio's bundled JDK (or `JAVA_HOME` / the system JDK). Its deprecation warning is ignored; success is judged by exit code and by the folder being gone.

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

## Where the space usually goes

Measured sizes from a real developer machine, largest first:

| Item | Size before | Notes |
|---|---|---|
| `~/Library/Android/sdk` | 36 GB | `ndk` alone was 23 GB across 9 versions, the champion |
| `/Library/Developer/CoreSimulator` | 19 GB | 16 GB is the iOS runtime image, on a separate APFS container |
| `/opt/homebrew` | 16 GB | Cellar 15 GB (llvm 5.2 GB, proj 1.5 GB, qt 822 MB) |
| `~/Library/Application Support/Claude` | 14 GB | `vm_bundles` 11 GB, the desktop app's VM |
| `~/.android/avd` | 11 GB | emulator images |
| `Docker.raw` | 60 GB apparent / **9.3 GB real** | sparse file, do not panic |
| `/usr/local/share/dotnet` | 9.1 GB | |
| `~/Library/Android/sdk/system-images` | 8.4 GB | |
| ~40 `node_modules` + `.next` | ~9 GB | |
| 105 Flutter project builds | ~8 GB | |
| `~/fvm` | 6.8 GB | 3 SDKs, all pinned, none removable |
| `~/.cocoapods/repos` | 5.8 GB | |
| `~/Downloads` | 4.2 GB | contained real work files |
| `~/Library/pnpm` | 3.9 GB | |
| `~/.cache` / `~/.dartServer` / `~/.sonarlint` | 2.8 GB / 972 MB / 927 MB | toolchain leftovers |
| `~/Library/Caches/Google` | 2.6 GB | Chrome + Android Studio |
| `~/Library/Application Support/com.apple.wallpaper` | 1.5 GB | downloaded aerial videos |
| `~/Library/Caches/Adobe` | 1.1 GB | |
| `~/Library/Caches/go-build` | 760 MB | |

Empty on that machine (do not go looking): Xcode `Archives`, `iOS DeviceSupport`, `MobileSync/Backup`, `/var/vm` (sleepimage).

## Cleanup recipes

Replace paths with your own. Anything in the rebuildable tier will be downloaded or rebuilt on next use.

### 🔴 Safe to delete now (no impact on your work)

```bash
rm -rf ~/.gradle/caches                      # Gradle cache
rm -rf ~/Library/Logs/DiagnosticReports/*    # crash reports

# Rust target/ directories (or use scripts/clean/clean_rust.sh)
find ~/Projects -name "target" -type d -maxdepth 6 | \
  xargs -I{} sh -c 'test -f "$(dirname {})/Cargo.toml" && rm -rf "{}"'

# APFS local snapshots (Time Machine)
tmutil listlocalsnapshots /          # look first; only a header line = none exist
sudo tmutil deletelocalsnapshots /

# Toolchain leftovers - check sizes, then delete (all regenerate themselves)
du -sh ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build \
       ~/Library/Developer/Xcode/DerivedData \
       "$HOME/Library/Application Support/com.apple.wallpaper" 2>/dev/null
rm -rf ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build
rm -rf ~/Library/Developer/Xcode/DerivedData
rm -rf "$HOME/Library/Application Support/com.apple.wallpaper"   # 1.5 GB, re-downloads when you pick an aerial wallpaper
```

Skip on Apple Silicon: the hibernation image. There was no `sleepimage` to delete and `pmset -g` already showed `hibernatemode 0`. That advice only applies to older Intel Macs (`pmset -g | grep hibernatemode`).

### 🟡 Deletable, but must be downloaded / rebuilt

**Android NDK (23 GB across 9 versions).** NDKs pile up from every project you ever built. Do not delete blindly, because projects pin versions in `build.gradle`.

```bash
# 1) what is installed
du -sh ~/Library/Android/sdk/ndk/* | sort -rh

# 2) which versions do projects pin?
grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' \
  --include=build.gradle --include=build.gradle.kts ~/Projects 2>/dev/null \
  | grep -oE '[0-9][0-9.]+' | sort -u

# 3) keep every pinned version plus the newest; delete the rest
rm -rf ~/Library/Android/sdk/ndk/<version>
```

Result of one real run: 23 GB down to 4 kept versions, and the whole SDK from 36 GB to 15 GB.

Caveat: 45 projects used `flutter.ndkVersion`, where the Flutter SDK (not the repo) decides the version. Gradle may download a new NDK on the next build: slow, not broken. Count them with
`grep -rl 'flutter.ndkVersion' --include=build.gradle --include=build.gradle.kts ~/Projects | wc -l`.

**iOS Simulator (19 GB).** No Xcode GUI needed:

```bash
xcrun simctl list devices
xcrun simctl delete all               # or: xcrun simctl delete unavailable
xcrun simctl runtime list             # the big runtime images live here
xcrun simctl runtime delete all
```

`/Library/Developer/CoreSimulator` went from 19 GB to 5.2 MB. The runtime image sits on a separate APFS container, so look at `/Library/Developer`, not only `~/Library/Developer` (see [docs](docs/reading-disk-usage.md)). Getting it back is about 8 GB via Xcode -> Settings -> Components (GUI only).

**fvm (Flutter SDKs, 6.8 GB).**

```bash
fvm list
find ~/Projects -name .fvmrc -o -name fvm_config.json | xargs cat 2>/dev/null   # which project pins what
fvm remove <version>                                                          # only versions nobody pins
```

`.fvmrc` uses the key `"flutter"`; the older `fvm_config.json` uses `"flutterSdkVersion"`. Keep pinned versions plus the newest. In the measured run all 3 SDKs were pinned, so none could be removed.

**Android AVD / emulator (11 GB), SDK platforms and system images (8.4 GB).**

```bash
~/Library/Android/sdk/emulator/emulator -list-avds
~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager list avd
~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager delete avd -n <name>
rm -rf ~/.android/avd                  # delete all

sdkmanager --list_installed
sdkmanager --uninstall "platforms;android-XX" "system-images;android-XX;google_apis;arm64-v8a"
```

If these are not on your PATH:
`export PATH="$HOME/Library/Android/sdk/emulator:$HOME/Library/Android/sdk/cmdline-tools/latest/bin:$PATH"`.
Google marks `sdkmanager` as deprecated in favour of `android sdk` in the same folder, but it still works.

**Homebrew (16 GB).**

```bash
du -sh /opt/homebrew/Cellar/* | sort -rh | head -20
brew cleanup --prune=all
brew uninstall llvm                    # 5.2 GB, if unused
```

**pub / CocoaPods / npm / pnpm.**

```bash
fvm dart pub cache clean               # or: rm -rf ~/.pub-cache
rm -rf ~/.cocoapods/repos              # 5.8 GB, `pod install` clones it back
pnpm store prune                       # ~/Library/pnpm, 3.9 GB
npm cache clean --force
```

**Docker.**

```bash
docker images
docker ps -a
docker volume ls                       # check volumes first
docker system prune -a --volumes       # WARNING: removes volumes too
```

### 🔵 Partial (you choose)

```bash
du -sh ~/Library/Caches/Google/*       # Chrome + Android Studio, 2.6 GB
rm -rf ~/Library/Caches/Google/Chrome  # cache only; history, passwords and bookmarks live elsewhere
rm -rf ~/Library/Caches/Adobe          # 1.1 GB

# project builds
bash scripts/clean/clean_flutter.sh -n ~/Projects    # 105 projects, ~8 GB
bash scripts/clean/clean_node.sh ~/Projects          # node_modules + .next, ~9 GB

du -sh /Applications/* | sort -rh | head -20
du -sh /Library/Developer/* | sort -rh
```

Uninstall unused apps through Finder or `brew uninstall --cask <app>`.

### ⚠️ Careful: do not delete blindly

| Item | Why | Do this instead |
|---|---|---|
| `~/Library/Application Support/Claude` (14 GB) | VM of a running app; deleting it while open crashes the app | Quit the app first, then delete `vm_bundles` |
| `Docker.raw` (9.3 GB real) | Deleting it loses **all images and volumes**, possibly real databases | Open Docker Desktop and run `docker system prune -a --volumes` after checking `docker volume ls` |
| `/usr/local/share/dotnet` (9.1 GB) | Outside home, needs root | `sudo rm -rf /usr/local/share/dotnet` |
| `~/Downloads` (4.2 GB) | Real work files are mixed in with installers | `ls -lhS ~/Downloads \| head -30` and choose by hand |
| Pinned fvm SDKs and NDKs | Builds break until re-downloaded | Check pins first (see above) |
| `~/Library/CloudStorage/*` | Large files here are often cloud on-demand and use no disk | Do not bother, deleting frees nothing |

## Documentation

- [Reading disk usage correctly](docs/reading-disk-usage.md): the `df /` trap, sparse files, `du` overcounting hardlinks, root-only space, APFS snapshots and containers.
- Contributing: [CONTRIBUTING.md](CONTRIBUTING.md). History: [CHANGELOG.md](CHANGELOG.md).

## License

[MIT](LICENSE)
