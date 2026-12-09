import SwiftUI

/// ระดับความปลอดภัยตาม README: 🔴 ลบได้ทันที / 🟡 ลบได้แต่ต้อง build-download ใหม่ / 🔵 ลบได้บางส่วน
enum Tier: Int, Comparable {
    case safe = 0, rebuildable, partial

    static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }

    var title: String {
        switch self {
        case .safe: return L("Safe to delete", "ลบได้ทันที")
        case .rebuildable: return L("Rebuild needed", "ลบได้ แต่ต้อง download/build ใหม่")
        case .partial: return L("Partly deletable", "ลบได้บางส่วน")
        }
    }
}

/// เป้าหมายการลบ — `contentsOnly` = ลบข้างในโฟลเดอร์ แต่เก็บตัวโฟลเดอร์ไว้ (เช่น DiagnosticReports/*)
struct Target: Hashable {
    let path: String
    var contentsOnly: Bool = false
    var display: String { contentsOnly ? path + "/*" : path }
}

struct CleanItem: Identifiable {
    let id: String
    var name: LocText
    var tier: Tier
    /// สิ่งที่จะถูกลบจริง (ว่างได้ ถ้าใช้ commands)
    var targets: [Target]
    /// คำสั่ง (argv[0] = absolute path ของ executable) — ไม่ผ่าน shell
    var commands: [[String]] = []
    /// path ที่ใช้วัดขนาดด้วย du
    var measure: [Target]
    var note: LocText? = nil
    /// ไม่ใช่ nil = ติ๊กไม่ได้ (pinned / ใหม่สุด)
    var lockedReason: LocText? = nil
    var sizeKB: Int64? = nil   // nil = กำลังวัด
    /// โปรเจกต์ที่ pin เวอร์ชันนี้ (ใช้แสดงในส่วน "ล็อกไว้")
    var pinnedBy: [String] = []
    /// ส่วน "เวอร์ชัน": group = fvm / node / android / go (nil = ไม่ใช่ toolchain version), kind = ndk / build-tools / ...
    var group: String? = nil
    var kind: String? = nil
    /// ป้ายสั้น ๆ ข้างชื่อ เช่น default, ใหม่สุด, Need setup
    var tags: [LocText] = []
    /// เหตุผลล็อกอื่น ๆ นอกจาก pin (active / ใหม่สุด / implicit pin) แสดงต่อท้าย "ใช้โดย …"
    var lockExtra: [LocText] = []
    /// ตัวแปร environment ของ commands (เช่น JAVA_HOME ของ sdkmanager)
    var env: [String: String] = [:]
    /// true = รัน commands ก่อน ถ้า path ยังอยู่ค่อยลบ directory แทน (fallback) แล้ว log ว่าใช้อะไร
    var commandFirst = false
    var preselect = true
    /// ใช้เรียงเวอร์ชันในหน้า "เวอร์ชัน" (ใหม่ → เก่า)
    var vkey: [Int] = []

    var isLocked: Bool { lockedReason != nil }

    var displayPaths: [String] {
        let src = targets.isEmpty ? measure : targets
        return src.map { $0.display }
    }
}

/// รายการที่ "ต้องทำเอง" — read-only ไม่มี checkbox
struct ManualItem: Identifiable {
    let id: String
    let name: LocText
    let path: String
    let reason: LocText
    var short: LocText = ""
    let command: String
    var sizeKB: Int64? = nil
}

struct MissingPin: Identifiable {
    var id: String { label }
    let label: String          // เช่น "18", ">=0.8 <0.11"
    let projects: [String]
    var note: LocText = ""
}

/// หนึ่งกลุ่มในส่วน "เวอร์ชัน" — items อยู่ใน AppState.items (กรองด้วย group == id)
struct VersionGroup: Identifiable {
    let id: String
    let title: LocText
    var icon: String = "shippingbox"
    var notes: [LocText] = []        // บรรทัดอธิบายใต้หัวกลุ่ม
    var warning: LocText? = nil      // บรรทัดเดียวที่เห็นบนจอ (เฉพาะที่เปลี่ยนสิ่งที่ผู้ใช้ทำ)
    var warningHelp: LocText = ""   // คำอธิบายเต็มใน tooltip
    var kinds: [(id: String, title: LocText)] = []
    var missing: [MissingPin] = []  // pin ที่ไม่มีเวอร์ชันนั้นติดตั้งอยู่
    var missingTitle = LocText("Pinned but not installed", "pin แต่ไม่ได้ติดตั้ง")
}

struct Discovery {
    var tc = ToolchainDiscovery()
    var ndkPins: [String: Int] = [:]      // version -> จำนวนโปรเจกต์ที่ pin
    var ndkPinProjects = 0                // จำนวนโปรเจกต์ที่มี ndkVersion pin ตรง ๆ
    var flutterNdkProjects = 0            // จำนวนไฟล์ที่ใช้ flutter.ndkVersion
    var fvmPins: [String: Int] = [:]      // version -> จำนวนโปรเจกต์
    var ndkPinMap: [String: [String]] = [:]
    var fvmPinMap: [String: [String]] = [:]
    var fvmPinFiles = 0                   // จำนวนไฟล์ .fvmrc / fvm_config.json ที่อ่านได้
    var rustTargets: [String] = []
    var flutterDirs: [String] = []
    var nodeDirs: [String] = []
}

struct DiskUsage {
    var totalKB: Int64
    var usedKB: Int64
    var freeKB: Int64
}

enum Fmt {
    static func size(_ kb: Int64) -> String {
        let d = Double(kb)
        if kb >= 1024 * 1024 { return String(format: "%.1f GB", d / 1024 / 1024) }
        if kb >= 1024 { return String(format: "%.0f MB", d / 1024) }
        return "\(kb) KB"
    }
    static func gb(_ kb: Int64) -> String { String(format: "%.2f GB", Double(kb) / 1024 / 1024) }
    static func gShort(_ kb: Int64) -> String { "\(kb / 1024 / 1024)G" }
}
