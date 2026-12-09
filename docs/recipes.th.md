# สูตรลบ

[English](recipes.md) | **ไทย**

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


เปลี่ยน path เป็นของตัวเอง ของในระดับ 🟡 จะถูก download/build ใหม่ตอนใช้ครั้งถัดไป

## 🔴 ลบได้ทันที (ไม่กระทบงาน)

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

## 🟡 ลบได้ แต่ต้อง download/build ใหม่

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

`/Library/Developer/CoreSimulator` จาก 19 GB → **5.2 MB** runtime image อยู่บน APFS container แยก `du` ใน home จึงมองไม่เห็น — ต้องดูที่ `/Library/Developer` (ดู [เอกสาร](reading-disk-usage.th.md)) โหลดกลับ ~8 GB ผ่าน Xcode → Settings → Components (ต้องใช้ GUI)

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

## 🔵 ลบได้บางส่วน (ต้องเลือกเอง)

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

## ⚠️ ระวัง — อย่าลบมั่ว

| ของ | ทำไมต้องระวัง | ทำแบบนี้แทน |
|---|---|---|
| `~/Library/Application Support/Claude` (14 GB) | เป็น VM ของแอปที่กำลังรันอยู่ ลบตอนเปิดอยู่ = แอปเจ๊ง | **ปิดแอปก่อน** แล้วค่อยลบ `vm_bundles` |
| `Docker.raw` (9.3 GB จริง) | ลบไฟล์นี้ = หาย **ทั้ง image และ volume** — volume อาจมี database จริง | เปิด Docker Desktop แล้ว `docker system prune -a --volumes` (ยังเสีย volume นะ — เช็กด้วย `docker volume ls` ก่อน) |
| `/usr/local/share/dotnet` (9.1 GB) | อยู่นอก home ต้องสิทธิ์ root | `sudo rm -rf /usr/local/share/dotnet` |
| `~/Downloads` (4.2 GB) | **มีไฟล์งานจริงปน** ไม่ใช่มีแต่ installer | `ls -lhS ~/Downloads \| head -30` แล้วเลือกเอง |
| fvm SDK + NDK ที่ pin ไว้ | ลบแล้ว build พังจนโหลดใหม่เสร็จ | เช็ก pin ตามวิธีข้างบนก่อน |
| `~/Library/CloudStorage/*` | ไฟล์ใหญ่ในนี้มักเป็น **cloud on-demand ไม่กินดิสก์จริง** | **อย่าเสียเวลาตาม** ลบไปก็ไม่ได้ที่คืน |

← [README](../README.th.md)
