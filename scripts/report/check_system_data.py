#!/usr/bin/env python3
"""
macOS System Data Analyzer
สแกนและสรุปสาเหตุที่ System Data ใหญ่
"""

import os
import subprocess
import shutil
from pathlib import Path

def human_size(size_bytes):
    for unit in ['B', 'KB', 'MB', 'GB', 'TB']:
        if size_bytes < 1024:
            return f"{size_bytes:.1f} {unit}"
        size_bytes /= 1024
    return f"{size_bytes:.1f} TB"

def dir_size(path):
    """ขนาดที่ใช้จริงบนดิสก์ (du -sk นับ block ไม่ใช่ apparent size)

    ใช้ได้ทั้งไฟล์และโฟลเดอร์ — sparse file อย่าง Docker.raw จะได้ ~9 GB
    ไม่ใช่ 60 GB ตามที่ `ls -lh` / stat().st_size บอก
    """
    try:
        result = subprocess.run(
            ['du', '-sk', str(path)],
            capture_output=True, text=True, timeout=30
        )
        # du คืน exit != 0 ได้ถ้ามี subdir ที่อ่านไม่ได้ แต่ยังพิมพ์ยอดรวมออกมา
        if result.stdout.strip():
            kb = int(result.stdout.split()[0])
            return kb * 1024
    except:
        pass
    return 0

def path_exists(path):
    """exists() ที่ไม่ระเบิดเวลาไม่มีสิทธิ์อ่าน parent"""
    try:
        return path.exists()
    except (PermissionError, OSError):
        return False

def count_items(path):
    """นับจำนวนรายการในโฟลเดอร์

    คืน None ถ้าอ่านไม่ได้ (ไม่ใช่ -1 — ที่เก่ารายงานเป็น "-1 items" ซึ่งอ่านไม่รู้เรื่อง)
    """
    try:
        return len(list(path.iterdir()))
    except (PermissionError, OSError):
        return None

def run_cmd(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30, shell=True)
        return r.stdout.strip()
    except:
        return ""

print("=" * 60)
print("  macOS System Data Analyzer")
print("=" * 60)

home = Path.home()
results = {}

# 1. Time Machine Local Snapshots
print("\n⏳ กำลังตรวจ Time Machine snapshots...")
snapshots = run_cmd("tmutil listlocalsnapshots / 2>/dev/null")
# tmutil พิมพ์บรรทัดหัว "Snapshots for disk /:" ออกมาเสมอ
# ถ้านับทุกบรรทัดจะได้ 1 ทั้งที่ไม่มี snapshot เลย — ต้องนับแค่บรรทัดที่เป็น snapshot จริง
snap_count = len([l for l in snapshots.splitlines() if 'com.apple' in l])
if snap_count:
    snap_note = f"{snap_count} snapshots — ลบด้วย: sudo tmutil deletelocalsnapshots /"
else:
    snap_note = "ไม่มี local snapshot"
results["Time Machine Snapshots"] = {
    "count": snap_count,
    "note": snap_note
}

# 2. Xcode / Developer
print("⏳ กำลังตรวจ Xcode & Developer data...")
xcode_paths = {
    "Xcode DerivedData": home / "Library/Developer/Xcode/DerivedData",
    "Xcode Archives": home / "Library/Developer/Xcode/Archives",
    "iOS DeviceSupport": home / "Library/Developer/Xcode/iOS DeviceSupport",
    "watchOS DeviceSupport": home / "Library/Developer/Xcode/watchOS DeviceSupport",
    "CoreSimulator": home / "Library/Developer/CoreSimulator",
}
xcode_total = 0
xcode_detail = {}
for name, path in xcode_paths.items():
    if path_exists(path):
        s = dir_size(path)
        xcode_total += s
        if s > 10 * 1024 * 1024:
            xcode_detail[name] = s
results["Xcode & Developer"] = {"size": xcode_total, "detail": xcode_detail}

# 3. Docker
print("⏳ กำลังตรวจ Docker...")
docker_paths = [
    home / "Library/Containers/com.docker.docker",
    Path("/var/lib/docker"),
    home / ".docker",
]
docker_total = sum(dir_size(p) for p in docker_paths if path_exists(p))
docker_entry = {"size": docker_total}
# Docker.raw เป็น sparse file — st_size/ls -lh โกหก (60 GB) ต้องใช้ du (9.3 GB)
docker_raw = home / "Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw"
if path_exists(docker_raw):
    real = dir_size(docker_raw)
    try:
        apparent = docker_raw.stat().st_size
    except (PermissionError, OSError):
        apparent = 0
    docker_entry["detail"] = {"Docker.raw (ใช้จริงบนดิสก์)": real}
    if apparent > real * 1.2:
        docker_entry["note"] = (
            f"Docker.raw เป็น sparse file: apparent {human_size(apparent)} "
            f"แต่กินจริง {human_size(real)} — ลบไฟล์นี้ = image + volume หายหมด "
            f"ใช้ docker system prune -a --volumes แทน"
        )
