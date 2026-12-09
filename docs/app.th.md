# แอป

[English](app.md) | **ไทย**


DiskCleanUI อยู่บน menu bar และเปิดหน้าต่างได้ **สแกน** จะวัดขนาดจริงบนดิสก์ (`du -sk`) ของ `/System/Volumes/Data` หา pin ของเวอร์ชัน แล้วแสดงทุกอย่างตามระดับ เปิด **Dry run** ไว้จนกว่าจะอ่านแล้วว่าจะลบอะไร สแกนหาโปรเจกต์ใน `~/Documents` ส่วน **Report** จะรัน `scripts/report/disk_report.py` แล้วแสดงผล แอปหา repo จาก `Contents/Resources/repo_root.txt` ที่ `make_app.sh` เขียนไว้ ถ้าย้าย checkout ให้ build แอปใหม่ แอปมีให้เลือกทั้งภาษาอังกฤษและไทย สลับได้ที่ตัวเลือก **EN / ไทย** บน toolbar ของหน้าต่าง และเมื่อเปิดครั้งแรกจะใช้ภาษาตามภาษาของระบบ

## ส่วนเวอร์ชัน

แถว **เวอร์ชัน** ใน sidebar (ระหว่าง เลือกเอง กับ ต้องทำเอง) จัดการเวอร์ชันของ toolchain 4 กลุ่ม กลุ่มจะโผล่ก็ต่อเมื่อติดตั้ง toolchain นั้นอยู่ และ badge คือยอดที่เสนอให้ลบได้รวมกัน

| กลุ่ม | หาจากไหน | วิธีลบ |
|---|---|---|
| Flutter, fvm | `~/fvm/versions` ตัว global คือ symlink `~/fvm/default` pin จาก `.fvmrc` (`flutter`) และ `.fvm/fvm_config.json` (`flutterSdkVersion`) | `fvm remove <เวอร์ชัน>` |
| Node, nvm | `~/.nvm/versions/node` ตัว default คือไฟล์ `~/.nvm/alias/default` pin จาก `.node-version`, `.nvmrc` และช่วง `engines.node` ใน `package.json` | ลบโฟลเดอร์เวอร์ชัน |
| Android SDK | `~/Library/Android/sdk`: `ndk`, `build-tools`, `platforms`, `cmake` | `sdkmanager --uninstall` ถ้าไม่สำเร็จลบโฟลเดอร์แทน (log บอกว่าใช้อะไร) |
| Go | `~/sdk/goX.Y.Z`, Homebrew `go` / `go@X.Y`, `~/.goenv`, `~/.gvm` และเครื่องมือใน `~/go/bin` (แสดงทีละตัว) | ลบโฟลเดอร์, `brew uninstall` หรือลบไฟล์ |

กติกาที่ใช้กับทุกกลุ่ม:

- **แสดงและลบเท่านั้น** ไม่มีปุ่มสลับ/activate เพราะตัวจัดการเหล่านี้ทำงานด้วยการแก้ `PATH` ใน shell profile ปุ่มใน GUI จะไม่เกิดผล หรือทำให้ terminal ที่เปิดอยู่ไม่ตรงกับตัวใหม่ โดยเฉพาะ nvm ซึ่งเป็น shell function และ `nvm use` มีผลแค่ shell ที่เรียก
- **ไม่เสนอให้ลบ:** เวอร์ชัน active/global, ตัวใหม่สุดของแต่ละชนิด และเวอร์ชันที่โปรเจกต์ pin จะแสดงเป็นแถวล็อกพร้อมเหตุผล กดขยายแถวล็อกจะเห็น "ใช้โดย <โปรเจกต์>"
- **pin แบบช่วง** ช่วง `engines.node` ใน `package.json` ล็อกทุกเวอร์ชัน Node ที่ติดตั้งอยู่และเข้าเงื่อนไข ส่วน pin ที่เวอร์ชันนั้นไม่ได้ติดตั้ง (เช่น `.node-version` ขอ Node ที่ไม่มีแล้ว) จะแสดงเป็น "pin แต่ไม่ได้ติดตั้ง"
- **Android** `build-tools`, `platforms`, `cmake` มี pin แบบอ่อน (`buildToolsVersion`, `compileSdk`, `targetSdk` ใน Gradle และหลายโปรเจกต์ปล่อยให้ Android Gradle Plugin เลือก build-tools เอง) แอปจึงเก็บตัวใหม่สุดของแต่ละชนิดเสมอ + ตัวที่ Gradle อ้างถึง แล้วเสนอเฉพาะที่เหลือ โปรเจกต์ที่ใช้ `flutter.ndkVersion` ไม่ได้เขียนเลขไว้ แต่ resolve จาก Flutter SDK ที่ใช้อยู่ แอปจึงถือเป็น implicit pin ของ NDK ตัวนั้น และเตือนว่ากลุ่ม NDK อาจต้องใช้เวอร์ชันที่ไม่มีใคร pin ตรง ๆ
- **Go** บรรทัด `go` ใน `go.mod` คือเวอร์ชันขั้นต่ำ ไม่ใช่เวอร์ชันตายตัว แอปล็อกเฉพาะ SDK ที่ตรงกับ directive (`1.21` ตรงกับ go1.21.x, `1.21.6` ตรงเป๊ะ) directive ที่ใหม่กว่า SDK ทุกตัวที่ติดตั้งจะแสดงในรายการ "ต้องการ Go ใหม่กว่าที่ติดตั้ง" SDK ที่ติดตั้งด้วย `.pkg` (`/usr/local/go`) ต้อง `sudo` ลบ จึงเป็นแถวล็อกที่นี่ และเป็นรายการคัดลอกคำสั่งใน ต้องทำเอง (JDK ของระบบก็เช่นกัน) **cache ของ Go ไม่ใช่เวอร์ชัน** module cache และ build cache อยู่ในระดับปกติ และลบด้วย `go clean -modcache` / `go clean -cache` เท่านั้น (module cache เป็น read-only ถ้าลบตรง ๆ จะล้มกลางทางและเหลือ cache พัง)

`sdkmanager` ไม่อยู่ใน `PATH` และต้องมี JDK แอปหาใน `cmdline-tools/*/bin` และใช้ JDK ที่มากับ Android Studio (หรือ `JAVA_HOME` / JDK ของระบบ) คำเตือน deprecated ของมันถูกข้าม ตัดสินความสำเร็จจาก exit code และจากว่าโฟลเดอร์หายไปจริง

← [README](../README.th.md)
