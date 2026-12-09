# The app

**English** | [ไทย](app.th.md)


DiskCleanUI lives in the menu bar and opens a window. **Scan** measures real on-disk size (`du -sk`) on `/System/Volumes/Data`, detects pinned versions, and lists everything by tier. Keep **Dry run** on until you have read what it will remove. It scans `~/Documents` for projects. The **Report** section runs `scripts/report/disk_report.py` and shows the output; the app finds the repo through `Contents/Resources/repo_root.txt`, written by `make_app.sh`, so rebuild the app if you move the checkout. The interface is available in English and Thai: switch with the **EN / ไทย** control in the window toolbar, and on first run the app follows your system language.

## The Versions section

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

← [README](../README.md)
