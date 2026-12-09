#!/usr/bin/env bash
# clean_rust.sh
# ลบโฟลเดอร์ target/ ของทุกโปรเจกต์ Rust ใต้โฟลเดอร์ที่ระบุ
#
# Usage:
#   bash clean_rust.sh                   # ถามก่อนลบ ใน ~/Documents
#   bash clean_rust.sh ~/code            # ระบุ path เอง
#   bash clean_rust.sh -n ~/code         # dry run — แค่แสดงรายการ ไม่ลบ
#   bash clean_rust.sh -y ~/code         # ลบเลยไม่ถาม
#
# ใช้ได้กับ bash 3.2 ที่มาพร้อม macOS (ไม่ใช้ mapfile)
# นับเฉพาะ target/ ที่มี Cargo.toml อยู่ข้าง ๆ จะได้ไม่ไปลบโฟลเดอร์ชื่อ target ของโปรเจกต์อื่น
set -uo pipefail

ROOT="$HOME/Documents"
DRY=0
ASSUME_YES=0

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--dry-run) DRY=1; shift ;;
    -y|--yes)     ASSUME_YES=1; shift ;;
    -h|--help)
      echo "Usage: bash clean_rust.sh [-n|--dry-run] [-y|--yes] [path]"
      exit 0
      ;;
    -*)
      echo "ไม่รู้จัก option: $1" >&2
      echo "Usage: bash clean_rust.sh [-n|--dry-run] [-y|--yes] [path]" >&2
      exit 2
      ;;
    *) ROOT="$1"; shift ;;
  esac
done

if [ ! -d "$ROOT" ]; then
  echo "❌ ไม่พบโฟลเดอร์: $ROOT" >&2
  exit 1
fi

echo "🔎 หาโปรเจกต์ Rust ใน $ROOT ..."

# -print0 + read -d '' เพื่อให้ path ที่มีช่องว่างหรือขึ้นบรรทัดใหม่ไม่พัง
# (เดิมใช้ find | xargs -I{} sh -c '... {}' ซึ่งเอา path ไปต่อในคำสั่ง shell ตรง ๆ)
TARGETS=()
while IFS= read -r -d '' dir; do
  if [ -f "$(dirname "$dir")/Cargo.toml" ]; then
    TARGETS[${#TARGETS[@]}]="$dir"
  fi
done < <(find "$ROOT" -maxdepth 6 -type d -name target -print0 2>/dev/null)

COUNT=${#TARGETS[@]}
if [ "$COUNT" -eq 0 ]; then
  echo "✅ ไม่พบ target/ ของโปรเจกต์ Rust ใน $ROOT"
  exit 0
fi

echo
echo "เจอ $COUNT รายการ:"
TOTAL_KB=0
for dir in "${TARGETS[@]}"; do
  KB=$(du -sk "$dir" 2>/dev/null | awk '{print $1}')
  KB=${KB:-0}
  TOTAL_KB=$((TOTAL_KB + KB))
  printf '  %8s  %s\n' "$(echo "$KB" | awk '{printf "%.1fG", $1/1024/1024}')" "$dir"
done

echo
echo "รวม $(echo "$TOTAL_KB" | awk '{printf "%.2f GB", $1/1024/1024}')"
echo "(du นับ hardlink ซ้ำได้ ตัวเลขจริงดูจาก df หลังลบ)"

if [ "$DRY" -eq 1 ]; then
  echo
  echo "▶️  dry run — ไม่ได้ลบอะไร"
  exit 0
fi

if [ "$ASSUME_YES" -eq 1 ]; then
  echo
  echo "▶️  -y / --yes: ลบเลยไม่ถาม"
else
  echo
  read -r -p "ลบทั้งหมดเลยไหม? (y/n): " CONFIRM
  case "$CONFIRM" in
    y|Y|yes|YES) ;;
    *) echo "ยกเลิก"; exit 0 ;;
  esac
fi

OK=0
FAIL=0
for dir in "${TARGETS[@]}"; do
  if rm -rf "$dir"; then
    OK=$((OK + 1))
  else
    FAIL=$((FAIL + 1))
    echo "  ✗ ลบไม่ได้: $dir" >&2
  fi
done

echo
if [ "$FAIL" -gt 0 ]; then
  echo "✅ ลบแล้ว $OK รายการ, ล้มเหลว $FAIL"
else
  echo "✅ ลบแล้ว $OK รายการ"
fi
echo "เช็กพื้นที่จริง: df -h /System/Volumes/Data"
