#!/usr/bin/env python3
"""
macOS System Data - Full Report
รวมทุกหมวดในรันเดียว
"""

import argparse
import datetime
import json
import os
import subprocess
import sys
from pathlib import Path

parser = argparse.ArgumentParser(
    description="Scan this Mac for the biggest disk hogs (dev tools, caches, app data) "
                "and print a ranked report. Read-only: nothing is deleted.",
)
parser.add_argument(
    "--json", action="store_true",
    help="print machine-readable JSON (sizes in KB) on stdout instead of the "
         "human-readable report; progress messages go to stderr",
)
args = parser.parse_args()

# In --json mode stdout must carry only the JSON document, so every print()
# below (progress lines, banner) is sent to stderr; the JSON is written to the
# real stdout at the end.
_real_stdout = sys.stdout
if args.json:
    sys.stdout = sys.stderr

def human_size(b):
    for u in ['B','KB','MB','GB','TB']:
        if b < 1024: return f"{b:.1f} {u}"
        b /= 1024
    return f"{b:.1f} TB"

def dir_size(path, timeout=60):
    """ขนาดที่ใช้จริงบนดิสก์ (du -sk นับ block ไม่ใช่ apparent size)

    ใช้ได้ทั้งไฟล์และโฟลเดอร์ — sparse file อย่าง Docker.raw จะได้ ~9 GB
    ไม่ใช่ 60 GB ตามที่ `ls -lh` / stat().st_size บอก
    """
    try:
        r = subprocess.run(['du','-sk', str(path)], capture_output=True, text=True, timeout=timeout)
        # du คืน exit != 0 ได้ถ้ามี subdir ที่อ่านไม่ได้ แต่ยังพิมพ์ยอดรวมออกมา
        if r.stdout.strip():
            return int(r.stdout.split()[0]) * 1024
    except: pass
    return 0

def path_exists(path):
    """exists() ที่ไม่ระเบิดเวลาไม่มีสิทธิ์อ่าน parent"""
    try:
        return path.exists()
    except (PermissionError, OSError):
        return False

def version_key(name):
    try:
        return [int(x) for x in name.split('.')]
    except ValueError:
        return [0]

def run(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30, shell=True)
        return r.stdout.strip()
    except: return ""

home = Path.home()
results = {}  # name -> {size, detail?, note?, top?, count?}
SKIP_DIRS = {'CloudStorage', 'OneDrive', 'Dropbox', 'Google Drive', 'iCloud Drive'}

print("=" * 62)
print("  macOS System Data - Full Report")
print("=" * 62)

# ════════════════════════════════════════════
# SECTION 1: DEV TOOLS
# ════════════════════════════════════════════

# Xcode
print("\n⏳ Xcode & iOS Simulator...")
xcode_paths = {
    "DerivedData":       home / "Library/Developer/Xcode/DerivedData",
    "Archives":          home / "Library/Developer/Xcode/Archives",
    "iOS DeviceSupport": home / "Library/Developer/Xcode/iOS DeviceSupport",
    "CoreSimulator (~)": home / "Library/Developer/CoreSimulator",
    # ก้อนใหญ่จริงอยู่นอก home — runtime image ของ simulator
    "/Library/Developer": Path("/Library/Developer"),
    "/Library/Developer/CoreSimulator": Path("/Library/Developer/CoreSimulator"),
    # runtime image อยู่บน APFS container แยก (เครื่องนี้คือ disk5) — du ใน ~ มองไม่เห็น
    "/Library/Developer/CoreSimulator/Volumes": Path("/Library/Developer/CoreSimulator/Volumes"),
}
xcode_total, xcode_detail = 0, {}
for k, p in xcode_paths.items():
    if path_exists(p):
        s = dir_size(p)
        # /Library/Developer ครอบ CoreSimulator อยู่แล้ว — นับยอดรวมแค่ตัวแม่
        if not k.startswith("/Library/Developer/"):
            xcode_total += s
        if s > 1024*1024: xcode_detail[k] = s
