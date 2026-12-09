import Foundation

/// ด่านสุดท้ายก่อนลบ — ถ้า path ไม่ผ่านจะไม่ถูกลบ ไม่ว่ามาจากไหน
enum Safety {
    static func validate(_ t: Target) -> String? {
        let home = Scanner.home
        let p = t.path
        guard p.hasPrefix("/") else { return "ไม่ใช่ absolute path" }
        guard (p as NSString).standardizingPath == p, !p.contains("/../") else { return "path ไม่ normalize" }
        guard p.hasPrefix(home + "/") else { return "อยู่นอก home" }
        let forbidden = ["", "/Documents", "/Desktop", "/Downloads", "/Library", "/Pictures", "/Movies",
                         "/Music", "/Applications", "/Library/Application Support", "/Library/Caches"].map { home + $0 }
        if forbidden.contains(p) { return "โฟลเดอร์ระดับบนของ user" }
        for m in Scanner.protectedPaths where p == m || p.hasPrefix(m + "/") || m.hasPrefix(p + "/") {
            return "อยู่ในรายการ ⚠️ ต้องทำเอง (\(m))"
        }
        if t.contentsOnly {
            let a = try? FileManager.default.attributesOfItem(atPath: p)
            if (a?[.type] as? FileAttributeType) == .typeSymbolicLink { return "เป็น symlink" }
        }
        return nil
    }
}

enum Cleaner {
    /// รันใน background thread — log ผ่าน closure
    static func run(items: [CleanItem], dryRun: Bool, log: @escaping (String) -> Void) {
        let fm = FileManager.default

        func runCommands(_ item: CleanItem) -> Bool {
            var allOK = true
            for argv in item.commands {
                let line = argv.joined(separator: " ")
                if dryRun {
                    log("  [DRY RUN] จะรัน: \(line)" + (item.commandFirst ? " (ถ้าไม่สำเร็จ จะลบ directory แทน)" : ""))
                    continue
                }
                guard let exe = argv.first, exe.hasPrefix("/"), fm.isExecutableFile(atPath: exe) else {
                    log("  ✗ ไม่พบโปรแกรม: \(line)"); allOK = false; continue
                }
                let r = Shell.runSync(exe, Array(argv.dropFirst()), env: item.env)
                // sdkmanager พิมพ์ deprecation warning ปนมา — ดูเฉพาะ exit code และดูว่า path หายจริงไหม ไม่ parse output
                let tail = (r.out + r.err).split(separator: "\n").map(String.init)
                    .filter { !$0.lowercased().contains("warning") }.suffix(3).joined(separator: " | ")
                log("  \(r.status == 0 ? "✓" : "✗ (exit \(r.status))") \(line)\(tail.isEmpty ? "" : " — " + tail)")
                if r.status != 0 { allOK = false }
            }
            return allOK
        }

        func removeTargets(_ item: CleanItem, fallback: Bool) {
            for t in item.targets {
                if let why = Safety.validate(t) { log("  ✗ ข้าม \(t.display) — \(why)"); continue }
                guard Scanner.exists(t.path) else {
                    if !fallback { log("  – ไม่พบ \(t.display)") }
                    continue
                }
                if dryRun { log("  [DRY RUN] จะลบ \(t.display)"); continue }
                if t.contentsOnly {
                    let kids = (try? fm.contentsOfDirectory(atPath: t.path)) ?? []
                    var ok = 0, fail = 0
                    for k in kids {
                        do { try fm.removeItem(atPath: t.path + "/" + k); ok += 1 } catch { fail += 1 }
                    }
                    log("  ✓ ลบเนื้อหาใน \(t.path) — สำเร็จ \(ok), ล้มเหลว \(fail)")
                } else {
                    do { try fm.removeItem(atPath: t.path); log("  ✓ ลบ \(t.path)\(fallback ? " (fallback: ลบ directory โดยตรง)" : "")") }
                    catch { log("  ✗ ลบไม่ได้ \(t.path) — \(error.localizedDescription)") }
                }
            }
        }

        for item in items where !item.isLocked {
            log("▶ \(item.name)\(item.sizeKB.map { " (\(Fmt.size($0)))" } ?? "")")
            if item.commandFirst && !item.commands.isEmpty {
                // คำสั่งของ manager ก่อน (fvm remove / sdkmanager --uninstall); ถ้า path ยังอยู่ → ลบ directory แทน
                _ = runCommands(item)
                if dryRun { removeTargets(item, fallback: true); continue }
                let left = item.targets.filter { Scanner.exists($0.path) }
                if left.isEmpty { log("  ใช้: คำสั่งของ manager") }
                else { log("  คำสั่งของ manager ไม่ได้ลบ \(left.count) path → fallback ลบ directory"); removeTargets(item, fallback: true) }
            } else {
                removeTargets(item, fallback: false)
                _ = runCommands(item)
            }
        }
    }
}
