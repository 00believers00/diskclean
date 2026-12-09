# Cleanup recipes

**English** | [ไทย](recipes.th.md)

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


Replace paths with your own. Anything in the rebuildable tier will be downloaded or rebuilt on next use.

## 🔴 Safe to delete now (no impact on your work)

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

## 🟡 Deletable, but must be downloaded / rebuilt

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

`/Library/Developer/CoreSimulator` went from 19 GB to 5.2 MB. The runtime image sits on a separate APFS container, so look at `/Library/Developer`, not only `~/Library/Developer` (see [docs](reading-disk-usage.md)). Getting it back is about 8 GB via Xcode -> Settings -> Components (GUI only).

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

## 🔵 Partial (you choose)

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

## ⚠️ Careful: do not delete blindly

| Item | Why | Do this instead |
|---|---|---|
| `~/Library/Application Support/Claude` (14 GB) | VM of a running app; deleting it while open crashes the app | Quit the app first, then delete `vm_bundles` |
| `Docker.raw` (9.3 GB real) | Deleting it loses **all images and volumes**, possibly real databases | Open Docker Desktop and run `docker system prune -a --volumes` after checking `docker volume ls` |
| `/usr/local/share/dotnet` (9.1 GB) | Outside home, needs root | `sudo rm -rf /usr/local/share/dotnet` |
| `~/Downloads` (4.2 GB) | Real work files are mixed in with installers | `ls -lhS ~/Downloads \| head -30` and choose by hand |
| Pinned fvm SDKs and NDKs | Builds break until re-downloaded | Check pins first (see above) |
| `~/Library/CloudStorage/*` | Large files here are often cloud on-demand and use no disk | Do not bother, deleting frees nothing |

← [README](../README.md)
