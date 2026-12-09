#!/usr/bin/env python3
"""
macOS System Data Analyzer - Part 2
ตรวจจุดอื่นที่ส่วนแรกยังไม่ครอบคลุม
"""

import subprocess
from pathlib import Path

def human_size(b):
    for u in ['B','KB','MB','GB','TB']:
        if b < 1024: return f"{b:.1f} {u}"
        b /= 1024
    return f"{b:.1f} TB"

def dir_size(path):
    """ขนาดที่ใช้จริงบนดิสก์ (du -sk นับ block) — ใช้ได้ทั้งไฟล์และโฟลเดอร์

    sparse file (Docker.raw, sleepimage) จะได้ขนาดจริง ไม่ใช่ apparent size
    """
    try:
        r = subprocess.run(['du','-sk', str(path)], capture_output=True, text=True, timeout=60)
        if r.stdout.strip():
            return int(r.stdout.split()[0]) * 1024
    except: pass
    return 0

def path_exists(path):
    try:
        return path.exists()
    except (PermissionError, OSError):
        return False

def run(cmd):
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=30, shell=True)
        return r.stdout.strip()
    except: return ""

home = Path.home()
results = {}

# 1. App Containers (~/Library/Containers) — แอปแต่ละตัวเก็บข้อมูลของตัวเอง
print("⏳ ตรวจ App Containers...")
containers_path = home / "Library/Containers"
top_containers = []
if path_exists(containers_path):
    try:
        for app in containers_path.iterdir():
            try:
                s = dir_size(app)
                if s > 100 * 1024 * 1024:  # > 100 MB
                    top_containers.append((app.name, s))
            except: pass
    except: pass
top_containers.sort(key=lambda x: x[1], reverse=True)
total_containers = sum(s for _, s in top_containers)
results["App Containers"] = {"size": total_containers, "top": top_containers[:8]}

# 2. Application Support — ข้อมูลแอป เช่น Slack, Zoom, Teams
print("⏳ ตรวจ Application Support...")
app_support = home / "Library/Application Support"
top_appsupport = []
if path_exists(app_support):
    try:
        for app in app_support.iterdir():
            try:
                s = dir_size(app)
                if s > 200 * 1024 * 1024:
                    top_appsupport.append((app.name, s))
            except: pass
    except: pass
top_appsupport.sort(key=lambda x: x[1], reverse=True)
total_appsupport = sum(s for _, s in top_appsupport)
results["Application Support"] = {"size": total_appsupport, "top": top_appsupport[:8]}

# 3. Mail Attachments & Downloads
print("⏳ ตรวจ Mail...")
mail_paths = {
    "Mail V10 (system)": home / "Library/Mail",
    "Mail Downloads": home / "Library/Containers/com.apple.mail/Data/Library/Mail Downloads",
}
mail_total = 0
mail_detail = {}
for name, path in mail_paths.items():
    if path_exists(path):
        s = dir_size(path)
        mail_total += s
        if s > 10 * 1024 * 1024:
            mail_detail[name] = s
results["Mail"] = {"size": mail_total, "detail": mail_detail}

# 4. Photos / iPhoto Library
print("⏳ ตรวจ Photos Library...")
photo_paths = [
    home / "Pictures/Photos Library.photoslibrary",
    home / "Pictures/iPhoto Library.migratedphotolibrary",
]
photo_total = 0
photo_detail = {}
for p in photo_paths:
    if path_exists(p):
        s = dir_size(p)
        photo_total += s
        photo_detail[p.name] = s
results["Photos Library"] = {"size": photo_total, "detail": photo_detail}

# 5. APFS Snapshots (Time Machine local) — ดูขนาดโดยตรง
print("⏳ ตรวจ APFS Snapshots...")
snaps = run("tmutil listlocalsnapshots /")
# นับแค่บรรทัดที่เป็น snapshot จริง — tmutil พิมพ์บรรทัดหัว "Snapshots for disk /:" เสมอ
snap_list = [l for l in snaps.splitlines() if 'com.apple' in l]
results["APFS Snapshots (Time Machine)"] = {
    "size": 0,
    "note": (f"{len(snap_list)} snapshots พบ — ลบด้วย: sudo tmutil deletelocalsnapshots /"
             if snap_list else "ไม่มี local snapshot")
}

