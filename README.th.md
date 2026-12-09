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

## วิธีใช้

### 🔍 รัน Report

```bash
# Full report (แนะนำ)
python3 scripts/report/disk_report.py > full_report.txt 2>&1 && cat full_report.txt

# รันแยกส่วน
python3 scripts/report/check_system_data.py > result.txt 2>&1
python3 scripts/report/check_system_data_2.py > result.txt 2>&1
python3 scripts/report/check_android_flutter.py > result.txt 2>&1
```

### สคริปต์ clean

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

### แอป

DiskCleanUI อยู่บน menu bar และเปิดหน้าต่างได้ **สแกน** จะวัดขนาดจริงบนดิสก์ (`du -sk`) ของ `/System/Volumes/Data` หา pin ของเวอร์ชัน แล้วแสดงทุกอย่างตามระดับ เปิด **Dry run** ไว้จนกว่าจะอ่านแล้วว่าจะลบอะไร สแกนหาโปรเจกต์ใน `~/Documents` ส่วน **Report** จะรัน `scripts/report/disk_report.py` แล้วแสดงผล แอปหา repo จาก `Contents/Resources/repo_root.txt` ที่ `make_app.sh` เขียนไว้ ถ้าย้าย checkout ให้ build แอปใหม่ แอปมีให้เลือกทั้งภาษาอังกฤษและไทย สลับได้ที่ตัวเลือก **EN / ไทย** บน toolbar ของหน้าต่าง และเมื่อเปิดครั้งแรกจะใช้ภาษาตามภาษาของระบบ

#### ส่วนเวอร์ชัน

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

## 📏 ขนาดที่เจอจริง (เรียงจากใหญ่ไปเล็ก)

| ของ | ขนาดก่อนลบ | หมายเหตุ |
|---|---|---|
| `~/Library/Android/sdk` | 36 GB | ในนั้น `ndk` 23 GB (9 เวอร์ชัน!) — **แชมป์** |
| `/Library/Developer/CoreSimulator` | 19 GB | 16 GB คือ runtime image ของ iOS (อยู่บน APFS container แยก) |
| `/opt/homebrew` | 16 GB | Cellar 15 GB (llvm 5.2 / proj 1.5 / qt 822M) |
| `~/Library/Application Support/Claude` | 14 GB | `vm_bundles` 11 GB — VM ของแอป desktop |
| `~/.android/avd` | 11 GB | emulator image |
| `Docker.raw` | 60 GB บนกระดาษ / **9.3 GB จริง** | sparse file — อย่าตื่น |
| `/usr/local/share/dotnet` | 9.1 GB | |
| `~/Library/Android/sdk/system-images` | 8.4 GB | |
| ~40 `node_modules` + `.next` | ~9 GB | |
| 105 Flutter project builds | ~8 GB | |
| `~/fvm` | 6.8 GB | 3 SDK แต่ **pin ไว้หมด** ลบไม่ได้เลย |
| `~/.cocoapods/repos` | 5.8 GB | |
| `~/Downloads` | 4.2 GB | **มีไฟล์งานจริงปนอยู่** |
| `~/Library/pnpm` | 3.9 GB | |
| `~/.cache` / `~/.dartServer` / `~/.sonarlint` | 2.8 GB / 972 MB / 927 MB | เศษ toolchain |
| `~/Library/Caches/Google` | 2.6 GB | Chrome + Android Studio |
| `~/Library/Application Support/com.apple.wallpaper` | 1.5 GB | วิดีโอ aerial ที่โหลดมา |
| `~/Library/Caches/Adobe` | 1.1 GB | |
| `~/Library/Caches/go-build` | 760 MB | |

ที่ **ว่างเปล่า** บนเครื่องที่วัด (ไม่ต้องไปตามหา): Xcode `Archives`, `iOS DeviceSupport`, `MobileSync/Backup`, `/var/vm` (sleepimage)

## สูตรลบ

เปลี่ยน path เป็นของตัวเอง ของในระดับ 🟡 จะถูก download/build ใหม่ตอนใช้ครั้งถัดไป

### 🔴 ลบได้ทันที (ไม่กระทบงาน)

