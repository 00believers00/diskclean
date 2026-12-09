import Foundation
import AppKit

/// Headless JSON modes: `--scan --json` and `--clean --json --ids a,b [--execute]`.
/// stdout carries only the JSON object; everything else goes to stderr.
enum Headless {
    static var args: [String] { CommandLine.arguments }
    static var isScan: Bool { args.contains("--scan") && args.contains("--json") }
    static var isClean: Bool { args.contains("--clean") && args.contains("--json") }
    static var active: Bool { isScan || isClean }

    static func stderr(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

    static var langName = "en"

    static func emit(_ obj: [String: Any], code: Int32 = 0) -> Never {
        let data = (try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])) ?? Data("{\"schemaVersion\":1,\"error\":\"serialization failed\"}".utf8)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
        fflush(stdout)
        exit(code)
    }

    @MainActor static func applyLang() {
        var l = Lang.en
        if let i = args.firstIndex(of: "--lang") {
            guard i + 1 < args.count, let v = Lang(rawValue: args[i + 1]) else { fail("--lang must be en or th") }
            l = v
        }
        langName = l.rawValue
        I18n.shared.setTransient(l)
    }

    static func fail(_ msg: String) -> Never { emit(["schemaVersion": 1, "error": msg], code: 2) }

    static func loc(_ t: LocText) -> [String: String] { ["en": t.en, "th": t.th] }
    static func locOrNull(_ t: LocText?) -> Any { t.map { loc($0) } ?? NSNull() }
    static func kb(_ v: Int64?) -> Any { v.map { $0 as Any } ?? NSNull() }

    static func tierName(_ t: Tier) -> String {
        switch t { case .safe: return "safe"; case .rebuildable: return "rebuildable"; case .partial: return "partial" }
    }

    /// Validates arguments; returns the id list for clean mode. Exits 2 on usage errors.
    static func parseIds() -> [String] {
        guard let i = args.firstIndex(of: "--ids"), i + 1 < args.count, !args[i + 1].hasPrefix("--") else {
            fail("--clean requires --ids a,b,c")
        }
        let ids = args[i + 1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if ids.isEmpty { fail("--ids is empty") }
        return ids
    }
}

extension AppState {
    func headlessStartIfRequested() {
        guard Headless.active else { return }
        Headless.applyLang()
        if Headless.isScan {
            Task { await headlessScan() }
        } else {
            let ids = Headless.parseIds()
            let execute = CommandLine.arguments.contains("--execute")
            Task { await headlessClean(ids: ids, execute: execute) }
        }
    }

    func headlessScan() async {
        Headless.stderr("scanning…")
        await doScan()
        await refreshDisk()
        let d = disk
        let iso = ISO8601DateFormatter().string(from: lastScan ?? Date())
        let itemsJ: [[String: Any]] = items.map { it in
            ["id": it.id, "name": Headless.loc(it.name), "tier": Headless.tierName(it.tier),
             "group": it.group as Any? ?? NSNull(), "kind": it.kind as Any? ?? NSNull(),
             "sizeKB": Headless.kb(it.sizeKB), "locked": it.isLocked,
             "lockedReason": Headless.locOrNull(it.lockedReason),
             "note": Headless.locOrNull(it.note),
             "tags": it.tags.map { Headless.loc($0) },
             "pinnedBy": it.pinnedBy, "paths": it.displayPaths, "commands": it.commands]
        }
        let manualJ: [[String: Any]] = manual.map { m in
            ["id": m.id, "name": Headless.loc(m.name), "path": m.path, "reason": Headless.loc(m.reason),
             "command": m.command, "sizeKB": Headless.kb(m.sizeKB)]
        }
        let groupsJ: [[String: Any]] = groups.map { g in
            ["id": g.id, "title": Headless.loc(g.title), "warning": Headless.locOrNull(g.warning),
             "missing": g.missing.map { ["label": $0.label, "projects": $0.projects, "note": Headless.loc($0.note)] as [String: Any] }]
        }
        let locked = items.filter { $0.isLocked }.reduce(Int64(0)) { $0 + ($1.sizeKB ?? 0) }
        Headless.emit([
            "schemaVersion": 1, "scannedAt": iso,
            "disk": ["volume": Scanner.dataVolume, "totalKB": d?.totalKB ?? 0, "usedKB": d?.usedKB ?? 0, "freeKB": d?.freeKB ?? 0],
            "totals": ["itemCount": items.count, "reclaimableKB": totalReclaimableKB, "lockedKB": locked],
            "items": itemsJ, "manual": manualJ, "groups": groupsJ,
        ])
    }

    func headlessClean(ids: [String], execute: Bool) async {
        Headless.stderr("scanning…")
        await doScan()
        var skipped: [[String: String]] = []
        var chosen: [CleanItem] = []
        var seen = Set<String>()
        for id in ids {
            guard seen.insert(id).inserted else { continue }
            if let it = items.first(where: { $0.id == id }) {
                if it.isLocked { skipped.append(["id": id, "reason": "locked"]) } else { chosen.append(it) }
            } else if manual.contains(where: { $0.id == id }) {
                skipped.append(["id": id, "reason": "manual"])
            } else {
                skipped.append(["id": id, "reason": "unknown"])
            }
        }
        // Defence in depth: never pass a locked item to the cleaner.
        chosen = chosen.filter { !$0.isLocked }
        let before = await Scanner.diskUsage()
        var lines: [String] = []
        Cleaner.run(items: chosen, dryRun: !execute, log: { lines.append($0); Headless.stderr($0) })
        let after = execute ? await Scanner.diskUsage() : before
        let fb = before?.freeKB ?? 0, fa = after?.freeKB ?? 0
        Headless.emit([
            "schemaVersion": 1, "dryRun": !execute, "lang": Headless.langName, "requested": ids, "skipped": skipped,
            "processed": chosen.map { ["id": $0.id, "name": Headless.loc($0.name), "sizeKB": Headless.kb($0.sizeKB), "paths": $0.displayPaths] as [String: Any] },
            "disk": ["freeBeforeKB": fb, "freeAfterKB": fa, "reclaimedKB": execute ? fa - fb : 0],
            "log": lines,
        ])
    }
}