# 6. System Software Update Cache
print("⏳ ตรวจ Software Update cache...")
su_paths = [
    Path("/Library/Updates"),
    Path("/System/Library/PreferencePanes/SoftwareUpdate.prefPane"),
    home / "Library/Caches/com.apple.SoftwareUpdate",
]
su_total = sum(dir_size(p) for p in su_paths if path_exists(p))
results["Software Update Cache"] = {"size": su_total}

# 7. Crash & Diagnostic Reports
print("⏳ ตรวจ Crash Reports...")
crash_paths = [
    home / "Library/Logs/DiagnosticReports",
    Path("/Library/Logs/DiagnosticReports"),
    home / "Library/Logs/CrashReporter",
]
crash_total = sum(dir_size(p) for p in crash_paths if path_exists(p))
try:
    crash_count = sum(
        len(list(p.iterdir())) for p in crash_paths if path_exists(p)
    )
except: crash_count = 0
results["Crash & Diagnostic Reports"] = {"size": crash_total, "count": crash_count}

# 8. Hibernation / Sleep Image
# บน Apple Silicon ไม่มี sleepimage ก้อนใหญ่ให้ลบ — เรื่องนี้ใช้กับ Intel Mac เก่าเท่านั้น
print("⏳ ตรวจ Sleep Image...")
sleep_size = 0
sleep_found = None
for p in [Path("/private/var/vm/sleepimage"), Path("/var/vm/sleepimage")]:
    if path_exists(p):
        # ใช้ du ไม่ใช่ st_size — sleepimage เป็น sparse file
        sleep_size = dir_size(p)
        sleep_found = p
        break
sleep_entry = {"size": sleep_size}
if sleep_found is None:
    sleep_entry["note"] = "ไม่มี sleepimage (ปกติบน Apple Silicon) — ไม่มีอะไรให้ลบ"
else:
    sleep_entry["note"] = (
        f"{sleep_found} — ลบได้บน Intel Mac เก่า: "
        "sudo pmset -a hibernatemode 0 && sudo rm /var/vm/sleepimage"
    )
results["Hibernation Image (sleepimage)"] = sleep_entry

# 9. Spotlight Index
print("⏳ ตรวจ Spotlight Index...")
spotlight_paths = [
    Path("/.Spotlight-V100"),
    home / ".Spotlight-V100",
]
spotlight_total = sum(dir_size(p) for p in spotlight_paths if path_exists(p))
results["Spotlight Index"] = {"size": spotlight_total}

# 10. Font cache & extra fonts
print("⏳ ตรวจ Fonts...")
font_paths = [
    home / "Library/Fonts",
    Path("/Library/Fonts"),
]
font_total = sum(dir_size(p) for p in font_paths if path_exists(p))
results["Fonts (user + system)"] = {"size": font_total}

# 11. GarageBand / Logic sound libraries
print("⏳ ตรวจ Sound Libraries...")
sound_paths = [
    Path("/Library/Application Support/GarageBand"),
    Path("/Library/Application Support/Logic"),
    Path("/Library/Audio/Apple Loops"),
]
sound_total = sum(dir_size(p) for p in sound_paths if path_exists(p))
results["GarageBand / Logic Sound Libraries"] = {"size": sound_total}

# 12. Printer Drivers
print("⏳ ตรวจ Printer Drivers...")
printer_path = Path("/Library/Printers")
printer_size = dir_size(printer_path) if path_exists(printer_path) else 0
results["Printer Drivers"] = {"size": printer_size}

