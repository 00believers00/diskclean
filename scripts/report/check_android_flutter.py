#!/usr/bin/env python3
"""
Android Studio & Flutter Disk Usage Analyzer
"""

import subprocess
from pathlib import Path

def human_size(b):
    for u in ['B','KB','MB','GB','TB']:
        if b < 1024: return f"{b:.1f} {u}"
        b /= 1024
    return f"{b:.1f} TB"

def dir_size(path):
    """ขนาดที่ใช้จริงบนดิสก์ (du -sk นับ block ไม่ใช่ apparent size)

    ใช้ได้ทั้งไฟล์และโฟลเดอร์ — sparse file จะได้ขนาดจริง
    """
    try:
        r = subprocess.run(['du','-sk', str(path)], capture_output=True, text=True, timeout=60)
        # du อาจคืน exit != 0 ถ้ามี subdir อ่านไม่ได้ แต่ยังพิมพ์ยอดรวมออกมา
        if r.stdout.strip():
            return int(r.stdout.split()[0]) * 1024
    except: pass
    return 0

def path_exists(path):
    try:
        return path.exists()
    except (PermissionError, OSError):
        return False

def human_sort_key(name):
    """เรียงเวอร์ชันแบบตัวเลข (23.1.7779620 < 27.0.12077973)"""
    try:
        return [int(x) for x in name.split('.')]
    except ValueError:
        return [0]

home = Path.home()
results = {}
notes = {}      # name -> ข้อความเตือน
breakdowns = {} # name -> [(label, size), ...]

# ── Android Studio ──────────────────────────────────────
print("⏳ ตรวจ Android Studio...")

android_paths = {
    "Android SDK":              home / "Library/Android/sdk",
    "Android NDK":              home / "Library/Android/sdk/ndk",
    "Android system-images":    home / "Library/Android/sdk/system-images",
    "AVD (Emulators)":          home / ".android/avd",
    "Android Studio cache":     home / "Library/Caches/Google/AndroidStudio*",
    "Android Studio config":    home / "Library/Application Support/Google/AndroidStudio*",
    "Gradle cache":             home / ".gradle",
    "Android build cache":      home / ".android/build-cache",
    "Kotlin compiler cache":    home / ".kotlin",
    "Maven local repo":         home / ".m2",
}

for name, path in android_paths.items():
    # handle glob patterns
    if '*' in str(path):
        parent = path.parent
        pattern = path.name
        total = 0
        if path_exists(parent):
            try:
                for p in parent.glob(pattern):
                    total += dir_size(p)
            except: pass
        results[name] = total
    else:
        results[name] = dir_size(path) if path_exists(path) else 0

# ndk / system-images อยู่ *ใน* Android SDK — หักออกไม่ให้ยอดรวมนับซ้ำ
_sdk_total = results.pop("Android SDK", 0)
_sdk_rest = _sdk_total - results.get("Android NDK", 0) - results.get("Android system-images", 0)
if _sdk_total:
    results["Android SDK (ส่วนที่เหลือ)"] = max(_sdk_rest, 0)
    notes["Android SDK (ส่วนที่เหลือ)"] = (
        f"ทั้ง ~/Library/Android/sdk = {human_size(_sdk_total)} "
        "(ndk + system-images แยกบรรทัดด้านล่าง ไม่ได้นับซ้ำ)"
    )

# NDK แยกตามเวอร์ชัน — ตัวนี้คือที่ซ่อนพื้นที่เยอะสุด (รอบจริง 23 GB / 9 เวอร์ชัน)
ndk_dir = home / "Library/Android/sdk/ndk"
if path_exists(ndk_dir):
    ndk_versions = []
    try:
        for v in ndk_dir.iterdir():
            if v.is_dir():
                ndk_versions.append((v.name, dir_size(v)))
    except (PermissionError, OSError):
        pass
    ndk_versions.sort(key=lambda x: human_sort_key(x[0]))
    breakdowns["Android NDK"] = ndk_versions
    if len(ndk_versions) > 1:
        notes["Android NDK"] = (
            f"{len(ndk_versions)} เวอร์ชัน — ห้ามลบมั่ว โปรเจกต์ pin เวอร์ชันไว้ "
            "เช็กก่อนด้วย: grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' "
            "--include=build.gradle --include=build.gradle.kts ~/Documents | "
            "grep -oE '[0-9][0-9.]+' | sort -u   (เก็บที่ pin + ตัวใหม่สุด)"
        )