results["Xcode & iOS Simulator"] = {
    "size": xcode_total,
    "detail": xcode_detail,
    "note": "xcrun simctl delete all  +  xcrun simctl runtime delete all "
            "(ดูก่อน: xcrun simctl runtime list) — โหลดกลับ ~8 GB ผ่าน Xcode > Settings > Components",
}

# Android Studio
print("⏳ Android Studio...")
android_paths = {
    "Android SDK":      home / "Library/Android/sdk",
    "AVD Emulators":    home / ".android/avd",
    "Gradle cache":     home / ".gradle",
    "Build cache":      home / ".android/build-cache",
    "Maven (.m2)":      home / ".m2",
    "Kotlin cache":     home / ".kotlin",
}
android_total, android_detail = 0, {}
for k, p in android_paths.items():
    if path_exists(p):
        s = dir_size(p)
        android_total += s
        if s > 50*1024*1024: android_detail[k] = s
# ndk / system-images อยู่ใน Android SDK อยู่แล้ว — โชว์เป็น detail ไม่บวกเข้ายอดรวมซ้ำ
for sub in ["ndk", "system-images", "platforms", "build-tools"]:
    p = home / "Library/Android/sdk" / sub
    if path_exists(p):
        s = dir_size(p)
        if s > 50*1024*1024: android_detail[f"  sdk/{sub}"] = s
# Android Studio config/cache (glob)
for pattern_base, pattern in [
    (home / "Library/Caches/Google", "AndroidStudio*"),
    (home / "Library/Application Support/Google", "AndroidStudio*"),
]:
    if path_exists(pattern_base):
        try:
            for p in pattern_base.glob(pattern):
                s = dir_size(p)
                android_total += s
                if s > 50*1024*1024: android_detail[p.name] = s
        except: pass
results["Android Studio"] = {"size": android_total, "detail": android_detail}

# Android NDK แยกตามเวอร์ชัน — ตัวทำแต้มสูงสุด (รอบจริง 23 GB / 9 เวอร์ชัน)
print("⏳ Android NDK (แยกตามเวอร์ชัน)...")
ndk_dir = home / "Library/Android/sdk/ndk"
ndk_list = []
if path_exists(ndk_dir):
    try:
        for v in ndk_dir.iterdir():
            if v.is_dir():
                ndk_list.append((v.name, dir_size(v)))
    except (PermissionError, OSError): pass
ndk_list.sort(key=lambda x: version_key(x[0]))
ndk_entry = {"size": sum(s for _, s in ndk_list), "top": ndk_list}
if len(ndk_list) > 1:
    ndk_entry["note"] = (
        f"{len(ndk_list)} เวอร์ชัน — ห้ามลบมั่ว! โปรเจกต์ pin ไว้ใน build.gradle "
        "เช็กก่อน: grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' --include=build.gradle "
        "--include=build.gradle.kts ~/Documents | grep -oE '[0-9][0-9.]+' | sort -u "
        "→ เก็บที่ pin + ตัวใหม่สุด, ที่เหลือ rm -rf ~/Library/Android/sdk/ndk/<version> "
        "(โปรเจกต์ที่ใช้ flutter.ndkVersion ไม่ได้ pin ใน repo → Gradle อาจโหลดใหม่ ช้าแต่ไม่พัง)"
    )
results["Android NDK (อยู่ใน Android SDK)"] = ndk_entry
# หัก NDK ออกจากยอด Android Studio ไม่ให้ยอดรวมนับซ้ำ
if ndk_entry["size"]:
    results["Android Studio"]["size"] = max(android_total - ndk_entry["size"], 0)
    results["Android Studio"]["note"] = (
        f"ยอดนี้หัก NDK ({human_size(ndk_entry['size'])}) ออกแล้ว ไม่ได้นับซ้ำ"
    )

