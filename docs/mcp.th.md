# MCP server

[English](mcp.md) | **ไทย**

## คืออะไร

โฟลเดอร์ `mcp/` มี [Model Context Protocol](https://modelcontextprotocol.io) server ที่ให้ผู้ช่วย AI ดูพื้นที่ดิสก์ของคุณ และลบให้เมื่อคุณอนุมัติ เป็น wrapper บาง ๆ ครอบ scanner ของแอป DiskClean จึงรู้ว่าโปรเจกต์ของคุณ pin toolchain เวอร์ชันไหนไว้ และจะไม่แตะต้องสิ่งเหล่านั้น สื่อสาร MCP ผ่าน `stdio` และมีหกเครื่องมือ

สิ่งที่ต้องมี:

- [`uv`](https://docs.astral.sh/uv/) เพราะ server ต้องใช้ Python 3.10 ขึ้นไป แต่ `python3` ของระบบ macOS เป็น 3.9 `uv` จะดึง CPython ที่เหมาะสมมาให้เอง จึงไม่ต้องติดตั้งอะไรเพิ่ม
- DiskCleanUI ที่ **build ไว้ก่อน** เพราะ server เรียกโหมด headless `--scan --json` และ `--clean --json` ของแอป

## ติดตั้ง

```bash
git clone git@github.com:00believers00/diskclean.git
cd diskclean
brew install uv                    # or: curl -LsSf https://astral.sh/uv/install.sh | sh
(cd DiskCleanUI && bash make_app.sh)
```

การรัน server ครั้งแรกจะสร้าง `mcp/.venv` และดาวน์โหลด dependency ถ้าอยากเช็กด้วยมือ:

```bash
cd mcp && uv run python tests/smoke.py
```

## ตั้งค่า

เปลี่ยน `/absolute/path/to/diskclean` เป็นที่อยู่ของ clone ของคุณ คำสั่งนี้ทดสอบรันจาก working directory ที่ไม่เกี่ยวข้องแล้ว เพื่อยืนยันว่าไม่ขึ้นกับที่ที่ client เริ่มมัน

### Claude Code

```bash
claude mcp add diskclean -- uv --directory /absolute/path/to/diskclean/mcp run diskclean-mcp
```

### Claude Desktop

เพิ่มส่วนนี้ลงใน `~/Library/Application Support/Claude/claude_desktop_config.json` แล้วรีสตาร์ท Claude Desktop:

```json
{
  "mcpServers": {
    "diskclean": {
      "command": "uv",
      "args": ["--directory", "/absolute/path/to/diskclean/mcp", "run", "diskclean-mcp"]
    }
  }
}
```

ถ้า Claude Desktop หา `uv` ไม่เจอ ให้ใส่ path เต็ม (`which uv`) ใน `command`

## เครื่องมือ

| Tool | อาร์กิวเมนต์ | ต้นทุน | ทำอะไร |
|---|---|---|---|
| `disk_summary` | ไม่มี | ทันที | `df` ของ `/System/Volumes/Data` พร้อมยอดรวมและอายุของผลสแกนใน cache |
| `scan` | `refresh=False` | ประมาณ 25-28 วินาที; ทันทีถ้าอยู่ใน cache (ไม่เกิน 10 นาที) | รายการแบ่งตามระดับ: safe, rebuildable, partial ส่วนรายการที่ล็อกคือที่ถูก pin |
| `list_pins` | ไม่มี | ทันทีถ้ามี cache | รายการที่ pin / ล็อก พร้อม `pinnedBy` และ pin ที่ขาดของแต่ละกลุ่ม |
| `report` | `refresh=False` | **หลายนาที**; cache ไว้ 1 ชั่วโมง | รัน `scripts/report/disk_report.py --json` |
| `preview_clean` | `ids` | ไม่กี่วินาที | dry run: อะไรจะถูกลบ ยอดรวม id ที่ข้าม และ `confirm_token` |
| `clean` | `ids`, `confirm_token` | วินาทีถึงหลายนาที | **ลบถาวร** |

## การลบทำงานอย่างไร

1. `scan` คืนรายการ แต่ละรายการมี `id`
2. `preview_clean` พร้อม id บางส่วนจากนั้นเป็น dry run คืนสิ่งที่จะถูกลบ ขนาดรวม id ที่ถูกข้าม และ `confirm_token`
3. ผู้ช่วยแสดงรายการและยอดรวมนั้นให้คุณดู แล้วรอคำตอบว่าตกลง
4. `clean` พร้อม `ids` ชุดเดิมและ `confirm_token` จะลบสิ่งเหล่านั้น เมื่อ clean สำเร็จ cache ของผลสแกนจะถูกลบ ดังนั้น `scan` ครั้งต่อไปจะได้ผลใหม่

สิ่งที่ถูกปฏิเสธ และเหตุผล:

- **Path** เครื่องมือรับเฉพาะ id ของรายการ `preview_clean(["/etc"])` จะถูกปฏิเสธด้วยข้อความ "only item ids returned by scan are accepted" id ที่มี `/` หรือ `,` หรือขึ้นต้นด้วย `-` จะถูกปฏิเสธ
- **ชุด id ที่ต่างไป** `confirm_token` ออกให้สำหรับ id ชุดที่ preview ไว้เท่านั้น token ผิดถูกปฏิเสธ และ token ถูกแต่เพิ่ม id เข้าไปอีกหนึ่งตัวก็ถูกปฏิเสธ ("ids do not match the previewed set") โมเดลจึงลบสิ่งที่ไม่ได้แสดงให้คุณดูก่อนไม่ได้
- **token ที่ใช้ซ้ำหรือเก่าเกินไป** token ใช้ได้ครั้งเดียวและหมดอายุใน 10 นาที token ถูกใช้ไปก่อนเริ่มรัน ถ้า clean ล้มเหลวต้อง preview ใหม่
- **รายการที่ล็อกและรายการ manual** รายการที่ถูก pin และรายการที่ต้องใช้ sudo ถูกแอปปฏิเสธไม่ว่าจะส่งอะไรมา `preview_clean` กับรายการที่ถูก pin จะคืนเป็น `skipped: locked` และไม่ออก token ให้

## Cache และตัวแปรสภาพแวดล้อม

cache อยู่ที่ `~/Library/Caches/diskclean/` (`scan.json` และ `report.json`) ทุกคำตอบที่มาจาก cache จะบอกอายุเป็นวินาที ส่ง `refresh=True` เพื่อบังคับรันใหม่

| ตัวแปร | ความหมาย |
|---|---|
| `DISKCLEAN_REPO` | root ของ repo ถ้า server หาไม่เจอ |
| `DISKCLEAN_APP` | path ของไฟล์ปฏิบัติการของแอป DiskClean |

## แก้ปัญหา

- **tool บอกว่ายังไม่ได้ build แอป** รัน `cd DiskCleanUI && bash make_app.sh` หรือกำหนด `DISKCLEAN_APP`
- **"requires a different Python" หรือ syntax error** server กำลังรันด้วย `python3` ของระบบ (3.9) ให้เริ่มผ่าน `uv run` ตามคำสั่งข้างบน เพื่อให้ `uv` จัด Python 3.10 ขึ้นไปให้
- **`report` ดูเหมือนค้าง** มันใช้เวลาหลายนาที ถ้าต้องการคำตอบเร็วให้ใช้ `disk_summary` หรือ `scan`

### เขียน client

ความล้มเหลวมาในรูป MCP error ที่ตั้ง `is_error` ไว้ ให้ตรวจแฟลกนั้น ไม่ใช่มองหา key `error` ใน body `confirm_token` ที่ถูกปฏิเสธหรือหมดอายุ, id ที่ไม่ตรงกับ preview, ไม่พบแอป หรือ timeout จะเกิดเป็น error ทั้งหมด ส่วนรายการใน `skipped` ไม่ใช่ error: เป็นวิธีที่ server รายงานว่ารายการนั้นถูก pin, ไม่รู้จัก หรือต้องใช้ sudo และการตอบกลับยังถือว่าสำเร็จ ให้บอกผู้ใช้ตามนั้น ไม่ใช่ถือว่าเป็นความล้มเหลว

← [README](../README.th.md)
