# Contributing

[English](CONTRIBUTING.md) | **ไทย**

ขอบคุณที่มาช่วยกัน เครื่องมือนี้เล็กแต่ลบของออกจากดิสก์ของคนอื่น เกณฑ์ของเราจึงมีข้อเดียวคือ **ห้ามทำให้อันตรายกว่าเดิม**

## Ground rules

- การกระทำที่ลบข้อมูลต้องมี dry run และต้องไม่ทำงานโดยอัตโนมัติเป็นค่าเริ่มต้น
- อะไรก็ตามที่อาจทำให้ข้อมูลผู้ใช้หาย (Downloads, Docker volume, SDK เวอร์ชันที่ pin ไว้, ข้อมูลของแอปที่กำลังรันอยู่) ต้องเป็น manual เท่านั้น
- รายงานตัวเลขที่วัดได้จริง อย่าใส่ชื่อโปรเจกต์ส่วนตัว username หรือ absolute path ของ home ลงในเอกสารหรือตัวอย่าง ให้ใช้ `~/Projects/my-app`, `$HOME`, `<project>` แทน
- เอกสารภาษาอังกฤษกับภาษาไทยต้องตรงกันเสมอ (`README.md` / `README.th.md`, `docs/*.md` / `docs/*.th.md`) ถ้าเขียนไทยไม่ได้ ให้บอกไว้ใน pull request แล้ว maintainer จะช่วยเอง

## Layout

```
scripts/report/   Python 3 report scripts (stdlib only)
scripts/clean/    bash clean scripts (must work on macOS bash 3.2)
DiskCleanUI/      SwiftUI menu-bar app (Swift package)
docs/             reference docs
```

## Checks to run before a PR

```bash
python3 -m py_compile scripts/report/*.py
shellcheck scripts/clean/*.sh            # brew install shellcheck
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry run must delete nothing
cd DiskCleanUI && swift build            # or: bash make_app.sh
```

CI รันเช็กชุดเดียวกันนี้ทุกครั้งที่ push และเปิด pull request

## Pull requests

- หนึ่ง pull request ต่อหนึ่งการเปลี่ยนแปลงเชิงตรรกะ และอธิบายว่าวัดหรือทดสอบอะไรมาบ้าง
- อัปเดต [CHANGELOG.th.md](CHANGELOG.th.md) (หรือ `CHANGELOG.md`) ใต้หัวข้อ `[Unreleased]`
- ทำตาม `.editorconfig`

## Reporting bugs

ใช้ issue template ใส่เวอร์ชัน macOS, ชิป และคำสั่งที่รันแบบเป๊ะ ๆ ส่วน path ที่ไม่อยากให้เห็นสาธารณะ ให้ปกปิดก่อน