# Flutter
print("⏳ Flutter & Dart...")
flutter_candidate_paths = [
    home / "flutter",
    home / "development/flutter",
    home / "dev/flutter",
    Path("/opt/flutter"),
]
flutter_root_env = os.environ.get("FLUTTER_ROOT")
if flutter_root_env:
    flutter_candidate_paths.insert(0, Path(flutter_root_env))

flutter_sdk_size = 0
for p in flutter_candidate_paths:
    if path_exists(p):
        flutter_sdk_size = dir_size(p)
        break

flutter_paths = {
    "Flutter SDK":      flutter_sdk_size,
    "pub cache":        dir_size(home / ".pub-cache") if path_exists(home / ".pub-cache") else 0,
    "Dart cache":       dir_size(home / ".dart") if path_exists(home / ".dart") else 0,
    "Dart analysis server (~/.dartServer)":
                        dir_size(home / ".dartServer") if path_exists(home / ".dartServer") else 0,
}
flutter_total = sum(flutter_paths.values())
flutter_detail = {k: v for k, v in flutter_paths.items() if v > 10*1024*1024}
results["Flutter & Dart"] = {
    "size": flutter_total,
    "detail": flutter_detail,
    "note": "dart pub cache clean (เครื่องที่ใช้ fvm อาจไม่มี dart บน PATH → "
            "fvm dart pub cache clean หรือ rm -rf ~/.pub-cache)",
}

# fvm — Flutter SDK หลายเวอร์ชัน (รอบจริง 6.8 GB, pin ไว้หมด ลบไม่ได้เลย)
print("⏳ fvm (Flutter SDK หลายเวอร์ชัน)...")
fvm_root = home / "fvm"
fvm_list = []
if path_exists(fvm_root / "versions"):
    try:
        for v in (fvm_root / "versions").iterdir():
            if v.is_dir():
                fvm_list.append((v.name, dir_size(v)))
    except (PermissionError, OSError): pass
fvm_list.sort(key=lambda x: x[1], reverse=True)
fvm_entry = {"size": dir_size(fvm_root) if path_exists(fvm_root) else 0, "top": fvm_list}
if fvm_list:
    fvm_entry["note"] = (
        "fvm list | หา pin: find ~/Documents -name .fvmrc -o -name fvm_config.json "
        "| xargs cat 2>/dev/null | ลบ: fvm remove <version> "
        "→ เก็บที่ pin + ตัวใหม่สุด (ถ้า pin หมดก็ลบไม่ได้เลย)"
    )
results["fvm (Flutter SDKs)"] = fvm_entry

# CocoaPods / pnpm
print("⏳ CocoaPods / pnpm...")
pods_pnpm = {
    "~/.cocoapods (repos)": home / ".cocoapods",
    "~/Library/pnpm":       home / "Library/pnpm",
}
pp_total, pp_detail = 0, {}
for k, p in pods_pnpm.items():
    if path_exists(p):
        s = dir_size(p)
        pp_total += s
        pp_detail[k] = s
results["CocoaPods / pnpm"] = {
    "size": pp_total,
    "detail": pp_detail,
    "note": "rm -rf ~/.cocoapods/repos (pod install clone กลับมาเอง)  |  pnpm store prune",
}

# เศษ toolchain ที่ไม่มีใครดู
print("⏳ Toolchain leftovers (~/.cache, ~/.sonarlint, go-build, wallpaper)...")
leftovers = {
    "~/.cache":                  home / ".cache",
    "~/.sonarlint":              home / ".sonarlint",
    "~/Library/Caches/go-build": home / "Library/Caches/go-build",
    "~/Library/Caches/Google":   home / "Library/Caches/Google",
    "~/Library/Caches/Adobe":    home / "Library/Caches/Adobe",
    "com.apple.wallpaper (aerial video)":
                                 home / "Library/Application Support/com.apple.wallpaper",
}
lo_total, lo_detail = 0, {}
for k, p in leftovers.items():
    if path_exists(p):
        s = dir_size(p)
        lo_total += s
        if s > 10*1024*1024: lo_detail[k] = s
