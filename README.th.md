<p align="center"><img src="docs/images/logo.png" alt="DiskClean" width="320"></p>

# macOS Disk Cleanup

[English](README.md) | **ไทย**

> หาว่าพื้นที่ดิสก์ใน Mac หายไปไหน แล้วเอากลับคืนอย่างปลอดภัย: สคริปต์ report, สคริปต์ clean ที่ dry-run ก่อนเสมอ และแอป SwiftUI บน menu bar

เครื่องคนเขียนโค้ดจะค่อย ๆ เต็มไปด้วยเศษ toolchain: Android NDK, Flutter SDK, simulator runtime, `node_modules`, cache ของ Gradle กับ Homebrew repo นี้วัดขนาดให้ บอกว่าอะไรลบได้ และช่วยลบของระดับโปรเจกต์ (build ของ Flutter / Node / Rust) โดย dry-run ก่อนเสมอ

> **รอบล่าสุดที่รันจริง (8–9 ธ.ค. 2026): พื้นที่ว่าง 77Gi → 183Gi = คืน 106 GB**
> (ถ้าดู `/System/Volumes/Data` จะเห็น used 332Gi → 250Gi = 82Gi ซึ่งไม่ขัดกัน — เริ่มวัด Data ตอนที่ล้าง cache กับ flutter/node ไปแล้ว ~24 GB, 82 + 24 = 106)

ตัวเลขทุกอันใน repo นี้คือของที่ **วัดจากเครื่องจริง** ไม่ใช่เดา

## ทำอะไรได้บ้าง

- **สคริปต์ report** (Python 3 ไม่ต้องลง library) สแกนที่กินที่ที่เจอบ่อย พิมพ์ขนาด พร้อมคำสั่งเอาคืน
- **สคริปต์ clean** (bash) ลบ build ของทุกโปรเจกต์ Flutter / Node / Rust ใต้โฟลเดอร์ที่เลือก
- **DiskCleanUI** แอป menu bar + หน้าต่าง สแกน แบ่งตามระดับความเสี่ยง และลบได้พร้อมสวิตช์ *Dry run*
- **MCP server** (Python รันด้วย `uv`) ให้ผู้ช่วย AI ตรวจและล้างพื้นที่ดิสก์ได้ โดยต้อง preview และมี confirm token ก่อนลบทุกครั้ง: [docs/mcp.th.md](docs/mcp.th.md)
- **เอกสารอ้างอิง** อธิบายว่าทำไม `df` กับ `du` ไม่ตรงกัน จะได้อ่านเลขถูกก่อนลบ: [docs/reading-disk-usage.th.md](docs/reading-disk-usage.th.md)

<!-- TODO: ใส่ screenshot ของ DiskCleanUI เช่น docs/images/app.png -->

## สิ่งที่ต้องมี

- macOS 13 ขึ้นไป (ทดสอบบน Apple Silicon)
- Python 3 สำหรับสคริปต์ report
- Swift 5.9+ (Xcode หรือ Command Line Tools) สำหรับ build แอป
- ไม่บังคับ: ให้ **Full Disk Access** กับ Terminal เพื่อสแกน `~/Library/Application Support/MobileSync` ฯลฯ ได้ (ไม่ให้ก็รันได้ แค่ขึ้น `Operation not permitted`)

## ติดตั้ง / build

```bash
git clone <this-repo-url> macos-disk-cleanup
cd macos-disk-cleanup

# build แอป (ได้ DiskCleanUI/DiskClean.app, ad-hoc signed)
cd DiskCleanUI && bash make_app.sh
open DiskClean.app
```

สคริปต์ไม่ต้องติดตั้ง รันจาก checkout ได้เลย

## เริ่มเร็ว

```bash
python3 scripts/report/disk_report.py
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry-run ก่อนเสมอ
bash scripts/clean/clean_node.sh ~/Projects         # ถาม y/n ก่อนลบ
bash scripts/clean/clean_node.sh --lang th ~/Projects   # แสดงผลเป็นภาษาไทย (en หรือ th) ใช้ได้กับทั้งสามสคริปต์
cd DiskCleanUI && bash make_app.sh
```

คำสั่งและตัวเลือกที่เหลืออยู่ใน [docs/cli.th.md](docs/cli.th.md) และ [docs/app.th.md](docs/app.th.md)

## 🛡️ ความปลอดภัย

1. **Dry run ก่อนเสมอ** `clean_flutter.sh -n` กับสวิตช์ *Dry run* ในแอปจะแสดงรายการที่จะลบโดยไม่ลบอะไร
2. **ตรวจ pin ของเวอร์ชัน** Android NDK กับ Flutter SDK (fvm) สะสมเงียบ ๆ แต่โปรเจกต์ pin เวอร์ชันไว้ (`ndkVersion` ใน `build.gradle`, `.fvmrc`) เครื่องมือจะหา pin เหล่านั้น เก็บทุกเวอร์ชันที่ pin + ตัวใหม่สุด ที่เหลือถึงลบได้
3. **แบ่งระดับ** ทุกอย่างอยู่ในระดับ ลบได้ทันที (สร้างใหม่เอง) / ลบได้แต่ต้อง download-build ใหม่ / ลบได้บางส่วน (เลือกเอง)
4. **ไม่ลบให้อัตโนมัติ** แอปแสดงรายการเหล่านี้เป็น "ต้องทำเอง" (อ่านอย่างเดียว ไม่มี checkbox) และด่านสุดท้ายก่อนลบจะปฏิเสธ path นอก home, โฟลเดอร์ระดับบนของ user และของในรายการนี้ สคริปต์ก็ไม่แตะเช่นกัน:
   - `~/Downloads` (มักมีไฟล์งานจริงปน ไม่ใช่แค่ installer)
   - `Docker.raw` (ลบแล้วหาย **ทั้ง image และ volume** ซึ่งอาจมี database จริง)
   - app-support ของแอปที่กำลังรันอยู่
   - Flutter SDK ที่ pin และ NDK ที่ pin
   - ไฟล์ cloud on-demand (เช่น `~/Library/CloudStorage/*`) ที่ไม่ได้กินดิสก์จริง
   - ของนอก home (เช่น `/usr/local/share/dotnet`) ที่ต้องใช้ `sudo`

## เอกสาร

- [บรรทัดคำสั่ง](docs/cli.th.md): สคริปต์ report, สคริปต์ clean พร้อมตัวเลือก และวิธีเลือกภาษาของผลลัพธ์
- [แอป](docs/app.th.md): DiskCleanUI, การสแกน, Dry run และส่วนเวอร์ชัน
- [MCP server](docs/mcp.th.md): ให้ผู้ช่วย AI ตรวจและล้างพื้นที่ดิสก์ วิธีติดตั้ง และการป้องกันการลบ
- [สูตรลบ](docs/recipes.th.md): พื้นที่มักหายไปไหน พร้อมคำสั่งคัดลอกไปใช้ได้ตามระดับความเสี่ยง
- [อ่านเลขดิสก์ให้ถูกก่อนลบ](docs/reading-disk-usage.th.md): กับดัก `df /`, sparse file, `du` นับ hardlink เกิน, ที่ต้องใช้ root, APFS snapshot และ container
- ร่วมพัฒนา: [CONTRIBUTING.th.md](CONTRIBUTING.th.md) ประวัติเวอร์ชัน: [CHANGELOG.th.md](CHANGELOG.th.md)

## License

[MIT](LICENSE)
