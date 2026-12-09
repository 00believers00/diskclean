#!/usr/bin/env bash
# clean_rust.sh
# ลบโฟลเดอร์ target/ ของทุกโปรเจกต์ Rust ใต้โฟลเดอร์ที่ระบุ
#
# Usage / วิธีใช้:
#   bash clean_rust.sh                   # ask before deleting, in ~/Documents / ถามก่อนลบ ใน ~/Documents
#   bash clean_rust.sh ~/code            # choose the path / ระบุ path เอง
#   bash clean_rust.sh -n ~/code         # dry run, list only / dry run — แค่แสดงรายการ ไม่ลบ
#   bash clean_rust.sh -y ~/code         # delete without asking / ลบเลยไม่ถาม
#   bash clean_rust.sh --lang th         # output language: en or th / ภาษาที่แสดง: en หรือ th
#
# ใช้ได้กับ bash 3.2 ที่มาพร้อม macOS (ไม่ใช้ mapfile)
# นับเฉพาะ target/ ที่มี Cargo.toml อยู่ข้าง ๆ จะได้ไม่ไปลบโฟลเดอร์ชื่อ target ของโปรเจกต์อื่น
set -uo pipefail

# shellcheck source=scripts/clean/_lang.sh
. "$(dirname "$0")/_lang.sh"

# ข้อความ usage สองภาษา ใช้ทั้งตอน -h และตอนใส่ option ผิด
usage() {
  say "Usage: bash clean_rust.sh [-n|--dry-run] [-y|--yes] [--lang en|th] [path]" \
      "วิธีใช้: bash clean_rust.sh [-n|--dry-run] [-y|--yes] [--lang en|th] [path]"
  say "  -n, --dry-run   list target/ folders, delete nothing" \
      "  -n, --dry-run   แค่แสดงรายการ target/ ไม่ลบ"
  say "  -y, --yes       delete without asking" \
      "  -y, --yes       ลบเลยไม่ถาม"
  say "  --lang en|th    output language" \
      "  --lang en|th    ภาษาที่แสดง"
  say "  path            folder to search (default: ~/Documents)" \
      "  path            โฟลเดอร์ที่จะค้นหา (ค่าเริ่มต้น: ~/Documents)"
}

ROOT="$HOME/Documents"
DRY=0
ASSUME_YES=0

while [ $# -gt 0 ]; do
  case "$1" in
    -n|--dry-run) DRY=1; shift ;;
    -y|--yes)     ASSUME_YES=1; shift ;;
    --lang)
      shift
      if ! lang_flag "${1:-}"; then
        echo "unknown language: ${1:-} (use en or th)" >&2
        exit 2
      fi
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      say "Unknown option: $1" "ไม่รู้จัก option: $1" >&2
      usage >&2
      exit 2
      ;;
    *) ROOT="$1"; shift ;;
  esac
done

if [ ! -d "$ROOT" ]; then
  say "❌ Folder not found: $ROOT" "❌ ไม่พบโฟลเดอร์: $ROOT" >&2
  exit 1
fi

say "🔎 Looking for Rust projects in $ROOT ..." "🔎 หาโปรเจกต์ Rust ใน $ROOT ..."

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
  say "✅ No Rust target/ folders found in $ROOT" "✅ ไม่พบ target/ ของโปรเจกต์ Rust ใน $ROOT"
  exit 0
fi

echo
say "Found $COUNT items:" "เจอ $COUNT รายการ:"
TOTAL_KB=0
for dir in "${TARGETS[@]}"; do
  KB=$(du -sk "$dir" 2>/dev/null | awk '{print $1}')
  KB=${KB:-0}
  TOTAL_KB=$((TOTAL_KB + KB))
  printf '  %8s  %s\n' "$(echo "$KB" | awk '{printf "%.1fG", $1/1024/1024}')" "$dir"
done

echo
TOTAL_GB=$(echo "$TOTAL_KB" | awk '{printf "%.2f GB", $1/1024/1024}')
say "Total $TOTAL_GB" "รวม $TOTAL_GB"
say "(du can count hardlinks twice; check real space with df after deleting)" \
    "(du นับ hardlink ซ้ำได้ ตัวเลขจริงดูจาก df หลังลบ)"

if [ "$DRY" -eq 1 ]; then
  echo
  say "▶️  dry run — nothing deleted" "▶️  dry run — ไม่ได้ลบอะไร"
  exit 0
fi

if [ "$ASSUME_YES" -eq 1 ]; then
  echo
  say "▶️  -y / --yes: deleting without asking" "▶️  -y / --yes: ลบเลยไม่ถาม"
else
  echo
  read -r -p "$(t "Delete everything? (y/n): " "ลบทั้งหมดเลยไหม? (y/n): ")" CONFIRM
  case "$CONFIRM" in
    y|Y|yes|YES) ;;
    *) say "Cancelled" "ยกเลิก"; exit 0 ;;
  esac
fi

OK=0
FAIL=0
for dir in "${TARGETS[@]}"; do
  if rm -rf "$dir"; then
    OK=$((OK + 1))
  else
    FAIL=$((FAIL + 1))
    say "  ✗ Could not delete: $dir" "  ✗ ลบไม่ได้: $dir" >&2
  fi
done

echo
if [ "$FAIL" -gt 0 ]; then
  say "✅ Deleted $OK items, $FAIL failed" "✅ ลบแล้ว $OK รายการ, ล้มเหลว $FAIL"
else
  say "✅ Deleted $OK items" "✅ ลบแล้ว $OK รายการ"
fi
say "Check real space: df -h /System/Volumes/Data" "เช็กพื้นที่จริง: df -h /System/Volumes/Data"