results["Toolchain leftovers"] = {
    "size": lo_total,
    "detail": lo_detail,
    "note": "ลบได้หมด สร้างใหม่เอง — Chrome cache: rm -rf ~/Library/Caches/Google/Chrome",
}

# .NET SDK (นอก home ต้อง sudo)
print("⏳ .NET SDK...")
dotnet = Path("/usr/local/share/dotnet")
dotnet_entry = {"size": dir_size(dotnet) if path_exists(dotnet) else 0}
if dotnet_entry["size"]:
    dotnet_entry["note"] = "ลบต้อง sudo: sudo rm -rf /usr/local/share/dotnet"
results[".NET SDK"] = dotnet_entry

# /Applications
print("⏳ /Applications...")
apps_dir = Path("/Applications")
apps_top = []
if path_exists(apps_dir):
    try:
        for app in apps_dir.iterdir():
            s = dir_size(app, timeout=20)
            if s > 200*1024*1024: apps_top.append((app.name, s))
    except (PermissionError, OSError): pass
apps_top.sort(key=lambda x: x[1], reverse=True)
results["/Applications"] = {
    "size": dir_size(apps_dir) if path_exists(apps_dir) else 0,
    "top": apps_top[:8],
}

# Downloads — ระวัง มีไฟล์งานจริงปน
print("⏳ Downloads...")
downloads = home / "Downloads"
dl_top = []
if path_exists(downloads):
    try:
        for item in downloads.iterdir():
            s = dir_size(item, timeout=20)
            if s > 100*1024*1024: dl_top.append((item.name, s))
    except (PermissionError, OSError): pass
dl_top.sort(key=lambda x: x[1], reverse=True)
results["Downloads"] = {
    "size": dir_size(downloads) if path_exists(downloads) else 0,
    "top": dl_top[:8],
    "note": "ดูก่อนลบ — อาจมีไฟล์งานจริง (เช่น firmware .pat) ไม่ใช่มีแต่ installer: "
            "ls -lhS ~/Downloads | head -30",
}

# Docker
print("⏳ Docker...")
docker_paths = [
    home / "Library/Containers/com.docker.docker",
    home / ".docker",
    Path("/var/lib/docker"),
]
docker_entry = {"size": sum(dir_size(p) for p in docker_paths if path_exists(p))}
# Docker.raw เป็น sparse file — ls -lh / st_size บอก 60 GB แต่กินจริง ~9 GB
docker_raw = home / "Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
if path_exists(docker_raw):
    real = dir_size(docker_raw)
    try: apparent = docker_raw.stat().st_size
    except (PermissionError, OSError): apparent = 0
    docker_entry["detail"] = {"Docker.raw (ใช้จริงบนดิสก์)": real}
    if apparent > real * 1.2:
        docker_entry["note"] = (
            f"Docker.raw sparse: apparent {human_size(apparent)} / จริง {human_size(real)} — "
            "ลบไฟล์นี้ = image + volume หายหมด (volume อาจมี database จริง) "
            "ใช้ docker system prune -a --volumes แทน"
        )
results["Docker"] = docker_entry

# Homebrew — ดูทั้ง prefix ไม่ใช่แค่ Cellar (รอบจริง /opt/homebrew = 16 GB)
print("⏳ Homebrew...")
brew_total, brew_detail = 0, {}
for prefix in [Path("/opt/homebrew"), Path("/usr/local/Homebrew")]:
    if path_exists(prefix):
        s = dir_size(prefix)
        brew_total += s
        brew_detail[str(prefix)] = s
for cellar in [Path("/opt/homebrew/Cellar"), Path("/usr/local/Cellar")]:
    if path_exists(cellar):
        s = dir_size(cellar)
        brew_detail[f"  {cellar}"] = s
        if not path_exists(cellar.parent / "bin"):   # Cellar แบบไม่มี prefix นับด้วย
            brew_total += s