# AVD
if results.get("AVD (Emulators)"):
    notes["AVD (Emulators)"] = (
        "ดู: ~/Library/Android/sdk/emulator/emulator -list-avds | "
        "ลบ: ~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager delete avd -n <name> "
        "| ลบหมด: rm -rf ~/.android/avd"
    )
if results.get("Android system-images"):
    notes["Android system-images"] = (
        "sdkmanager --list_installed / --uninstall \"system-images;android-XX;...\" "
        "(sdkmanager อยู่ที่ ~/Library/Android/sdk/cmdline-tools/latest/bin/)"
    )

# ── Flutter ─────────────────────────────────────────────
print("⏳ ตรวจ Flutter...")

flutter_paths = {
    "Flutter SDK":              home / "flutter",
    "Flutter SDK (dev)":        home / "development/flutter",
    "fvm (Flutter SDK หลายเวอร์ชัน)": home / "fvm",
    "Flutter pub cache":        home / ".pub-cache",
    "Flutter tool cache":       home / ".flutter",
    "Dart SDK cache":           home / ".dart",
    "Dart analysis server":     home / ".dartServer",
    "Dart pub cache (old)":     home / ".pub",
    "Flutter local engine":     home / "engine",
    "CocoaPods repos":          home / ".cocoapods",
    "pnpm store":               home / "Library/pnpm",
    "~/.cache (toolchain รวม)": home / ".cache",
    "SonarLint":                home / ".sonarlint",
}

for name, path in flutter_paths.items():
    results[name] = dir_size(path) if path_exists(path) else 0

# fvm — แยกตามเวอร์ชัน + บอกวิธีหาว่าโปรเจกต์ไหน pin อะไรไว้
fvm_versions_dir = home / "fvm/versions"
if path_exists(fvm_versions_dir):
    fvm_list = []
    try:
        for v in fvm_versions_dir.iterdir():
            if v.is_dir():
                fvm_list.append((v.name, dir_size(v)))
    except (PermissionError, OSError):
        pass
    fvm_list.sort(key=lambda x: x[1], reverse=True)
    breakdowns["fvm (Flutter SDK หลายเวอร์ชัน)"] = fvm_list
    notes["fvm (Flutter SDK หลายเวอร์ชัน)"] = (
        "ดู: fvm list | หา pin: find ~/Documents -name .fvmrc -o -name fvm_config.json "
        "| xargs cat 2>/dev/null | ลบ: fvm remove <version>  "
        "(เก็บที่ pin + ตัวใหม่สุด — ถ้า pin หมดก็ลบไม่ได้)"
    )

if results.get("CocoaPods repos"):
    notes["CocoaPods repos"] = "rm -rf ~/.cocoapods/repos — pod install จะ clone กลับมาเอง"
if results.get("pnpm store"):
    notes["pnpm store"] = "pnpm store prune"
if results.get("Flutter pub cache"):
    notes["Flutter pub cache"] = (
        "dart pub cache clean (ถ้า dart ไม่อยู่บน PATH เพราะใช้ fvm: "
        "fvm dart pub cache clean หรือ rm -rf ~/.pub-cache)"
    )

# also check $FLUTTER_ROOT from env
import os
flutter_root = os.environ.get("FLUTTER_ROOT")
if flutter_root:
    p = Path(flutter_root)
    known = [str(home/"flutter"), str(home/"development/flutter")]
    if path_exists(p) and str(p) not in known and not str(p).startswith(str(home/"fvm")):
        results["Flutter SDK ($FLUTTER_ROOT)"] = dir_size(p)

