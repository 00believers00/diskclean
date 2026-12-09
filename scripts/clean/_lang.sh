# shellcheck shell=bash
#
# Shared message helpers for the clean scripts. Source it, do not run it:
#
#     # shellcheck source=scripts/clean/_lang.sh
#     . "$(dirname "$0")/_lang.sh"
#
# Language is picked once, in this order:
#   1. DISKCLEAN_LANG=en|th          (also set by each script's --lang flag)
#   2. LC_ALL / LC_MESSAGES / LANG   (Thai if any of them asks for Thai)
#   3. en
#
# ตัวช่วยข้อความของสคริปต์ clean — ใช้ source ไม่ใช่รันตรง ๆ
# เลือกภาษาจาก DISKCLEAN_LANG ก่อน ถ้าไม่ตั้งไว้ดูจาก locale ของเครื่อง ไม่เข้าเงื่อนไขไหนใช้อังกฤษ

if [ -z "${DISKCLEAN_LANG:-}" ]; then
  case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in
    th|th[-_.]*|*[-_]TH|*[-_]TH.*) DISKCLEAN_LANG=th ;;
    *) DISKCLEAN_LANG=en ;;
  esac
fi

# say <english> <thai> — print one line in the selected language.
say() {
  if [ "$DISKCLEAN_LANG" = th ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi
}

# t <english> <thai> — the string with no newline, for building a larger line.
t() {
  if [ "$DISKCLEAN_LANG" = th ]; then printf '%s' "$2"; else printf '%s' "$1"; fi
}

# lang_flag <arg> — returns 0 and sets DISKCLEAN_LANG if <arg> is a valid language.
# Each script calls this from its own --lang handling so the value is validated once.
lang_flag() {
  case "$1" in
    en|th) DISKCLEAN_LANG="$1"; return 0 ;;
    *) return 1 ;;
  esac
}