# 13. เศษ toolchain ที่ไม่มีใครดู (รอบจริงรวมกันหลาย GB)
print("⏳ ตรวจ Toolchain leftovers...")
leftover_paths = {
    "~/.cache":                 home / ".cache",
    "~/.dartServer":            home / ".dartServer",
    "~/.sonarlint":             home / ".sonarlint",
    "~/Library/Caches/go-build": home / "Library/Caches/go-build",
    "~/Library/Caches/Google":  home / "Library/Caches/Google",
    "~/Library/Caches/Adobe":   home / "Library/Caches/Adobe",
    "~/Library/Developer/Xcode/DerivedData": home / "Library/Developer/Xcode/DerivedData",
}
leftover_total = 0
leftover_detail = {}
for name, p in leftover_paths.items():
    if path_exists(p):
        s = dir_size(p)
        leftover_total += s
        if s > 10 * 1024 * 1024:
            leftover_detail[name] = s
results["Toolchain leftovers"] = {
    "size": leftover_total,
    "detail": leftover_detail,
    "note": "ลบได้หมด สร้างใหม่เอง (Chrome cache: rm -rf ~/Library/Caches/Google/Chrome)",
}

# 14. Wallpaper ที่โหลดมา (aerial video) — รอบจริง 1.5 GB
print("⏳ ตรวจ Wallpaper / Screen Saver assets...")
wp_paths = {
    "com.apple.wallpaper":  home / "Library/Application Support/com.apple.wallpaper",
    "Idle Assets (system)": Path("/Library/Application Support/com.apple.idleassetsd"),
}
wp_total = 0
wp_detail = {}
for name, p in wp_paths.items():
    if path_exists(p):
        s = dir_size(p)
        wp_total += s
        if s > 10 * 1024 * 1024:
            wp_detail[name] = s
results["Wallpaper / Aerial video"] = {
    "size": wp_total,
    "detail": wp_detail,
    "note": 'rm -rf "$HOME/Library/Application Support/com.apple.wallpaper" — จะโหลดกลับเองถ้าเลือก aerial อีก',
}

# ---- สรุป ----
print("\n" + "="*60)
print("  📊 System Data - จุดอื่น")
print("="*60)

sorted_r = sorted(results.items(), key=lambda x: x[1].get("size",0), reverse=True)
grand = sum(v.get("size",0) for _, v in sorted_r)

for name, data in sorted_r:
    size = data.get("size", 0)
    if size == 0 and "note" not in data and "count" not in data:
        continue
    bar = "█" * int(size / (grand+1) * 30)
    print(f"\n{'─'*60}")
    print(f"  {name}")
    print(f"  ขนาด : {human_size(size)}  {bar}")
    if "note" in data:
        print(f"  หมาย : {data['note']}")
    if "count" in data and data["count"] > 0:
        print(f"  จำนวน: {data['count']} ไฟล์")
    if "top" in data:
        for app, s in data["top"][:5]:
            print(f"    • {app[:50]}: {human_size(s)}")
    if "detail" in data:
        for k, v in data["detail"].items():
            print(f"    • {k}: {human_size(v)}")

print(f"\n{'='*60}")
print(f"  รวมที่ตรวจพบ : {human_size(grand)}")
print(f"{'='*60}")

print("""
💡 คำแนะนำลบ:
  App Containers   → ดูแอปที่ไม่ใช้แล้วแล้วลบ app ทิ้ง
  APFS Snapshots   → sudo tmutil deletelocalsnapshots /
  Mail             → Mail app > Mailbox > Erase Deleted Items
  Crash Reports    → rm -rf ~/Library/Logs/DiagnosticReports/*
  Sound Libraries  → GarageBand > Sound Library > ลบ sound pack
  Printer Drivers  → System Settings > Printers > ลบเครื่องพิมพ์ที่ไม่ใช้
  Toolchain เศษ    → rm -rf ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build
  Chrome cache     → rm -rf ~/Library/Caches/Google/Chrome
  Wallpaper        → rm -rf "$HOME/Library/Application Support/com.apple.wallpaper"
  sleepimage       → Intel Mac เก่าเท่านั้น — Apple Silicon ไม่มีให้ลบ

⚠️  ระวัง: ~/Library/Application Support/Claude คือ VM ของแอปที่กำลังรัน (ปิดแอปก่อน)
⚠️  ~/Library/CloudStorage/* ไฟล์ cloud on-demand ไม่กินดิสก์จริง — ลบไปก็ไม่ได้ที่คืน
""")