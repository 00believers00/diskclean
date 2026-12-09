#!/usr/bin/env bash
# สร้าง DiskClean.app จาก Swift Package (ไม่ใช้ .xcodeproj, ไม่มี sandbox, ไม่มี entitlements)
# ใช้: bash make_app.sh      (รันซ้ำได้ — สร้าง .app ใหม่ทุกครั้ง)
set -euo pipefail
cd "$(dirname "$0")"
HERE="$(pwd)"
APP="$HERE/DiskClean.app"

echo "==> swift build -c release"
swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

echo "==> assemble $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/DiskCleanUI" "$APP/Contents/MacOS/DiskCleanUI"
cp Info.plist "$APP/Contents/Info.plist"
# ไอคอนแอป
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# repo root (ที่มี scripts/report/disk_report.py) ให้ปุ่ม "รัน report" หาเจอ
( cd .. && pwd ) > "$APP/Contents/Resources/repo_root.txt"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> ad-hoc codesign"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose=1 "$APP" || true

echo
echo "เสร็จแล้ว: $APP"
