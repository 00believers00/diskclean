# Changelog

[English](CHANGELOG.md) | **ไทย**

การเปลี่ยนแปลงที่สำคัญทั้งหมดของโปรเจกต์นี้บันทึกไว้ที่นี่
รูปแบบอ้างอิง [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
และโปรเจกต์นี้ใช้ [Semantic Versioning](https://semver.org/spec/v2.0.0.html)

## [Unreleased]

### Added
- DiskCleanUI รองรับสองภาษาแล้ว คืออังกฤษและไทย ข้อความที่แสดงใน view ใช้ `L("English", "ไทย")` ส่วนข้อความที่เก็บไว้ในผลสแกน (ชื่อรายการ, หมายเหตุ, เหตุผลที่ล็อก, หัวข้อกลุ่ม) ใช้ชนิดใหม่ `LocText` ซึ่งเก็บไว้ทั้งสองภาษาแล้วเลือกตอน render การสลับภาษาจึงอัปเดตทุกอย่างทันทีโดยไม่ต้องสแกนใหม่
- ตัวเลือก **EN / ไทย** แบบ segmented บน toolbar ของหน้าต่างหลัก เมื่อเปิดครั้งแรกแอปจะใช้ภาษาตามระบบ (ไทยถ้าภาษาที่ตั้งไว้เป็นไทย นอกนั้นเป็นอังกฤษ) และเก็บค่าที่เลือกไว้ใน `UserDefaults` ที่คีย์ `interfaceLanguage` แผงบน menu bar ตั้งใจไม่มีตัวสลับ
- โลโก้ DiskClean (`docs/images/logo.png`) ที่ส่วนบนของ README ทั้งสองภาษา และไอคอนแอป (`DiskCleanUI/AppIcon.icns`) ที่กำหนดผ่าน `CFBundleIconFile` และถูกคัดลอกโดย `make_app.sh` โดย toolbar ของหน้าต่างแสดงไอคอนนี้ด้วย
- ฉบับภาษาไทยของ `CONTRIBUTING`, `CHANGELOG` และเทมเพลต issue สำหรับรายงานบั๊กและขอฟีเจอร์ โดยแต่ละไฟล์มีลิงก์ไปยังฉบับภาษาอังกฤษ
- `clean_flutter.sh`, `clean_node.sh` และ `clean_rust.sh` แสดงผลเป็นอังกฤษหรือไทยแล้ว แทนที่จะเป็นไทยอย่างเดียว ผ่านฟังก์ชัน `say` และ `t` ใน `scripts/clean/_lang.sh` ใหม่ ซึ่งสคริปต์ `source` ไปใช้ ทุกสคริปต์มีแฟลก `--lang en|th` เพิ่มมา ภาษาเลือกจาก `--lang` หรือตัวแปรสภาพแวดล้อม `DISKCLEAN_LANG` ก่อน จากนั้นดู `LC_ALL`, `LC_MESSAGES` หรือ `LANG` (ไทยถ้าตัวใดขอภาษาไทย) และถ้าไม่มีก็ใช้อังกฤษ ค่าที่ไม่รู้จักจะจบด้วยรหัส 2 แฟลกเดิมทั้งหมดใช้ได้เหมือนเดิม คอมเมนต์ในสคริปต์ยังเป็นภาษาไทย เพราะเขียนให้ผู้ดูแลอ่าน
- `docs/cli.md`, `docs/app.md` และ `docs/recipes.md` พร้อมฉบับภาษาไทย (`.th.md`) ของแต่ละไฟล์: สคริปต์และแฟลกบนบรรทัดคำสั่ง, DiskCleanUI และสูตรคำสั่งทำความสะอาดแบบคัดลอกไปใช้ได้ แยกตามระดับความเสี่ยง README ลิงก์ไปยังไฟล์เหล่านี้จากสารบัญเอกสารใหม่
- MCP server ใน `mcp/` (Python, `mcp` 2.x, รันด้วย `uv`, ผ่าน `stdio`) ให้ผู้ช่วย AI ตรวจและล้างพื้นที่ดิสก์ได้ มีหกเครื่องมือ: `disk_summary`, `scan`, `list_pins`, `report`, `preview_clean` และ `clean` เป็น wrapper บาง ๆ ครอบ scanner ของแอป ไม่ได้เขียนตรรกะ pin ซ้ำเป็นอีกชุด เอกสารอยู่ที่ `docs/mcp.md` และ `docs/mcp.th.md`
- `clean` รับ id ของรายการ ไม่รับ path และต้องมี `confirm_token` ที่ `preview_clean` ออกให้สำหรับ id ชุดเดียวกันทุกตัว token ใช้ได้ครั้งเดียวและหมดอายุใน 10 นาที token ผิด หรือ token ถูกแต่เพิ่ม id อีกตัว จะถูกปฏิเสธ โมเดลจึงลบสิ่งที่ไม่ได้แสดงให้ผู้ใช้ดูก่อนไม่ได้ รายการที่ล็อก (ถูก pin) และรายการที่ต้องใช้ sudo ถูกแอปปฏิเสธไม่ว่าจะส่งอะไรมา
- โหมด headless ใน DiskCleanUI: `--scan --json` และ `--clean --json` พร้อม `--lang en|th` (ค่าเริ่มต้นเป็นอังกฤษ) MCP server เรียกใช้โหมดเหล่านี้
- `disk_report.py --json` พิมพ์รายงานเป็น JSON สำหรับเครื่องมือ `report`
- job CI ชื่อ `mcp-smoke` (macos-latest, `astral-sh/setup-uv`) ที่เริ่ม MCP server แล้วตรวจรายชื่อเครื่องมือและ `disk_summary` ไม่ลบอะไรเลย

### Changed
- ปรับถ้อยคำของป้ายใน UI ไม่ให้ซ้ำหรือชนกันในภาษาอังกฤษ และให้ตรงกับ README: `ล็อกไว้` เป็น "Locked" (เดิมเป็น "Pinned" ซึ่งชนกับคำว่า *pin*), `ข้อมูลจริง` เป็น "Your data" (เดิมเป็น "In use" ซึ่งชนกับ "Used") และระดับ `partial` เป็น "Partly deletable"
- เหตุผลที่ล็อกใช้รูปเอกพจน์เมื่อมีโปรเจกต์เดียว ("pinned by 1 project") และพหูพจน์ในกรณีอื่น ("pinned by 3 projects")
- `clean_flutter.sh -h` แสดงวิธีใช้สองภาษาที่เขียนไว้เป็นการเฉพาะ ในภาษาที่เลือก เดิมพิมพ์บล็อกคอมเมนต์ด้านบนของสคริปต์ด้วย `sed -n '2,13p'`
- แยก README ออกเป็นเอกสารที่ลิงก์ถึงกัน `README.md` จาก 289 บรรทัดเหลือ 77 และ `README.th.md` จาก 290 เหลือ 80 เนื้อหาอ้างอิงย้ายไปที่ `docs/cli.md`, `docs/app.md` และ `docs/recipes.md` (และฉบับภาษาไทย) โดยไม่แก้ถ้อยคำ README เก็บไว้เพียง สิ่งที่โปรแกรมทำ, ข้อกำหนด, วิธีติดตั้ง, **Quick start** ห้าคำสั่ง (แทน `## Usage`), **Safety model** ฉบับเต็ม, สารบัญเอกสาร และไลเซนส์ เหตุผลคือ MCP server และเอกสารของมันกำลังจะตามมา ซึ่งจะทำให้ README ยาวเกิน 400 บรรทัด

### Fixed
- การตั้งภาษาสำหรับการรันแบบ headless ไม่เขียนทับค่า `interfaceLanguage` ที่ GUI บันทึกไว้อีกต่อไป ตอนนี้ใช้ `I18n.setTransient` ซึ่งไม่เขียน `UserDefaults` เดิมถ้าโปรเซสถูกฆ่ากลางทาง ภาษาที่บันทึกไว้อาจเปลี่ยนค้างอยู่
- CI build ไม่ล้มด้วยข้อความ "the compiler is unable to type-check this expression in reasonable time" ใน `MainWindow.swift` อีกต่อไป ข้อความของแถว pin ที่หายไปเป็น expression ก้อนใหญ่ก้อนเดียว (เรียก `L(...)` สองครั้ง, `prefix(3).joined()`, ternary และการต่อสตริงด้วย `+` สี่ครั้ง) ซึ่งผ่านบนเครื่องที่เร็วแต่หมดเวลาบน runner ของ GitHub ตอนนี้แยกเป็นฟังก์ชัน `usedByLine(_:)` ที่ใช้ร่วมกันทั้งสองจุดที่สร้างบรรทัดนี้
- `clean_rust.sh` อาจรันโค้ดเชลล์ที่มาจากชื่อไดเรกทอรี สคริปต์เอา path ที่ `find` เจอไปต่อในสตริงของ `sh -c` ดังนั้นชื่อโฟลเดอร์ที่มีเครื่องหมายคำพูด, `;` หรือ `$(...)` จะถูกรันโดยสคริปต์ที่สั่ง `rm -rf` ตอนนี้อ่านผลจาก `find -print0` ผ่านลูป `read` และไม่สร้างคำสั่งจาก path อีก
- `clean_rust.sh` ไม่มี shebang และลบทันทีโดยไม่มี dry-run หรือการถาม ต่างจาก `clean_flutter.sh` และ `clean_node.sh` ตอนนี้ขึ้นต้นด้วย `#!/usr/bin/env bash` และรองรับ `-n` / `--dry-run`, `-y` / `--yes`, `-h` / `--help` กับ path ที่ไม่บังคับ แสดง `target/` แต่ละรายการพร้อมขนาดและยอดรวมก่อนถาม และลบเฉพาะ `target/` ที่มี `Cargo.toml` อยู่ข้างกัน
- `clean_node.sh`: ลบตัวแปร `TOTAL_FREED` ที่ไม่ได้ใช้ และพรอมต์ยืนยันใช้ `read -r` เพื่อไม่ให้เครื่องหมาย backslash ในคำตอบถูกแปลง
- `clean_flutter.sh` พังเมื่อ path ของโปรเจกต์มีช่องว่างหรือขึ้นบรรทัดใหม่ เหมือนที่ `clean_rust.sh` เคยเป็น สคริปต์หาไฟล์ `pubspec.yaml` ด้วย `find | xargs -n1 dirname | sort -u` (ShellCheck SC2038) ตอนนี้ใช้ `find -print0 | sort -z` อ่านผ่านลูป `while IFS= read -r -d ''` และการตัด prefix `${proj#$ROOT/}` เปลี่ยนเป็น `${proj#"$ROOT"/}` เพื่อไม่ให้ `$ROOT` ถูกตีเป็น pattern (SC2295) ทั้งสองจุดไม่ได้ปิดเสียงด้วยคอมเมนต์ `shellcheck disable`
- `clean_flutter.sh` ใช้ `PROJECTS[$TOTAL]=` ทั้งที่ subscript ของอาร์เรย์เป็น arithmetic context อยู่แล้ว จึงไม่จำเป็นต้องมี `$` (ShellCheck SC2004) ตอนนี้เป็น `PROJECTS[TOTAL]=` นี่เป็นข้อค้นพบสุดท้ายในงาน shellcheck ของ CI
- ความล้มเหลวของเครื่องมือ MCP ถูกส่งกลับเป็นผลลัพธ์ที่สำเร็จซึ่งมี field `error` อยู่ข้างใน ทำให้แฟลก `is_error` ของ MCP เป็น false client ที่ตรวจแฟลกนี้จึงอาจอ่านว่า `clean` ที่ถูกปฏิเสธเป็นการสำเร็จ และบอกผู้ใช้ว่าลบอะไรไปแล้วทั้งที่ไม่ได้ลบ ตอนนี้ความล้มเหลว (`confirm_token` ที่ผิด ใช้ไปแล้ว หรือหมดอายุ, id ที่ไม่ตรงกับ preview, ไม่พบแอป, timeout, exit ด้วยรหัสที่ไม่ใช่ศูนย์) จะ raise `ToolError` ส่วนรายการใน `skipped` ตั้งใจให้ส่งกลับเป็นผลลัพธ์ปกติเหมือนเดิม เพราะการที่รายการที่ถูก pin ถูกปฏิเสธเป็นข้อมูลที่โมเดลควรบอกผู้ใช้ ไม่ใช่ความล้มเหลว

## [0.2.0]

### Added
- DiskCleanUI: เพิ่มส่วน **Versions** (Flutter ผ่าน fvm, Node ผ่าน nvm, Android SDK, Go) พร้อมตรวจจับ pin ของแต่ละตัว Android ครอบคลุม `build-tools`, `platforms` และ `cmake` นอกเหนือจาก NDK ส่วน Go ครอบคลุม `/usr/local/go`, `~/sdk`, Homebrew, goenv, gvm และเครื่องมือใน `~/go/bin`
- ช่วง `engines.node`, `.node-version`, `.nvmrc` และ directive ใน `go.mod` นับเป็น pin เวอร์ชันที่ pin ไว้แต่ยังไม่ได้ติดตั้งจะแสดงรายการให้เห็น `flutter.ndkVersion` ถือเป็น pin โดยนัยของ NDK ใน Flutter ที่ใช้งานอยู่
- Go module cache และ build cache ลบด้วย `go clean -modcache` / `go clean -cache` ส่วนรายการที่ต้องใช้ sudo (`/usr/local/go`, JDK ของระบบ) จะไปอยู่ใต้ *Do it yourself*

### Changed
- รายการ fvm และ NDK ย้ายออกจากระดับ *Needs rebuild* ไปอยู่ใน **Versions** การลบจะเลือกใช้คำสั่งของ manager เองก่อน (`fvm remove`, `sdkmanager --uninstall`) แล้วค่อยถอยไปลบโฟลเดอร์
- เวอร์ชันที่ active/global และเวอร์ชันใหม่สุดของแต่ละชนิดจะถูกล็อกไว้เสมอ และไม่มีปุ่มสลับ/activate เวอร์ชันของ toolchain ใด ๆ

## [0.1.0] - 2026-12-09

### Added
- Report script ใน `scripts/report/`: `disk_report.py` (รายงานเต็ม), `check_system_data.py`, `check_system_data_2.py`, `check_android_flutter.py`
- Clean script ใน `scripts/clean/`: `clean_flutter.sh` (มี `-n` สำหรับ dry run และ `-m` สำหรับ manual mode), `clean_node.sh` (มี `-y`), `clean_rust.sh`
- DiskCleanUI แอป SwiftUI แบบ menu-bar และหน้าต่าง มีการสแกน ผลลัพธ์แยกระดับ การตรวจจับเวอร์ชันที่ pin สวิตช์ *Dry run* และหน้ารายงานในแอป
- README ภาษาอังกฤษและภาษาไทย พร้อมคู่มืออ้างอิงเรื่องการอ่านเลขดิสก์ให้ถูก (`docs/`)
- MIT license, คู่มือการร่วมพัฒนา, issue template และ CI workflow