results["Homebrew"] = {
    "size": brew_total,
    "detail": brew_detail,
    "note": "ดูตัวใหญ่: du -sh /opt/homebrew/Cellar/* | sort -rh | head -20  "
            "แล้ว brew cleanup --prune=all / brew uninstall <formula>",
}

# npm / pip / pyenv
print("⏳ npm / pip / Python...")
pkg_paths = {
    "npm cache":        home / ".npm",
    "pyenv":            home / ".pyenv",
    "pip cache":        home / "Library/Caches/pip",
    "node_modules":     home / "node_modules",
}
pkg_total, pkg_detail = 0, {}
for k, p in pkg_paths.items():
    if path_exists(p):
        s = dir_size(p)
        pkg_total += s
        if s > 50*1024*1024: pkg_detail[k] = s
results["npm / pip / Python"] = {"size": pkg_total, "detail": pkg_detail}

# Project build/ folders
print("⏳ Project build/ folders (อาจใช้เวลาสักครู่)...")
build_total, build_detail = 0, []
project_roots = [home/"Documents", home/"Developer", home/"Projects",
                 home/"dev", home/"workspace", home/"Desktop"]
for base in project_roots:
    if not path_exists(base): continue
    try:
        for build in base.rglob("build"):
            skip = False
            for s in SKIP_DIRS | {".gradle","node_modules","flutter","pub-cache","sdk","Cellar"}:
                if s in str(build): skip = True; break
            if skip or not build.is_dir(): continue
            try:
                sz = dir_size(build, timeout=10)
                if sz > 50*1024*1024:
                    rel = str(build.relative_to(home))
                    build_detail.append((rel, sz))
                    build_total += sz
            except: pass
    except (PermissionError, TimeoutError, OSError): pass
build_detail.sort(key=lambda x: x[1], reverse=True)
results["Project build/ folders"] = {"size": build_total, "top": build_detail[:8]}

# ════════════════════════════════════════════
# SECTION 2: SYSTEM & APP DATA
# ════════════════════════════════════════════

# App Containers
print("⏳ App Containers...")
containers_path = home / "Library/Containers"
top_containers = []
if path_exists(containers_path):
    try:
        for app in containers_path.iterdir():
            try:
                s = dir_size(app, timeout=15)
                if s > 100*1024*1024:
                    top_containers.append((app.name, s))
            except: pass
    except: pass
top_containers.sort(key=lambda x: x[1], reverse=True)
# exclude docker (counted above)
top_containers = [(n,s) for n,s in top_containers if "docker" not in n.lower()]
results["App Containers"] = {"size": sum(s for _,s in top_containers), "top": top_containers[:8]}

# Application Support (top offenders)
print("⏳ Application Support...")
app_support = home / "Library/Application Support"
top_as = []
if path_exists(app_support):
    try:
        for app in app_support.iterdir():
            try:
                s = dir_size(app, timeout=15)
                if s > 200*1024*1024:
                    top_as.append((app.name, s))
            except: pass
    except: pass
top_as.sort(key=lambda x: x[1], reverse=True)
results["Application Support"] = {"size": sum(s for _,s in top_as), "top": top_as[:8]}

# Cache
print("⏳ Cache...")
cache_paths = {"User Cache": home/"Library/Caches", "System Cache": Path("/Library/Caches")}
cache_total, cache_detail = 0, {}
for k, p in cache_paths.items():
    if path_exists(p):
        s = dir_size(p)
        cache_total += s
        cache_detail[k] = s
results["Cache"] = {"size": cache_total, "detail": cache_detail}

# Logs
print("⏳ Log files...")
log_paths = [home/"Library/Logs", Path("/var/log"), Path("/Library/Logs")]
results["Log Files"] = {"size": sum(dir_size(p) for p in log_paths if path_exists(p))}

# Crash reports
print("⏳ Crash Reports...")
crash_paths = [home/"Library/Logs/DiagnosticReports", Path("/Library/Logs/DiagnosticReports")]
results["Crash Reports"] = {"size": sum(dir_size(p) for p in crash_paths if path_exists(p))}

