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

### Changed
- ปรับถ้อยคำของป้ายใน UI ไม่ให้ซ้ำหรือชนกันในภาษาอังกฤษ และให้ตรงกับ README: `ล็อกไว้` เป็น "Locked" (เดิมเป็น "Pinned" ซึ่งชนกับคำว่า *pin*), `ข้อมูลจริง` เป็น "Your data" (เดิมเป็น "In use" ซึ่งชนกับ "Used") และระดับ `partial` เป็น "Partly deletable"
- เหตุผลที่ล็อกใช้รูปเอกพจน์เมื่อมีโปรเจกต์เดียว ("pinned by 1 project") และพหูพจน์ในกรณีอื่น ("pinned by 3 projects")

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
