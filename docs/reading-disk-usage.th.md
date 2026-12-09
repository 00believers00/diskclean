# อ่านเลขดิสก์ให้ถูกก่อนลบ

**ไทย** | [English](reading-disk-usage.md)

ก่อนลบอะไร ให้แน่ใจก่อนว่าเลขที่เห็นมันแปลว่าอย่างที่คิด macOS มีหลายจุดที่เครื่องมือที่ใช้กันทั่วไปให้ข้อมูลหลอก ทุกข้อด้านล่างวัดจริงบน Apple Silicon + APFS

## 1. `df -h /` โกหก

macOS รุ่นใหม่แยก system ไปอยู่บน volume ที่ sealed (อ่านอย่างเดียว) ส่วนข้อมูลของเราอยู่อีก volume

```bash
df -h /                      # ~13Gi used - นี่คือ sealed system volume เฉย ๆ
df -h /System/Volumes/Data   # ~250Gi used <- อันนี้คือของจริง
```

ดูที่ว่างต้องดูที่ `/System/Volumes/Data` เสมอ

## 2. sparse file - `ls -lh` กับ `du -sh` ไม่ตรงกัน ให้เชื่อ `du`

บางไฟล์ (ตัวดังคือ disk image ของ Docker) ประกาศขนาดใหญ่โต แต่กินที่จริงเฉพาะ block ที่เขียนไปแล้ว

```bash
ls -lh ~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw   # 60G (บนกระดาษ)
du -sh ~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw   # 9.3G <- จริง
```

## 3. `du` ก็นับเกินได้ (hardlink)

`npm` / `pnpm` ใช้ hardlink กันเยอะมาก ยอด `du` ของหลายโฟลเดอร์รวมกันเลย**เกินของจริง** อยากรู้ว่า "คืนไปเท่าไหร่จริง" ให้วัดส่วนต่างของ `df`:

```bash
df -g /System/Volumes/Data            # จดก่อนลบ
# ... ลบ ...
df -g /System/Volumes/Data            # ลบส่วนต่าง = ที่คืนจริง
```

รอบหนึ่ง `du` บอกว่าล้าง Flutter + Node ได้รวม ~16 GB แต่ `df` ขยับแค่ ~12 GB ส่วนต่างคือ hardlink ที่ `du` นับซ้ำ (ลบ npm cache ไปก่อนแล้ว ไฟล์ที่ link หากันจึงถูกนับหลายรอบ)

## 4. ตามหาที่หายที่ต้องสิทธิ์ root

ให้ **Full Disk Access** กับ Terminal ก่อน (System Settings -> Privacy & Security -> Full Disk Access) แล้วค่อย:

```bash
sudo du -sh -x /System/Volumes/Data/* 2>/dev/null | sort -rh | head -20
du -sh ~/.Trash ~/Library/Mail ~/Library/Messages ~/Pictures/*.photoslibrary 2>/dev/null
```

## 5. APFS snapshot กิน block ของไฟล์ที่ "ลบแล้ว"

ลบไปเยอะแต่ที่ว่างไม่เพิ่ม -> น่าจะมี snapshot (ส่วนมากของ Time Machine) ค้างอยู่

```bash
tmutil listlocalsnapshots /          # มีแค่บรรทัดหัว "Snapshots for disk /:" = ไม่มี snapshot
sudo tmutil deletelocalsnapshots /
```

## 6. APFS container แยก

runtime image ของ iOS Simulator (16 GB จาก 19 GB ของ `CoreSimulator` ในรอบที่วัด) ถูก mount มาจาก APFS container อื่น `du` ใน home จึงมองไม่เห็นเลย:

```bash
diskutil list
du -sh /Library/Developer/CoreSimulator
```

ต้องดูที่ `/Library/Developer` ไม่ใช่แค่ `~/Library/Developer`