# Mail
print("⏳ Mail...")
mail_paths = {
    "Mail Library": home/"Library/Mail",
    "Mail Downloads": home/"Library/Containers/com.apple.mail/Data/Library/Mail Downloads",
}
mail_total, mail_detail = 0, {}
for k, p in mail_paths.items():
    if path_exists(p):
        s = dir_size(p)
        mail_total += s
        if s > 10*1024*1024: mail_detail[k] = s
results["Mail"] = {"size": mail_total, "detail": mail_detail}

# Photos
print("⏳ Photos Library...")
photo_paths = [home/"Pictures/Photos Library.photoslibrary",
               home/"Pictures/iPhoto Library.migratedphotolibrary"]
photo_total, photo_detail = 0, {}
for p in photo_paths:
    if path_exists(p):
        s = dir_size(p)
        photo_total += s
        photo_detail[p.name] = s
results["Photos Library"] = {"size": photo_total, "detail": photo_detail}

# iOS Backups
print("⏳ iOS Backups...")
ios_backup = home / "Library/Application Support/MobileSync/Backup"
ios_exists = path_exists(ios_backup)
ios_entry = {"size": dir_size(ios_backup) if ios_exists else 0}
if not ios_exists:
    ios_entry["note"] = "ไม่มีโฟลเดอร์ backup (หรือ Terminal ยังไม่ได้ Full Disk Access)"
else:
    try:
        ios_count = len(list(ios_backup.iterdir()))
    except (PermissionError, OSError):
        ios_count = None
    if ios_count is None:
        ios_entry["note"] = "อ่านไม่ได้ — ต้องให้ Full Disk Access กับ Terminal"
    elif ios_count == 0:
        ios_entry["note"] = "ว่าง (0 backup)"
    else:
        ios_entry["count"] = ios_count
results["iOS Backups"] = ios_entry

# Time Machine / APFS Snapshots
print("⏳ Time Machine Snapshots...")
snaps = run("tmutil listlocalsnapshots / 2>/dev/null")
# tmutil พิมพ์บรรทัดหัว "Snapshots for disk /:" เสมอ — นับทุกบรรทัดจะได้ 1 ทั้งที่ไม่มี snapshot
snap_list = [l for l in snaps.splitlines() if 'com.apple' in l]
results["APFS Snapshots (Time Machine)"] = {
    "size": 0,
    "note": (f"{len(snap_list)} snapshots — ลบด้วย: sudo tmutil deletelocalsnapshots /"
             if snap_list else "ไม่มี local snapshot (snapshot ค้างทำให้ลบไฟล์แล้วที่ว่างไม่เพิ่ม)")
}

# Sleep image — Apple Silicon ไม่มี sleepimage ก้อนใหญ่ เรื่องนี้ใช้กับ Intel Mac เก่าเท่านั้น
print("⏳ Hibernation image...")
sleep_size, sleep_found = 0, None
for p in [Path("/private/var/vm/sleepimage"), Path("/var/vm/sleepimage")]:
    if path_exists(p):
        sleep_size = dir_size(p)   # ใช้ du — sleepimage เป็น sparse file
        sleep_found = p
        break
results["Hibernation Image"] = {
    "size": sleep_size,
    "note": (f"{sleep_found} — ลบได้บน Intel Mac เก่า: "
             "sudo pmset -a hibernatemode 0 && sudo rm /var/vm/sleepimage"
             if sleep_found else "ไม่มี sleepimage (ปกติบน Apple Silicon) — ไม่มีอะไรให้ลบ"),
}

# Virtual Machines
print("⏳ Virtual Machines...")
vm_exts = {'.vmwarevm','.utm','.parallels','.vbox','.ova'}
vm_total = 0
for base in [home/"Documents", home/"Downloads"]:
    if not path_exists(base): continue
    try:
        for item in base.rglob('*'):
            if any(s in str(item) for s in SKIP_DIRS): continue
            if item.suffix in vm_exts:
                vm_total += dir_size(item)
    except (PermissionError, TimeoutError, OSError): pass
