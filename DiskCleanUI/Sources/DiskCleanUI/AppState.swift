import SwiftUI
import AppKit

@MainActor
final class AppState: ObservableObject {
    enum Pane: String { case log = "Log", report = "Report" }

    @Published var items: [CleanItem] = []
    @Published var manual: [ManualItem] = Scanner.manualItems()
    @Published var selected: Set<String> = []
    @Published var dryRun = true
    @Published var scanning = false
    @Published var busy = false
    @Published var progressText = ""
    @Published var progressDone = 0
    @Published var progressTotal = 0
    @Published var logLines: [String] = [L("Ready — press Scan to measure sizes (Dry run is on, nothing will be deleted)", "พร้อมแล้ว — กด สแกน เพื่อวัดขนาด (Dry run เปิดอยู่ จะไม่ลบอะไรจริง)")]
    @Published var disk: DiskUsage?
    @Published var pane: Pane = .log
    @Published var reportText = ""
    @Published var reportRunning = false
    @Published var discovery = Discovery()
    @Published var groups: [VersionGroup] = []
    @Published var expandLocked = false
    @Published var scrollTarget: String?
    @Published var hasScanned = false
    @Published var currentPath = ""
    @Published var resultLine = ""
    var scanTask: Task<Void, Never>?
    @Published var section: AppSection = .overview
    @Published var highlighted: String?
    @Published var lastScan: Date?
    var mainWindow: NSWindow?
    var openWindowFallback: (() -> Void)?

