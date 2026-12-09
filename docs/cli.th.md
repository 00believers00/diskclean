# บรรทัดคำสั่ง

[English](cli.md) | **ไทย**

## 🔍 รัน Report

```bash
# Full report (แนะนำ)
python3 scripts/report/disk_report.py > full_report.txt 2>&1 && cat full_report.txt

# รันแยกส่วน
python3 scripts/report/check_system_data.py > result.txt 2>&1
python3 scripts/report/check_system_data_2.py > result.txt 2>&1
python3 scripts/report/check_android_flutter.py > result.txt 2>&1
```

## สคริปต์ clean

```bash
bash scripts/clean/clean_flutter.sh -n ~/Projects   # dry-run ก่อนเสมอ
bash scripts/clean/clean_flutter.sh ~/Projects      # ลบจริง
bash scripts/clean/clean_node.sh ~/Projects         # ถาม y/n ก่อนลบ
bash scripts/clean/clean_node.sh -y ~/Projects      # ไม่ถาม (ใช้ตอนรันอัตโนมัติ)
bash scripts/clean/clean_rust.sh -n ~/Projects      # dry-run: แสดงรายการ target/ พร้อมขนาด
bash scripts/clean/clean_rust.sh ~/Projects         # ถาม y/n ก่อนลบ (-y ข้ามการถาม)
bash scripts/clean/clean_node.sh --lang th ~/Projects   # แสดงผลเป็นภาษาไทย (en หรือ th) ใช้ได้กับทั้งสามสคริปต์
```

`clean_flutter.sh` มี `-m` ด้วย (manual mode: ลบไฟล์ build โดยไม่ต้องใช้ Flutter SDK)

`clean_rust.sh` มี `-n` / `--dry-run`, `-y` / `--yes` และ `-h` / `--help` ส่วน path ไม่บังคับ ค่าเริ่มต้นคือ `~/Documents` และลบเฉพาะ `target/` ที่อยู่ข้าง `Cargo.toml`

ทั้งสามสคริปต์แสดงผลเป็นภาษาอังกฤษหรือภาษาไทย ภาษาถูกเลือกตามลำดับนี้: `--lang en|th` หรือตัวแปรสภาพแวดล้อม `DISKCLEAN_LANG` ก่อน จากนั้นดู locale (`LC_ALL`, `LC_MESSAGES`, `LANG` ถ้าตัวใดขอภาษาไทยก็ใช้ไทย) และถ้าไม่มีอะไรเลยจะใช้ภาษาอังกฤษ `-h` แสดงวิธีใช้เป็นภาษาที่เลือก ค่าที่ไม่รู้จัก เช่น `--lang xx` จะจบด้วยรหัส 2

← [README](../README.th.md)