results["Virtual Machines"] = {"size": vm_total}

# Trash
print("⏳ Trash...")
results["Trash"] = {"size": dir_size(home/".Trash") if path_exists(home/".Trash") else 0}

# GarageBand
print("⏳ GarageBand / Logic Sound Libraries...")
sound_paths = [Path("/Library/Application Support/GarageBand"),
               Path("/Library/Application Support/Logic"),
               Path("/Library/Audio/Apple Loops")]
results["GarageBand / Logic"] = {"size": sum(dir_size(p) for p in sound_paths if path_exists(p))}

# Fonts
print("⏳ Fonts...")
font_paths = [home/"Library/Fonts", Path("/Library/Fonts")]
results["Fonts"] = {"size": sum(dir_size(p) for p in font_paths if path_exists(p))}

# ════════════════════════════════════════════
# PRINT REPORT
# ════════════════════════════════════════════

sorted_r = sorted(results.items(), key=lambda x: x[1].get("size",0), reverse=True)
grand = sum(v.get("size",0) for _, v in sorted_r)

if args.json:
    # results sizes are in bytes (dir_size returns du KB * 1024); emit KB.
    def _kb(b):
        return int(b) // 1024

    # English wording for names that contain Thai; names not listed here are
    # already English (or are paths/versions/app names) and are emitted as
    # identical {"en", "th"} pairs. Keys are the script's own names, unchanged.
    EN_CATEGORY = {
        "Android NDK (อยู่ใน Android SDK)": "Android NDK (inside the Android SDK)",
    }
    EN_BREAKDOWN = {
        "Docker.raw (ใช้จริงบนดิสก์)": "Docker.raw (actual size on disk)",
    }

    def _bi(name, table):
        return {"en": table.get(name, name), "th": name}

    categories = []
    for name, data in sorted_r:
        size = data.get("size", 0)
        if size == 0 and "note" not in data and "count" not in data:
            continue
        if "detail" in data:
            pairs = list(data["detail"].items())
        elif "top" in data:
            pairs = list(data["top"])
        else:
            pairs = []
        count = data.get("count")
        categories.append({
            "name": _bi(name, EN_CATEGORY),
            "sizeKB": _kb(size),
            "count": count if count else None,
            "note": data.get("note") or None,
            "breakdown": [{"name": _bi(str(k).strip(), EN_BREAKDOWN), "sizeKB": _kb(v)} for k, v in pairs],
        })
    categories.sort(key=lambda c: c["sizeKB"], reverse=True)
    doc = {
        "schemaVersion": 1,
        "generatedAt": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "categories": categories,
    }
    json.dump(doc, _real_stdout, ensure_ascii=False)
    _real_stdout.write("\n")
    _real_stdout.flush()
    sys.exit(0)

print("\n" + "="*62)
print("  📊 FULL SYSTEM DATA REPORT")
print("="*62)

rank = 1
for name, data in sorted_r:
    size = data.get("size", 0)
    if size == 0 and "note" not in data and "count" not in data:
        continue
    bar = "█" * int(size / (grand+1) * 28)
    pct = size / (grand+1) * 100
    print(f"\n  #{rank}  {name}")
    print(f"       {human_size(size)}  ({pct:.1f}%)  {bar}")
    if "note" in data:
        print(f"       ⚠️  {data['note']}")
    if "count" in data and data["count"] > 0:
        print(f"       {data['count']} รายการ")
    if "detail" in data:
        for k, v in data["detail"].items():
            print(f"         • {k}: {human_size(v)}")
    if "top" in data:
        for k, v in data["top"][:5]:
            print(f"         • {k[:52]}: {human_size(v)}")
    rank += 1

print(f"\n{'='*62}")
print(f"  รวมที่ตรวจพบ : {human_size(grand)}")
print(f"{'='*62}")