```bash
rm -rf ~/.gradle/caches                      # Gradle cache
rm -rf ~/Library/Logs/DiagnosticReports/*    # crash reports

# Rust target/ (หรือใช้ scripts/clean/clean_rust.sh)
find ~/Projects -name "target" -type d -maxdepth 6 | \
  xargs -I{} sh -c 'test -f "$(dirname {})/Cargo.toml" && rm -rf "{}"'

# APFS Snapshot (Time Machine local)
tmutil listlocalsnapshots /          # ดูก่อน — มีแค่บรรทัดหัว = ไม่มี snapshot
sudo tmutil deletelocalsnapshots /

# เศษ toolchain — ดูขนาดก่อน แล้วลบ (สร้างใหม่เองทุกตัว)
du -sh ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build \
       ~/Library/Developer/Xcode/DerivedData \
       "$HOME/Library/Application Support/com.apple.wallpaper" 2>/dev/null
rm -rf ~/.cache ~/.dartServer ~/.sonarlint ~/Library/Caches/go-build
rm -rf ~/Library/Developer/Xcode/DerivedData
rm -rf "$HOME/Library/Application Support/com.apple.wallpaper"   # 1.5 GB โหลดกลับเองเมื่อเลือกภาพ aerial อีกครั้ง
```

~~Hibernation Image~~ — ข้ามไปได้บน Apple Silicon: `/var/vm` ว่าง และ `pmset -g` โชว์ `hibernatemode 0` อยู่แล้ว ไม่มี `sleepimage` ก้อนใหญ่ให้ลบ เรื่องนี้ใช้กับ **Intel Mac รุ่นเก่า** เท่านั้น (`pmset -g | grep hibernatemode`)

### 🟡 ลบได้ แต่ต้อง download/build ใหม่

**🏆 Android NDK — ตัวทำแต้มสูงสุด (23 GB / 9 เวอร์ชัน)** NDK ซ้อนกันเงียบ ๆ ทีละเวอร์ชันจากทุกโปรเจกต์ที่เคย build **ห้ามลบมั่ว** เพราะโปรเจกต์ pin เวอร์ชันไว้ใน `build.gradle`

```bash
# 1) ดูว่ามีอะไรอยู่
du -sh ~/Library/Android/sdk/ndk/* | sort -rh

# 2) หาเวอร์ชันที่โปรเจกต์ pin ไว้
grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' \
  --include=build.gradle --include=build.gradle.kts ~/Projects 2>/dev/null \
  | grep -oE '[0-9][0-9.]+' | sort -u

# 3) เก็บทุกเวอร์ชันที่ pin + ตัวใหม่สุด ที่เหลือลบ
rm -rf ~/Library/Android/sdk/ndk/<version>
```

ผลรอบจริง: 23 GB → เก็บไว้ 4 เวอร์ชัน ทั้ง SDK จาก 36 GB เหลือ 15 GB

> ⚠️ 45 โปรเจกต์ใช้ `flutter.ndkVersion` (Flutter SDK เป็นคนตัดสินเวอร์ชัน ไม่ได้ pin ใน repo) → Gradle อาจโหลด NDK ใหม่ตอน build ครั้งถัดไป **ช้า แต่ไม่พัง** นับได้ด้วย:
> `grep -rl 'flutter.ndkVersion' --include=build.gradle --include=build.gradle.kts ~/Projects | wc -l`

**iOS Simulator (19 GB)** ไม่ต้องเข้า Xcode GUI ใช้ CLI ได้หมด:

```bash
xcrun simctl list devices
xcrun simctl delete all               # หรือ: xcrun simctl delete unavailable
xcrun simctl runtime list             # ก้อนใหญ่อยู่ที่นี่
xcrun simctl runtime delete all
```

`/Library/Developer/CoreSimulator` จาก 19 GB → **5.2 MB** runtime image อยู่บน APFS container แยก `du` ใน home จึงมองไม่เห็น — ต้องดูที่ `/Library/Developer` (ดู [เอกสาร](docs/reading-disk-usage.th.md)) โหลดกลับ ~8 GB ผ่าน Xcode → Settings → Components (ต้องใช้ GUI)

**fvm (Flutter SDK หลายเวอร์ชัน) 6.8 GB**

```bash
fvm list
find ~/Projects -name .fvmrc -o -name fvm_config.json | xargs cat 2>/dev/null   # ใคร pin อะไร
fvm remove <version>                                                          # ลบเฉพาะตัวที่ไม่มีใคร pin
```

`.fvmrc` ใช้ key `"flutter"` ส่วน `fvm_config.json` (ของเก่า) ใช้ `"flutterSdkVersion"` เก็บตัวที่ pin + ตัวใหม่สุด รอบที่วัดทั้ง 3 เวอร์ชัน pin ไว้หมด → ลบไม่ได้เลยแม้แต่ตัวเดียว (6.8 GB นี้ต้องยอม)

**Android AVD / Emulator (11 GB), SDK platform / system-images (8.4 GB)**

