#!/usr/bin/env bash
# flutter_clean_all.sh
# ค้นหาโปรเจค Flutter ทั้งหมดในโฟลเดอร์ที่ระบุ แล้วทำการ clean
#
# Usage:
#   ./flutter_clean_all.sh                  # clean ทุก project ใน ./
#   ./flutter_clean_all.sh ~/Documents      # clean ทุก project ใน path ที่ระบุ
#   ./flutter_clean_all.sh -n ~/Documents   # dry-run (แค่แสดงรายการ ไม่ลบ)
#   ./flutter_clean_all.sh -m ~/Documents   # manual mode (ลบไฟล์โดยไม่ใช้ flutter SDK)
#
# ใช้ได้กับ bash 3.2 ที่มาพร้อม macOS (ไม่ใช้ mapfile)
# หา SDK จาก `flutter` บน PATH ก่อน ถ้าไม่มีก็ใช้ `fvm flutter`

set -u

# ===== Options =====
DRY_RUN=0
MANUAL=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--dry-run) DRY_RUN=1; shift ;;
    -m|--manual)  MANUAL=1;  shift ;;
    -h|--help)
      sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
      exit 0 ;;
    *) break ;;
  esac
done

ROOT="${1:-.}"
ROOT="$(cd "$ROOT" 2>/dev/null && pwd)" || { echo "ไม่พบโฟลเดอร์: $1"; exit 1; }

# ===== ตรวจสอบ Flutter SDK =====
# หมายเหตุ: บนเครื่องนี้ `flutter` เป็น shell alias (fvm flutter) ไม่ใช่ binary บน PATH
# `command -v flutter` ในสคริปต์จะไม่เจอ → ต้องลอง fvm ด้วย
HAS_FLUTTER=0
FLUTTER_CMD=""
SDK_SOURCE="none"
if command -v flutter >/dev/null 2>&1; then
  HAS_FLUTTER=1
  FLUTTER_CMD="flutter"
  SDK_SOURCE="flutter (on PATH)"
elif command -v fvm >/dev/null 2>&1; then
  HAS_FLUTTER=1
  FLUTTER_CMD="fvm flutter"
  SDK_SOURCE="fvm flutter"
fi

if [[ $MANUAL -eq 1 ]]; then
  HAS_FLUTTER=0
  FLUTTER_CMD=""
  SDK_SOURCE="manual (-m)"
fi

if [[ $HAS_FLUTTER -eq 1 ]]; then
  MODE_LABEL="flutter clean (real SDK: $SDK_SOURCE)"
elif [[ $MANUAL -eq 1 ]]; then
  MODE_LABEL="manual file deletion (บังคับด้วย -m)"
else
  MODE_LABEL="manual file deletion (ไม่พบทั้ง flutter และ fvm)"
fi

echo "================================================================"
echo "  Flutter Clean All"
echo "================================================================"
echo "  Root:       $ROOT"
echo "  Mode:       $MODE_LABEL"
echo "  Dry run:    $([[ $DRY_RUN -eq 1 ]] && echo 'YES (จะไม่ลบจริง)' || echo 'no')"
echo "================================================================"
echo

# ===== ค้นหา pubspec.yaml ทุกตัว (ยกเว้น build/, .dart_tool/, .git/) =====
echo "กำลังค้นหาโปรเจค Flutter..."
# bash 3.2 (ตัวที่มาพร้อม macOS) ไม่มี mapfile — ใช้ read loop แทน
PROJECTS=()
TOTAL=0
while IFS= read -r _proj; do
  [[ -n "$_proj" ]] || continue
  PROJECTS[$TOTAL]="$_proj"
  TOTAL=$((TOTAL + 1))
done < <(
  find "$ROOT" \
    \( -name build -o -name .dart_tool -o -name .git -o -name node_modules -o -name Pods \) -prune -o \
    -name pubspec.yaml -print 2>/dev/null \
  | xargs -n1 dirname \
  | sort -u
)