print("""
╔══════════════════════════════════════════════════════════╗
║  💡 คำแนะนำลดพื้นที่ (เรียงตามผลลัพธ์จริง)                ║
╚══════════════════════════════════════════════════════════╝

  🏆 Android NDK     เช็ก pin ก่อน แล้ว rm -rf ~/Library/Android/sdk/ndk/<version>
                     grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' --include=build.gradle \\
                       --include=build.gradle.kts ~/Documents | grep -oE '[0-9][0-9.]+' | sort -u
  iOS Simulator      xcrun simctl delete all
                     xcrun simctl runtime list ; xcrun simctl runtime delete all
  Android AVD        ~/Library/Android/sdk/emulator/emulator -list-avds
                     ~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager delete avd -n <name>
                     rm -rf ~/.android/avd   (ลบหมด)
  Android SDK        sdkmanager --list_installed
                     sdkmanager --uninstall "platforms;android-XX" "system-images;android-XX;..."
                     (sdkmanager อยู่ที่ ~/Library/Android/sdk/cmdline-tools/latest/bin/)
  Homebrew           brew cleanup --prune=all ; brew uninstall <formula ตัวใหญ่>
  Android Gradle     rm -rf ~/.gradle/caches
  fvm                fvm list ; fvm remove <version>   (เก็บที่ pin + ตัวใหม่สุด)
  pub / pods / pnpm  fvm dart pub cache clean ; rm -rf ~/.cocoapods/repos ; pnpm store prune
  Project builds     bash scripts/clean/clean_flutter.sh -n ~/Documents  (dry-run ก่อน)
                     bash scripts/clean/clean_node.sh ~/Documents
  Docker             docker system prune -a --volumes    (⚠️ volume หายด้วย)
  .NET               sudo rm -rf /usr/local/share/dotnet
  Toolchain เศษ      rm -rf ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build
  Chrome cache       rm -rf ~/Library/Caches/Google/Chrome
  Wallpaper          rm -rf "$HOME/Library/Application Support/com.apple.wallpaper"
  Crash Reports      rm -rf ~/Library/Logs/DiagnosticReports/*
  APFS Snapshots     sudo tmutil deletelocalsnapshots /
  Trash              Empty Trash

╔══════════════════════════════════════════════════════════╗
║  ⚠️  ห้ามลบมั่ว                                           ║
╚══════════════════════════════════════════════════════════╝
  ~/Library/Application Support/Claude  VM ของแอปที่กำลังรัน — ปิดแอปก่อน
  Docker.raw                            ลบ = image + volume หายหมด (อาจมี DB จริง)
  ~/Downloads                           อาจมีไฟล์งานจริง ไม่ใช่มีแต่ installer
  ~/fvm/versions + NDK ที่ pin ไว้       ลบแล้ว build พังจนโหลดใหม่เสร็จ
  ~/Library/CloudStorage/*               ไฟล์ cloud on-demand ไม่กินดิสก์จริง ลบไปก็ไม่ได้ที่คืน

╔══════════════════════════════════════════════════════════╗
║  📏 อ่านเลขให้ถูก                                         ║
╚══════════════════════════════════════════════════════════╝
  df -h /                       แค่ sealed system volume (~13Gi) — หลอก
  df -h /System/Volumes/Data    อันนี้คือของจริง
  ls -lh vs du -sh              sparse file ไม่ตรงกัน (Docker.raw 60G vs 9.3G) — เชื่อ du
  du รวมหลายโฟลเดอร์            นับเกินตรง hardlink (npm/pnpm) — วัดที่คืนจริงจากส่วนต่าง df
  root-only (ต้อง Full Disk Access ให้ Terminal):
    sudo du -sh -x /System/Volumes/Data/* 2>/dev/null | sort -rh | head -20
    du -sh ~/.Trash ~/Library/Mail ~/Library/Messages ~/Pictures/*.photoslibrary 2>/dev/null
  tmutil listlocalsnapshots /   snapshot ค้าง = ลบไฟล์แล้วที่ว่างไม่เพิ่ม
""")