results["Docker"] = docker_entry

# 4. iOS Backups
print("⏳ กำลังตรวจ iOS Backups...")
ios_backup = home / "Library/Application Support/MobileSync/Backup"
ios_exists = path_exists(ios_backup)
ios_size = dir_size(ios_backup) if ios_exists else 0
ios_entry = {"size": ios_size}
if not ios_exists:
    ios_entry["note"] = "ไม่มีโฟลเดอร์ backup (หรือ Terminal ยังไม่ได้ Full Disk Access)"
else:
    backup_count = count_items(ios_backup)
    if backup_count is None:
        # ของเก่าใส่ -1 ตรงนี้ แล้วพิมพ์ออกมาเป็น "-1 รายการ"
        ios_entry["note"] = "อ่านไม่ได้ — ต้องให้ Full Disk Access กับ Terminal"
    elif backup_count == 0:
        ios_entry["note"] = "ว่าง (0 backup)"
    else:
        ios_entry["count"] = backup_count
results["iOS/iPadOS Backups"] = ios_entry

# 5. System & App Cache
print("⏳ กำลังตรวจ Cache...")
cache_paths = {
    "User Cache": home / "Library/Caches",
    "System Cache": Path("/Library/Caches"),
}
cache_total = 0
cache_detail = {}
for name, path in cache_paths.items():
    if path_exists(path):
        s = dir_size(path)
        cache_total += s
        cache_detail[name] = s
results["Cache (User + System)"] = {"size": cache_total, "detail": cache_detail}

# 6. Log Files
print("⏳ กำลังตรวจ Log files...")
log_paths = [
    home / "Library/Logs",
    Path("/var/log"),
    Path("/Library/Logs"),
]
log_total = sum(dir_size(p) for p in log_paths if path_exists(p))
results["Log Files"] = {"size": log_total}

# 7. Homebrew — ดูทั้ง prefix ไม่ใช่แค่ Cellar (รอบจริง /opt/homebrew = 16 GB)
print("⏳ กำลังตรวจ Homebrew...")
brew_prefixes = [Path("/opt/homebrew"), Path("/usr/local/Homebrew")]
brew_total = 0
brew_detail = {}
for p in brew_prefixes:
    if path_exists(p):
        s = dir_size(p)
        brew_total += s
        brew_detail[str(p)] = s
for cellar in [Path("/opt/homebrew/Cellar"), Path("/usr/local/Cellar")]:
    if path_exists(cellar):
        brew_detail[str(cellar)] = dir_size(cellar)
        if not any(str(cellar).startswith(str(pp)) for pp in brew_prefixes if path_exists(pp)):
            brew_total += brew_detail[str(cellar)]
results["Homebrew"] = {"size": brew_total, "detail": brew_detail}

# 7b. /Applications
print("⏳ กำลังตรวจ /Applications...")
apps_dir = Path("/Applications")
app_top = []
if path_exists(apps_dir):
    try:
        for app in apps_dir.iterdir():
            s = dir_size(app)
            if s > 200 * 1024 * 1024:
                app_top.append((app.name, s))
    except (PermissionError, OSError):
        pass
app_top.sort(key=lambda x: x[1], reverse=True)
results["/Applications"] = {
    "size": dir_size(apps_dir) if path_exists(apps_dir) else 0,
    "top": app_top[:8],
}

# 7c. /Library/Developer — Xcode + CoreSimulator ระดับเครื่อง (ไม่ใช่ใน ~)
# runtime image ของ simulator อยู่บน APFS container แยก ดูจาก ~ ไม่เห็น
print("⏳ กำลังตรวจ /Library/Developer...")
libdev = Path("/Library/Developer")
libdev_detail = {}
if path_exists(libdev):
    for sub in ["CoreSimulator", "CoreSimulator/Volumes", "CoreSimulator/Images",
                "Toolchains", "CommandLineTools"]:
        p = libdev / sub
        if path_exists(p):
            s = dir_size(p)
            if s > 1024 * 1024:
                libdev_detail[f"/Library/Developer/{sub}"] = s
results["/Library/Developer (system)"] = {
    "size": dir_size(libdev) if path_exists(libdev) else 0,
    "detail": libdev_detail,
    "note": "ลบ simulator: xcrun simctl delete all && xcrun simctl runtime delete all",
}

# 7d. .NET SDK (อยู่นอก home ต้อง sudo ลบ)
print("⏳ กำลังตรวจ .NET SDK...")
dotnet = Path("/usr/local/share/dotnet")
dotnet_entry = {"size": dir_size(dotnet) if path_exists(dotnet) else 0}
if dotnet_entry["size"]:
    dotnet_entry["note"] = "ลบต้อง sudo: sudo rm -rf /usr/local/share/dotnet"
