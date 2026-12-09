#!/bin/bash

# ================================================
# Clean node_modules & .next
# Usage / วิธีใช้: bash clean_node.sh [-y|--yes] [--lang en|th] [path]
#   -y, --yes     delete without asking (for non-interactive runs)
#                 ลบเลยไม่ต้องถาม (ใช้ตอนรันแบบ non-interactive)
#   --lang en|th  output language / ภาษาที่แสดง
# Default path: current directory (.) / ค่าเริ่มต้น: โฟลเดอร์ปัจจุบัน (.)
# ================================================

# shellcheck source=scripts/clean/_lang.sh
. "$(dirname "$0")/_lang.sh"

ASSUME_YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1; shift ;;
    --lang)
      shift
      if ! lang_flag "${1:-}"; then
        echo "unknown language: ${1:-} (use en or th)" >&2
        exit 2
      fi
      shift
      ;;
    -h|--help)
      say "Usage: bash clean_node.sh [-y|--yes] [--lang en|th] [path]" \
          "วิธีใช้: bash clean_node.sh [-y|--yes] [--lang en|th] [path]"
      say "  -y, --yes     delete without asking (for non-interactive runs)" \
          "  -y, --yes     ลบเลยไม่ต้องถาม (ใช้ตอนรันแบบ non-interactive)"
      say "  --lang en|th  output language" \
          "  --lang en|th  ภาษาที่แสดง"
      say "  path          folder to search (default: current directory)" \
          "  path          โฟลเดอร์ที่จะค้นหา (ค่าเริ่มต้น: โฟลเดอร์ปัจจุบัน)"
      exit 0 ;;
    *) break ;;
  esac
done

SEARCH_DIR="${1:-.}"

say "🔍 Searching in: $SEARCH_DIR" "🔍 กำลังค้นหาใน: $SEARCH_DIR"
echo ""

# หา node_modules (ไม่รวมที่ซ้อนอยู่ข้างใน node_modules)
NODE_MODULES=$(find "$SEARCH_DIR" -name "node_modules" -type d -prune 2>/dev/null)
NEXT_DIRS=$(find "$SEARCH_DIR" -name ".next" -type d -prune 2>/dev/null)

ALL_DIRS=$(echo -e "$NODE_MODULES\n$NEXT_DIRS" | grep -v '^$')

if [ -z "$ALL_DIRS" ]; then
  say "✅ No node_modules or .next found" "✅ ไม่พบ node_modules หรือ .next"
  exit 0
fi

say "Found these folders:" "พบโฟลเดอร์ต่อไปนี้:"
echo "──────────────────────────────────────────────"
while IFS= read -r dir; do
  SIZE=$(du -sh "$dir" 2>/dev/null | cut -f1)
  echo "  [$SIZE]  $dir"
done <<< "$ALL_DIRS"
echo "──────────────────────────────────────────────"
echo ""

if [ "$ASSUME_YES" -eq 1 ]; then
  say "▶️  -y / --yes: deleting without asking" "▶️  -y / --yes: ลบเลยไม่ถาม"
else
  read -r -p "$(t "Delete everything? (y/n): " "ลบทั้งหมดเลยไหม? (y/n): ")" CONFIRM
  if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    say "❌ Cancelled" "❌ ยกเลิก"
    exit 0
  fi
fi

echo ""
say "🗑️  Deleting..." "🗑️  กำลังลบ..."
while IFS= read -r dir; do
  SIZE=$(du -sh "$dir" 2>/dev/null | cut -f1)
  rm -rf "$dir"
  say "  ✅ Deleted [$SIZE]  $dir" "  ✅ ลบแล้ว [$SIZE]  $dir"
done <<< "$ALL_DIRS"

echo ""
say "🎉 Done!" "🎉 เสร็จแล้ว!"