# ── Project build folders ────────────────────────────────
print("⏳ ตรวจ build folders ในโปรเจกต์...")

search_dirs = [
    home / "Documents",
    home / "Developer",
    home / "Projects",
    home / "dev",
    home / "workspace",
    home / "Desktop",
]

build_total = 0
build_detail = []

for base in search_dirs:
    if not base.exists():
        continue
    try:
        # Android build folders
        for build in base.rglob("build"):
            if ".gradle" in str(build) or "node_modules" in str(build):
                continue
            if any(p in str(build) for p in ["/.pub-cache/", "/flutter/", "/sdk/"]):
                continue
            try:
                if build.is_dir():
                    s = dir_size(build)
                    if s > 50 * 1024 * 1024:
                        build_detail.append((str(build.parent.relative_to(home)), s))
                        build_total += s
            except: pass
    except (PermissionError, TimeoutError, OSError):
        pass

build_detail.sort(key=lambda x: x[1], reverse=True)
results["__build_detail__"] = build_detail
results["Project build/ folders"] = build_total

# ── สรุป ────────────────────────────────────────────────
print("\n" + "="*60)
print("  📊 Android Studio & Flutter")
print("="*60)

# แยก build detail ออกก่อน sort
build_detail_list = results.pop("__build_detail__", [])

sorted_r = sorted(results.items(), key=lambda x: x[1], reverse=True)
grand = sum(v for _, v in sorted_r)

for name, size in sorted_r:
    if size == 0 and name not in notes:
        continue
    bar = "█" * int(size / (grand+1) * 25)
    print(f"\n  {name}")
    print(f"  ขนาด : {human_size(size)}  {bar}")
    if name in notes:
        print(f"  ℹ️  {notes[name]}")
    if name in breakdowns:
        for label, s in breakdowns[name]:
            print(f"    • {label}: {human_size(s)}")
    if name == "Project build/ folders" and build_detail_list:
        for proj, s in build_detail_list[:6]:
            print(f"    • ~/{proj}: {human_size(s)}")

print(f"\n{'='*60}")
print(f"  รวมที่ตรวจพบ : {human_size(grand)}")
print(f"{'='*60}")

print("""
💡 คำแนะนำลด (เรียงตามผลลัพธ์จริง):
  🏆 Android NDK    → เช็ก pin ก่อน แล้ว rm -rf ~/Library/Android/sdk/ndk/<version>
                      grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' --include=build.gradle \\
                        --include=build.gradle.kts ~/Documents | grep -oE '[0-9][0-9.]+' | sort -u
                      ⚠️ โปรเจกต์ที่ใช้ flutter.ndkVersion ไม่ได้ pin ใน repo
                         Gradle อาจโหลด NDK ใหม่ตอน build — ช้า แต่ไม่พัง
  AVD Emulators     → ~/Library/Android/sdk/emulator/emulator -list-avds
                      ~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager delete avd -n <name>
                      rm -rf ~/.android/avd   (ลบหมด)
  system-images     → sdkmanager --uninstall "system-images;android-XX;google_apis;arm64-v8a"
  Android SDK       → sdkmanager --list_installed  แล้ว --uninstall "platforms;android-XX"
                      (sdkmanager อยู่ที่ ~/Library/Android/sdk/cmdline-tools/latest/bin/)
  Gradle cache      → rm -rf ~/.gradle/caches
  Build cache       → rm -rf ~/.android/build-cache
  fvm SDKs          → fvm list ; fvm remove <version>   (เก็บที่ pin + ตัวใหม่สุด)
  Flutter pub cache → fvm dart pub cache clean  (หรือ rm -rf ~/.pub-cache)
  CocoaPods         → rm -rf ~/.cocoapods/repos
  pnpm              → pnpm store prune
  Project builds    → bash scripts/clean/clean_flutter.sh -n ~/Documents  (dry-run ก่อน)
""")