```bash
~/Library/Android/sdk/emulator/emulator -list-avds
~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager list avd
~/Library/Android/sdk/cmdline-tools/latest/bin/avdmanager delete avd -n <name>
rm -rf ~/.android/avd                  # ลบทั้งหมด

sdkmanager --list_installed
sdkmanager --uninstall "platforms;android-XX" "system-images;android-XX;google_apis;arm64-v8a"
```

ถ้าไม่อยู่บน PATH:
`export PATH="$HOME/Library/Android/sdk/emulator:$HOME/Library/Android/sdk/cmdline-tools/latest/bin:$PATH"`
Google ขึ้น warning ว่า `sdkmanager` deprecated ตัวแทนคือ `android sdk` ในโฟลเดอร์เดียวกัน แต่ `sdkmanager` ยังทำงานได้ปกติ

**Homebrew (16 GB)**

```bash
du -sh /opt/homebrew/Cellar/* | sort -rh | head -20
brew cleanup --prune=all
brew uninstall llvm                    # 5.2 GB ถ้าไม่ได้ใช้
```

**pub / CocoaPods / npm / pnpm**

```bash
fvm dart pub cache clean               # หรือ rm -rf ~/.pub-cache
rm -rf ~/.cocoapods/repos              # 5.8 GB — `pod install` จะ clone กลับมาเอง
pnpm store prune                       # ~/Library/pnpm 3.9 GB
npm cache clean --force
```

**Docker**

```bash
docker images
docker ps -a
docker volume ls                       # เช็ก volume ก่อน
docker system prune -a --volumes       # ⚠️ volume หายด้วย
```

### 🔵 ลบได้บางส่วน (ต้องเลือกเอง)

```bash
du -sh ~/Library/Caches/Google/*       # Chrome + Android Studio 2.6 GB
rm -rf ~/Library/Caches/Google/Chrome  # ลบแค่ cache — history / password / bookmark อยู่ที่อื่น ไม่ถูกแตะ
rm -rf ~/Library/Caches/Adobe          # 1.1 GB

# build ของโปรเจกต์
bash scripts/clean/clean_flutter.sh -n ~/Projects    # ดูก่อน (105 โปรเจกต์ ~8 GB)
bash scripts/clean/clean_node.sh ~/Projects          # node_modules + .next (~9 GB)

du -sh /Applications/* | sort -rh | head -20
du -sh /Library/Developer/* | sort -rh
```

ลบแอปที่ไม่ใช้ผ่าน Finder / `brew uninstall --cask <app>`

### ⚠️ ระวัง — อย่าลบมั่ว

| ของ | ทำไมต้องระวัง | ทำแบบนี้แทน |
|---|---|---|
| `~/Library/Application Support/Claude` (14 GB) | เป็น VM ของแอปที่กำลังรันอยู่ ลบตอนเปิดอยู่ = แอปเจ๊ง | **ปิดแอปก่อน** แล้วค่อยลบ `vm_bundles` |
| `Docker.raw` (9.3 GB จริง) | ลบไฟล์นี้ = หาย **ทั้ง image และ volume** — volume อาจมี database จริง | เปิด Docker Desktop แล้ว `docker system prune -a --volumes` (ยังเสีย volume นะ — เช็กด้วย `docker volume ls` ก่อน) |
| `/usr/local/share/dotnet` (9.1 GB) | อยู่นอก home ต้องสิทธิ์ root | `sudo rm -rf /usr/local/share/dotnet` |
| `~/Downloads` (4.2 GB) | **มีไฟล์งานจริงปน** ไม่ใช่มีแต่ installer | `ls -lhS ~/Downloads \| head -30` แล้วเลือกเอง |
| fvm SDK + NDK ที่ pin ไว้ | ลบแล้ว build พังจนโหลดใหม่เสร็จ | เช็ก pin ตามวิธีข้างบนก่อน |
| `~/Library/CloudStorage/*` | ไฟล์ใหญ่ในนี้มักเป็น **cloud on-demand ไม่กินดิสก์จริง** | **อย่าเสียเวลาตาม** ลบไปก็ไม่ได้ที่คืน |

## เอกสาร

- [อ่านเลขดิสก์ให้ถูกก่อนลบ](docs/reading-disk-usage.th.md): กับดัก `df /`, sparse file, `du` นับ hardlink เกิน, ที่ต้องใช้ root, APFS snapshot และ container
- ร่วมพัฒนา: [CONTRIBUTING.th.md](CONTRIBUTING.th.md) ประวัติเวอร์ชัน: [CHANGELOG.th.md](CHANGELOG.th.md)

## License

[MIT](LICENSE)
