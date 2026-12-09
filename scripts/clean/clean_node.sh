#!/bin/bash

# ================================================
# Clean node_modules & .next
# Usage: bash clean_node.sh [-y|--yes] [path]
#   -y, --yes   ลบเลยไม่ต้องถาม (ใช้ตอนรันแบบ non-interactive)
# Default path: current directory (.)
# ================================================

ASSUME_YES=0
while [ $# -gt 0 ]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1; shift ;;
    -h|--help)
      echo "Usage: bash clean_node.sh [-y|--yes] [path]"
      echo "  -y, --yes   ลบเลยไม่ต้องถาม (ใช้ตอนรันแบบ non-interactive)"
      exit 0 ;;
    *) break ;;
  esac
done

SEARCH_DIR="${1:-.}"
TOTAL_FREED=0

echo "🔍 กำลังค้นหาใน: $SEARCH_DIR"
echo ""

# หา node_modules (ไม่รวมที่ซ้อนอยู่ข้างใน node_modules)
NODE_MODULES=$(find "$SEARCH_DIR" -name "node_modules" -type d -prune 2>/dev/null)
NEXT_DIRS=$(find "$SEARCH_DIR" -name ".next" -type d -prune 2>/dev/null)

ALL_DIRS=$(echo -e "$NODE_MODULES\n$NEXT_DIRS" | grep -v '^$')

if [ -z "$ALL_DIRS" ]; then
  echo "✅ ไม่พบ node_modules หรือ .next"
  exit 0
fi

echo "พบโฟลเดอร์ต่อไปนี้:"
echo "──────────────────────────────────────────────"
while IFS= read -r dir; do
  SIZE=$(du -sh "$dir" 2>/dev/null | cut -f1)
  echo "  [$SIZE]  $dir"
done <<< "$ALL_DIRS"
echo "──────────────────────────────────────────────"
echo ""

if [ "$ASSUME_YES" -eq 1 ]; then
  echo "▶️  -y / --yes: ลบเลยไม่ถาม"
else
  read -p "ลบทั้งหมดเลยไหม? (y/n): " CONFIRM
  if [[ "$CONFIRM" != "y" && "$CONFIRM" != "Y" ]]; then
    echo "❌ ยกเลิก"
    exit 0
  fi
fi

echo ""
echo "🗑️  กำลังลบ..."
while IFS= read -r dir; do
  SIZE=$(du -sh "$dir" 2>/dev/null | cut -f1)
  rm -rf "$dir"
  echo "  ✅ ลบแล้ว [$SIZE]  $dir"
done <<< "$ALL_DIRS"

echo ""
echo "🎉 เสร็จแล้ว!"