    enum Phase { case idle, scanning, results }
    var phase: Phase { scanning ? .scanning : (hasScanned ? .results : .idle) }
    /// สิ่งที่แอปเสนอให้ลบได้จริง (ไม่รวมล็อก และไม่รวม "เลือกเอง")
    var offerableKB: Int64 { items.filter { !$0.isLocked && $0.tier != .partial }.reduce(0) { $0 + ($1.sizeKB ?? 0) } }
    var totalReclaimableKB: Int64 { items.filter { !$0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) } }

    var menuTitle: String { disk.map { Fmt.gShort($0.freeKB) } ?? "…" }

    var selectedItems: [CleanItem] { items.filter { selected.contains($0.id) && !$0.isLocked } }
    var selectedKB: Int64 { selectedItems.reduce(0) { $0 + ($1.sizeKB ?? 0) } }

    init() {
        Task { await refreshDisk() }
        if !Headless.active { DispatchQueue.main.async { [weak self] in self?.setupLifecycle() } }
        headlessStartIfRequested()
        if let i = CommandLine.arguments.firstIndex(of: "--lifecycle-test"), i + 1 < CommandLine.arguments.count {
            let f = CommandLine.arguments[i + 1]
            Task { await lifecycleTest(f) }
        }
        if let i = CommandLine.arguments.firstIndex(of: "--snapshot"), i + 1 < CommandLine.arguments.count {
            let dir = CommandLine.arguments[i + 1]
            Task { await snapshotRun(dir) }
        }
        if CommandLine.arguments.contains("--selftest") {
            Task { await selfTest() }
        }
    }

    func log(_ s: String) { logLines.append(s); if logLines.count > 2000 { logLines.removeFirst(500) } }

    func refreshDisk() async { if let d = await Scanner.diskUsage() { disk = d } }

    // MARK: scan

    func scan() {
        guard !scanning, !busy else { return }
        resultLine = ""
        scanTask = Task { await doScan() }
    }

    func cancelScan() { scanTask?.cancel() }

    func doScan() async {
        scanning = true
        defer { scanning = false }
        progressText = L("Finding projects and pins in ~/Documents …", "ค้นหาโปรเจกต์ / pin ใน ~/Documents …")
        currentPath = "~/Documents"
        let wasCancelled = { Task.isCancelled }
        progressDone = 0; progressTotal = 0
        log(L("— Scan —", "— สแกน —"))
        let d = await Scanner.discover()
        if wasCancelled() { cancelCleanup(); return }
        discovery = d
        log(L("NDK pins: \(d.ndkPins.count) versions from \(d.ndkPinProjects) projects | flutter.ndkVersion: \(d.flutterNdkProjects) files | fvm pins: \(d.fvmPins.count) versions from \(d.fvmPinFiles) files", "NDK pin: \(d.ndkPins.count) เวอร์ชัน จาก \(d.ndkPinProjects) โปรเจกต์ | flutter.ndkVersion: \(d.flutterNdkProjects) ไฟล์ | fvm pin: \(d.fvmPins.count) เวอร์ชัน จาก \(d.fvmPinFiles) ไฟล์"))
        log(L("Node pins: \(d.tc.nodePins.count) from \(d.tc.nodeFiles) files | go.mod: \(d.tc.goModFiles) files | Android refs: compileSdk/targetSdk \(d.tc.compileSdk.count) values, buildTools \(d.tc.buildTools.count), cmake \(d.tc.cmake.count)", "Node pin: \(d.tc.nodePins.count) จาก \(d.tc.nodeFiles) ไฟล์ | go.mod: \(d.tc.goModFiles) ไฟล์ | Android refs: compileSdk/targetSdk \(d.tc.compileSdk.count) ค่า, buildTools \(d.tc.buildTools.count), cmake \(d.tc.cmake.count)"))
        var list = Scanner.buildItems(d)
        groups = Toolchains.buildGroups(d, items: list)
        items = list
        selected = []
        progressTotal = list.count
        progressText = L("Measuring sizes with du -sk …", "วัดขนาดด้วย du -sk …")

        var pending = Array(list.enumerated())
        await withTaskGroup(of: (Int, Int64).self) { group in
            func addNext() {
                guard !pending.isEmpty else { return }
                let (i, it) = pending.removeFirst()
                group.addTask { (i, await Scanner.duKB(it.measure)) }
            }
            for _ in 0..<3 { addNext() }
            currentPath = pending.first?.element.measure.first.map { abbreviate($0.path) } ?? ""
            while let (i, kb) = await group.next() {
                list[i].sizeKB = kb
                items = list
                progressDone += 1
                progressText = L("Measuring \(progressDone)/\(progressTotal) …", "วัดขนาด \(progressDone)/\(progressTotal) …")
                if !Task.isCancelled { addNext() }
                currentPath = pending.first?.element.measure.first.map { abbreviate($0.path) } ?? currentPath
            }
        }
        if wasCancelled() { cancelCleanup(); return }
        // เรียง: tier → ติ๊กได้ก่อน locked → ใหญ่ก่อน
        list.sort {
            if $0.tier != $1.tier { return $0.tier < $1.tier }
            if $0.isLocked != $1.isLocked { return !$0.isLocked }
            return ($0.sizeKB ?? 0) > ($1.sizeKB ?? 0)
        }
        items = list
        // เลือกล่วงหน้าเฉพาะ 🔴/🟡 ที่ไม่ล็อก — ยังมี dialog ยืนยันก่อนลบเสมอ
        selected = Set(list.filter { !$0.isLocked && $0.preselect && $0.tier != .partial && ($0.sizeKB ?? 0) > 0 }.map { $0.id })

        // ขนาดของรายการ ⚠️ (อ่านอย่างเดียว)
        var m = manual
        for i in m.indices {
            if wasCancelled() { cancelCleanup(); return }
            currentPath = abbreviate(m[i].path)
            m[i].sizeKB = await Scanner.duKB([Target(path: m[i].path)])
        }
        manual = m
        hasScanned = true
        lastScan = Date()

        await refreshDisk()
        progressText = ""
        let total = items.filter { !$0.isLocked }.reduce(Int64(0)) { $0 + ($1.sizeKB ?? 0) }
        log(L("Scan done: \(items.count) items, ≈ \(Fmt.gb(total)) deletable (du — may double-count hardlinks) | free now \(disk.map { Fmt.size($0.freeKB) } ?? "?")", "สแกนเสร็จ: \(items.count) รายการ, ลบได้รวม ≈ \(Fmt.gb(total)) (du — อาจนับ hardlink ซ้ำ) | ว่างตอนนี้ \(disk.map { Fmt.size($0.freeKB) } ?? "?")"))
    }

    func cancelCleanup() {
        items = []; selected = []; hasScanned = false; progressText = ""; currentPath = ""
        log(L("Scan cancelled", "ยกเลิกสแกน"))
    }

    // MARK: delete

    func confirmAndDelete() {
        let sel = selectedItems
        guard !sel.isEmpty, !busy, !scanning else { return }
        var text = ""
        for it in sel {
            text += "\(it.name.s)  \(it.sizeKB.map(Fmt.size) ?? "?")\n"
            for t in it.targets { text += "    \(t.display)\n" }
            for c in it.commands { text += "    $ \(c.joined(separator: " "))\n" }
        }
        let alert = NSAlert()
        alert.messageText = dryRun
            ? L("Dry run: simulate deleting \(Fmt.gb(selectedKB)) (nothing is deleted)", "Dry run: จำลองลบ \(Fmt.gb(selectedKB)) (ไม่ลบจริง)")
            : L("Delete \(Fmt.gb(selectedKB)) — cannot be undone", "ลบ \(Fmt.gb(selectedKB)) — ย้อนกลับไม่ได้")
        alert.informativeText = L("Below is every path and command that will be used. du totals may double-count hardlinks; check df for the real figure.", "รายการด้านล่างคือทุก path / คำสั่งที่จะถูกใช้ (ยอด du อาจนับ hardlink ซ้ำ ยอดจริงดูจาก df)")
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 560, height: 300))
        tv.isEditable = false
        tv.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        tv.string = text
        let sv = NSScrollView(frame: NSRect(x: 0, y: 0, width: 560, height: 300))
        sv.hasVerticalScroller = true
        sv.documentView = tv
        alert.accessoryView = sv
        alert.addButton(withTitle: dryRun ? L("Simulate (Dry run)", "จำลอง (Dry run)") : L("Delete", "ลบเลย"))
        alert.addButton(withTitle: L("Cancel", "ยกเลิก"))
        alert.alertStyle = dryRun ? .informational : .critical
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { log(L("Cancelled", "ยกเลิก")); return }
        Task { await performDelete(sel, dryRun: dryRun) }
    }

    func performDelete(_ sel: [CleanItem], dryRun: Bool) async {
        busy = true
        defer { busy = false }
        let total = sel.reduce(Int64(0)) { $0 + ($1.sizeKB ?? 0) }
        let before = await Scanner.diskUsage()
        log(L("— \(dryRun ? "DRY RUN" : "Deleting") \(sel.count) items (du total \(Fmt.gb(sel.reduce(0) { $0 + ($1.sizeKB ?? 0) }))) —", "— \(dryRun ? "DRY RUN" : "ลบจริง") \(sel.count) รายการ (du รวม \(Fmt.gb(sel.reduce(0) { $0 + ($1.sizeKB ?? 0) }))) —"))
        let sink: (String) -> Void = { [weak self] s in DispatchQueue.main.async { self?.log(s) } }
        await Task.detached(priority: .utility) {
            Cleaner.run(items: sel, dryRun: dryRun, log: sink)
        }.value
        let after = await Scanner.diskUsage()
        if let b = before, let a = after {
            disk = a
            let delta = a.freeKB - b.freeKB
            log(L("df \(Scanner.dataVolume): free before \(Fmt.size(b.freeKB)) → after \(Fmt.size(a.freeKB)) = actually reclaimed \(Fmt.gb(delta))\(dryRun ? " (dry run — should not change)" : "")", "df \(Scanner.dataVolume): ว่างก่อน \(Fmt.size(b.freeKB)) → หลัง \(Fmt.size(a.freeKB)) = คืนจริง \(Fmt.gb(delta))\(dryRun ? " (dry run — ไม่ควรเปลี่ยน)" : "")"))
        }
        resultLine = dryRun ? L("Simulated deleting \(Fmt.size(total)) (Dry run — nothing deleted)", "จำลองลบ \(Fmt.size(total)) แล้ว (Dry run — ไม่ได้ลบจริง)") : L("Deleted \(Fmt.size(total))", "ลบแล้ว \(Fmt.size(total))")
        if !dryRun {
            selected = []
            let r = resultLine
            await doScan()
            resultLine = r
        }
    }

    // MARK: report

    func repoRoot() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        let bundle = Bundle.main.bundleURL
        candidates.append(bundle.deletingLastPathComponent().deletingLastPathComponent().path)
        if let f = Bundle.main.path(forResource: "repo_root", ofType: "txt"),
           let s = try? String(contentsOfFile: f, encoding: .utf8) {
            candidates.append(s.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return candidates.first { fm.fileExists(atPath: $0 + "/scripts/report/disk_report.py") }
    }

    func runReport() {
        guard !reportRunning else { return }
        guard let root = repoRoot() else {
            reportText = L("scripts/report/disk_report.py not found (could not locate the repo root)", "ไม่พบ scripts/report/disk_report.py (หา repo root ไม่เจอ)"); showReportWindow(); return
        }
        reportRunning = true; showReportWindow()
        reportText = L("Running python3 scripts/report/disk_report.py (can take several minutes) …", "กำลังรัน python3 scripts/report/disk_report.py (อาจใช้เวลาหลายนาที) …")
        Task {
            let r = await Shell.run("/usr/bin/env", ["python3", "scripts/report/disk_report.py"], cwd: root, env: [
                "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin",
                "PYTHONIOENCODING": "utf-8", "LC_ALL": "en_US.UTF-8",
            ])
            var out = r.out + (r.err.isEmpty ? "" : "\n[stderr]\n" + r.err)
            out = out.replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression)
            reportText = out + "\n(exit \(r.status))"
            reportRunning = false
        }
    }

    func showReportWindow() { section = .report; reopenMainWindow(fallback: nil) }

    // MARK: window lifecycle (Dock icon ตอนมีหน้าต่าง, menu bar อย่างเดียวตอนปิดหมด)

    func isRealWindow(_ w: NSWindow) -> Bool {
        w.styleMask.contains(.titled) && !(w is NSPanel) && w.canBecomeMain
    }
    var hasVisibleWindow: Bool { NSApp.windows.contains { isRealWindow($0) && $0.isVisible } }

    func setupLifecycle() {
        NSApp.setActivationPolicy(.regular)
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] n in
            guard let self, let w = n.object as? NSWindow, self.isRealWindow(w) else { return }
            DispatchQueue.main.async {
                if !self.hasVisibleWindow { NSApp.setActivationPolicy(.accessory) }
            }
        }
    }

    func reopenMainWindow(fallback: (() -> Void)?) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if let w = mainWindow {
            if w.isMiniaturized { w.deminiaturize(nil) }
            w.makeKeyAndOrderFront(nil)
        } else if let f = fallback ?? openWindowFallback {
            f()
            DispatchQueue.main.async { NSApp.activate(ignoringOtherApps: true) }
        }
    }

    func lifecycleTest(_ file: String) async {
        func rec(_ label: String) {
            let wins = NSApp.windows.filter { isRealWindow($0) }
            let line = "\(label): policy=\(NSApp.activationPolicy().rawValue) (0=regular 1=accessory) visibleWindows=\(wins.filter { $0.isVisible }.count) totalWindows=\(wins.count) statusItemProcessAlive=true\n"
            if let h = FileHandle(forWritingAtPath: file) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); h.closeFile() }
            else { try? line.write(toFile: file, atomically: true, encoding: .utf8) }
        }
        try? await Task.sleep(nanoseconds: 4_000_000_000)
        rec("1 launched")
        mainWindow?.close()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        rec("2 after close")
        try? await Task.sleep(nanoseconds: 6_000_000_000)   // ให้ตรวจจากข้างนอกได้ว่า process ยังอยู่
        reopenMainWindow(fallback: nil)
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        rec("3 after reopen")
        mainWindow?.close()
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        rec("4 closed again")
        reopenMainWindow(fallback: nil)
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        rec("5 reopened again")
        exit(0)
    }

    func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        log(L("Copied command: \(s.split(separator: "\n").first.map(String.init) ?? s)", "คัดลอกคำสั่งแล้ว: \(s.split(separator: "\n").first.map(String.init) ?? s)"))
    }

    // MARK: --selftest (อ่านอย่างเดียว ไม่ลบอะไร)

    func selfTest() async {
        await doScan()
        let d = discovery
        print("=== DiskClean selftest ===")
        print("df \(Scanner.dataVolume): free \(disk.map { Fmt.size($0.freeKB) } ?? "?") used \(disk.map { Fmt.size($0.usedKB) } ?? "?")")
        print("NDK pins: \(d.ndkPins.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" })  projects=\(d.ndkPinProjects)")
        print("flutter.ndkVersion files: \(d.flutterNdkProjects)")
        print("fvm pins: \(d.fvmPins.sorted { $0.key < $1.key }.map { "\($0.key)×\($0.value)" })  pin files=\(d.fvmPinFiles)")
        let t = d.tc
        print("node pins: \(t.nodePins.count) from \(t.nodeFiles) files (\(t.nodePins.filter { $0.source != "engines" }.count) .node-version/.nvmrc) | nvm default=\(t.nodeDefaultDebug)")
        print("go.mod files=\(t.goModFiles) directives=\(t.goDirectives.map { $0.version }.sorted()) go=\(t.goBin ?? "-") modcache=\(t.goModCache ?? "-") gocache=\(t.goBuildCache ?? "-") gopath=\(t.goPath ?? "-")")
        print("android: compileSdk/targetSdk=\(t.compileSdk.keys.sorted()) buildTools=\(t.buildTools.keys.sorted()) cmake=\(t.cmake.keys.sorted()) flutter=\(t.flutterName ?? "-") ndk=\(t.flutterNdk ?? "-") java=\(t.javaHome ?? "-") sdkmanager=\(Toolchains.sdkmanager() ?? "-") fvm=\(t.fvmBin ?? "-") needSetup=\(t.fvmNeedSetup.sorted())")
        for g in groups {
            print("GROUP \(g.id): warning=\(g.warning?.s ?? "-") missing=\(g.missing.map { $0.label })")
        }
        print("rust targets=\(d.rustTargets.count) flutter dirs=\(d.flutterDirs.count) node dirs=\(d.nodeDirs.count)")
        for it in items {
            print("\(it.tier) | \(it.group ?? "-")/\(it.kind ?? "-") | \(it.name.s) | \(it.sizeKB.map(Fmt.size) ?? "?") | \(it.lockedReason?.s ?? "selectable")\(it.pinnedBy.isEmpty ? "" : " [pins=\(it.pinnedBy.count)]")\(it.lockExtra.isEmpty ? "" : " +\(it.lockExtra.map { $0.s })")\(it.tags.isEmpty ? "" : " #\(it.tags.map { $0.s })")\(it.commands.isEmpty ? "" : " $ \(it.commands.map { $0.joined(separator: " ") })")")
        }
        if CommandLine.arguments.contains("--dry"), let _ = Optional(0) {
            print("--- Cleaner dry run (dryRun=true only) ---")
            let sel = items.filter { !$0.isLocked && ($0.group != nil || $0.id.hasPrefix("go")) }
            Cleaner.run(items: sel, dryRun: true, log: { print($0) })
        }
        for m in manual { print("MANUAL | \(m.name.s) | \(m.sizeKB.map(Fmt.size) ?? "?")") }
        if CommandLine.arguments.contains("--both-langs") {
            // Same stored items, resolved under each language: proves the strings are not frozen at scan time.
            for lang in Lang.allCases {
                I18n.shared.setTransient(lang)
                print("--- LANG \(lang.rawValue) (same scan results) ---")
                for it in items.prefix(12) { print("  \(it.name.s) | \(it.lockedReason?.s ?? it.note?.s ?? "-")") }
                for g in groups { print("  GROUP \(g.title.s) | \(g.warning?.s ?? "-") | missingTitle=\(g.missingTitle.s)") }
            }
        }
        fflush(stdout)
        exit(0)
    }

    // MARK: --snapshot <dir> (dev: วาด UI ลงหน้าต่างจริงแล้ว screencapture; อ่านอย่างเดียว ไม่ลบอะไร)

    func snapshotRun(_ dir: String) async {
        await refreshDisk()
        let me = self
        func make<V: View>(_ v: V, _ size: NSSize) -> (NSWindow, NSView) {
            let host = NSHostingView(rootView: v.environmentObject(me))
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.contentView = host
            w.setFrameTopLeftPoint(NSPoint(x: 120, y: 900))
            w.level = .floating
            return (w, host)
        }
        func shoot(_ w: NSWindow, _ host: NSView, _ name: String, fit: Bool) async {
            w.orderFrontRegardless()
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if fit { w.setContentSize(host.fittingSize); w.setFrameTopLeftPoint(NSPoint(x: 120, y: 900)) }
            try? await Task.sleep(nanoseconds: 700_000_000)
            _ = await Shell.run("/usr/sbin/screencapture", ["-x", "-o", "-l", "\(w.windowNumber)", "\(dir)/\(name).png"])
        }
        let (mw, mh) = make(MainWindow(), NSSize(width: 900, height: 600))
        let (pw, ph) = make(CompactPanel(), NSSize(width: 280, height: 220))
        let (vw, vh) = make(MainWindow(), NSSize(width: 960, height: 1100))
        mainWindow = nil
        scanTask = Task { await doScan() }
        try? await Task.sleep(nanoseconds: 2_500_000_000)
        section = .overview
        await shoot(mw, mh, "B-scanning-window-light", fit: false)
        await shoot(pw, ph, "B-scanning-panel-light", fit: true)
        while scanning || !hasScanned { try? await Task.sleep(nanoseconds: 500_000_000) }
        for mode in ["light", "dark"] {
            let ap = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua)
            mw.appearance = ap; pw.appearance = ap; vw.appearance = ap
            section = .overview
            highlighted = items.first { !$0.isLocked && $0.sizeKB ?? 0 > 0 }?.id
            await shoot(mw, mh, "window-overview-\(mode)", fit: false)
            highlighted = nil
            section = .rebuild
            await shoot(mw, mh, "window-tier-\(mode)", fit: false)
            section = .manual
            await shoot(mw, mh, "window-manual-\(mode)", fit: false)
            expandLocked = false
            section = .versions
            await shoot(vw, vh, "window-versions-\(mode)", fit: false)
            expandLocked = true
            await shoot(vw, vh, "window-versions-expanded-\(mode)", fit: false)
            scrollTarget = "go"
            try? await Task.sleep(nanoseconds: 800_000_000)
            await shoot(vw, vh, "window-versions-go-expanded-\(mode)", fit: false)
            scrollTarget = nil
            expandLocked = false
            await shoot(pw, ph, "panel-results-\(mode)", fit: true)
        }
        hasScanned = false; items = []
        section = .overview
        for mode in ["light", "dark"] {
            let ap = NSAppearance(named: mode == "dark" ? .darkAqua : .aqua)
            mw.appearance = ap; pw.appearance = ap
            await shoot(mw, mh, "window-idle-\(mode)", fit: false)
            await shoot(pw, ph, "panel-idle-\(mode)", fit: true)
        }
        exit(0)
    }
}