results[".NET SDK"] = dotnet_entry

# 7e. Downloads — ระวัง มีไฟล์งานจริงปน ไม่ใช่มีแต่ installer
print("⏳ กำลังตรวจ Downloads...")
downloads = home / "Downloads"
dl_top = []
if path_exists(downloads):
    try:
        for item in downloads.iterdir():
            s = dir_size(item)
            if s > 100 * 1024 * 1024:
                dl_top.append((item.name, s))
    except (PermissionError, OSError):
        pass
dl_top.sort(key=lambda x: x[1], reverse=True)
results["Downloads"] = {
    "size": dir_size(downloads) if path_exists(downloads) else 0,
    "top": dl_top[:8],
    "note": "ตรวจก่อนลบ — อาจมีไฟล์งานจริง (เช่น firmware .pat) ไม่ใช่มีแต่ installer",
}

# 8. npm / pip / Python
print("⏳ กำลังตรวจ Package managers...")
pkg_paths = {
    "npm global": home / ".npm",
    "pip cache": home / "Library/Caches/pip",
    "pyenv": home / ".pyenv",
    "node_modules (home)": home / "node_modules",
}
pkg_total = 0
pkg_detail = {}
for name, path in pkg_paths.items():
    if path_exists(path):
        s = dir_size(path)
        pkg_total += s
        if s > 5 * 1024 * 1024:
            pkg_detail[name] = s
results["npm / pip / Python"] = {"size": pkg_total, "detail": pkg_detail}

# 9. Virtual Machines
print("⏳ กำลังตรวจ Virtual Machines...")
vm_exts = ['.vmwarevm', '.utm', '.parallels', '.vbox', '.ova']
vm_total = 0
skip_dirs = {'CloudStorage', 'OneDrive', 'Dropbox', 'Google Drive', 'iCloud'}
search_dirs = [home / "Documents", home / "Downloads"]
for d in search_dirs:
    if not path_exists(d):
        continue
    try:
        for item in d.rglob('*'):
            if any(s in str(item) for s in skip_dirs):
                continue
            if item.suffix in vm_exts:
                vm_total += dir_size(item)
    except (PermissionError, TimeoutError, OSError):
        pass
results["Virtual Machines"] = {"size": vm_total}

# 10. Trash
print("⏳ กำลังตรวจ Trash...")
trash = home / ".Trash"
trash_size = dir_size(trash) if path_exists(trash) else 0
results["Trash"] = {"size": trash_size}

# ---- สรุปผล ----
print("\n" + "=" * 60)
print("  📊 สรุป System Data Usage")
print("=" * 60)

sorted_results = []
for name, data in results.items():
    size = data.get("size", 0)
    sorted_results.append((name, size, data))

sorted_results.sort(key=lambda x: x[1], reverse=True)

grand_total = sum(s for _, s, _ in sorted_results)

for name, size, data in sorted_results:
    if size == 0 and "count" not in data and "note" not in data:
        continue
    bar_len = int(size / (grand_total + 1) * 30)
    bar = "█" * bar_len
    print(f"\n{'─'*60}")
    print(f"  {name}")
    print(f"  ขนาด : {human_size(size)}  {bar}")

    if data.get("count"):
        print(f"  จำนวน: {data['count']} รายการ")
    if "note" in data:
        print(f"  หมาย : {data['note']}")
    if "detail" in data:
        for k, v in data["detail"].items():
            print(f"    • {k}: {human_size(v)}")
    if "top" in data:
        for k, v in data["top"][:6]:
            print(f"    • {k[:50]}: {human_size(v)}")

print(f"\n{'='*60}")
print(f"  รวมที่ตรวจพบ : {human_size(grand_total)}")
print(f"{'='*60}")

print("""
💡 วิธีลดขนาด:
  1. Time Machine  → sudo tmutil deletelocalsnapshots /
  2. Xcode         → rm -rf ~/Library/Developer/Xcode/DerivedData
  3. iOS Simulator → xcrun simctl delete all; xcrun simctl runtime delete all
  4. Docker        → docker system prune -a --volumes  (⚠️ volume หายด้วย)
  5. Homebrew      → brew cleanup --prune=all
  6. .NET          → sudo rm -rf /usr/local/share/dotnet
  7. Cache         → ลบทิ้งได้ แอปจะสร้างใหม่เอง
  8. Downloads     → ls -lhS ~/Downloads | head -30 แล้วเลือกลบเอง
  9. Trash         → Empty Trash

📏 อ่านเลขให้ถูก:
  df -h /                      → แค่ sealed system volume (~13Gi) ไม่ใช่ของจริง
  df -h /System/Volumes/Data   → อันนี้คือของจริง
  du จะต่างจาก ls -lh ตรง sparse file — เชื่อ du
  du รวมหลายโฟลเดอร์จะเกินจริงตรง hardlink — วัดที่คืนจริงจากส่วนต่างของ df
""")