echo "พบ $TOTAL โปรเจค"
echo

if [[ $TOTAL -eq 0 ]]; then
  echo "ไม่พบโปรเจค Flutter ใน $ROOT"
  exit 0
fi

# ===== คำนวณขนาดก่อนลบ =====
echo "กำลังคำนวณพื้นที่ที่จะคืน..."
TOTAL_BYTES=0
for proj in "${PROJECTS[@]}"; do
  for sub in build .dart_tool ios/Flutter/ephemeral linux/flutter/ephemeral macos/Flutter/ephemeral windows/flutter/ephemeral ios/.symlinks macos/.symlinks ios/Pods; do
    if [[ -d "$proj/$sub" ]]; then
      bytes=$(du -sk "$proj/$sub" 2>/dev/null | awk '{print $1 * 1024}')
      TOTAL_BYTES=$((TOTAL_BYTES + ${bytes:-0}))
    fi
  done
done
HUMAN=$(awk -v b=$TOTAL_BYTES 'BEGIN{
  split("B KB MB GB TB", u);
  i=1;
  while (b>=1024 && i<5) {b/=1024; i++}
  printf "%.2f %s", b, u[i]
}')
echo "  พื้นที่ที่จะคืน: $HUMAN"
echo

if [[ $DRY_RUN -eq 1 ]]; then
  echo "=== โปรเจคที่จะ clean ==="
  for proj in "${PROJECTS[@]}"; do
    echo "  $proj"
  done
  echo
  echo "(dry-run) ไม่ได้ลบไฟล์ใดๆ — ลบ -n ออกถ้าต้องการลบจริง"
  exit 0
fi

# ===== ฟังก์ชัน clean หนึ่งโปรเจค =====
clean_project() {
  local proj="$1"
  if [[ $HAS_FLUTTER -eq 1 ]]; then
    (cd "$proj" && $FLUTTER_CMD clean >/dev/null 2>&1)
    return $?
  else
    rm -rf "$proj/build" "$proj/.dart_tool" 2>/dev/null
    rm -f  "$proj/.flutter-plugins" "$proj/.flutter-plugins-dependencies" "$proj/.packages" 2>/dev/null
    rm -rf "$proj/ios/Flutter/ephemeral" "$proj/ios/Flutter/Flutter.framework" "$proj/ios/Flutter/Flutter.podspec" 2>/dev/null
    rm -rf "$proj/linux/flutter/ephemeral" "$proj/macos/Flutter/ephemeral" "$proj/windows/flutter/ephemeral" 2>/dev/null
    rm -rf "$proj/ios/.symlinks" "$proj/macos/.symlinks" 2>/dev/null
    if [[ -d "$proj/build" || -d "$proj/.dart_tool" ]]; then
      return 1
    fi
    return 0
  fi
}

# ===== ลงมือ clean =====
echo "=== เริ่ม clean ==="
OK=0
FAIL=0
FAIL_LIST=()
i=0
for proj in "${PROJECTS[@]}"; do
  i=$((i + 1))
  rel="${proj#$ROOT/}"
  printf "[%3d/%3d] %s ... " "$i" "$TOTAL" "$rel"
  if clean_project "$proj"; then
    echo "ok"
    OK=$((OK + 1))
  else
    echo "FAIL"
    FAIL=$((FAIL + 1))
    FAIL_LIST+=("$rel")
  fi
done

echo
echo "================================================================"
echo "  สรุปผล"
echo "================================================================"
echo "  สำเร็จ:    $OK / $TOTAL"
echo "  ล้มเหลว:   $FAIL"
echo "  พื้นที่คืน: $HUMAN"
if [[ $FAIL -gt 0 ]]; then
  echo
  echo "  โปรเจคที่ล้มเหลว:"
  for p in "${FAIL_LIST[@]}"; do
    echo "    - $p"
  done
fi
echo "================================================================"