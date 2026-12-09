import SwiftUI
import AppKit

enum AppSection: Hashable, CaseIterable {
    case overview, safe, rebuild, partial, versions, manual, report

    var title: String {
        switch self {
        case .overview: return "ภาพรวม"
        case .safe: return "ลบได้ทันที"
        case .rebuild: return "ต้อง build ใหม่"
        case .partial: return "เลือกเอง"
        case .versions: return "เวอร์ชัน"
        case .manual: return "ต้องทำเอง"
        case .report: return "รายงาน"
        }
    }
    var icon: String {
        switch self {
        case .overview: return "gauge.with.needle"
        case .safe: return "checkmark.circle"
        case .rebuild: return "arrow.triangle.2.circlepath"
        case .partial: return "slider.horizontal.3"
        case .versions: return "square.stack.3d.up"
        case .manual: return "exclamationmark.triangle.fill"
        case .report: return "doc.text"
        }
    }
    var tier: Tier? {
        switch self {
        case .safe: return .safe
        case .rebuild: return .rebuildable
        case .partial: return .partial
        default: return nil
        }
    }
    var blurb: String {
        switch self {
        case .safe: return "ลบแล้วไม่เสียอะไร ระบบสร้างใหม่เอง"
        case .rebuild: return "ลบได้ แต่ต้อง download หรือ build ใหม่ตอนใช้ครั้งหน้า"
        case .partial: return "ลบได้บางส่วน ดูรายการแล้วเลือกเอง"
        default: return ""
        }
    }
}

/// เก็บ NSWindow หลักไว้ เพื่อเปิดกลับได้แน่นอนหลังปิดหน้าต่าง
struct WindowAccessor: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async { if let w = v.window { onWindow(w) } }
        return v
    }
    func updateNSView(_ v: NSView, context: Context) {}
}

struct MainWindow: View {
    @EnvironmentObject var s: AppState

    var body: some View {
        NavigationSplitView {
            List(sections, id: \.self, selection: $s.section) { sec in
                HStack {
                    Label {
                        Text(sec.title)
                    } icon: {
                        Image(systemName: sec.icon)
                            .foregroundStyle(sec == .manual ? Palette.amber : Color.secondary)
                    }
                    Spacer()
                    if let b = badge(sec) { Text(b).font(.caption).monospacedDigit().foregroundStyle(.secondary) }
                }
                .tag(sec)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 240)
        } detail: {
            Group {
                switch s.section {
                case .overview: OverviewPane()
                case .versions: VersionsPane()
                case .manual: ManualPane()
                case .report: ReportPane()
                default: TierPane(section: s.section)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.regularMaterial)
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 22, height: 22)
            }
        }
        .frame(minWidth: 820, minHeight: 540)
        .background(WindowAccessor { s.mainWindow = $0 })
    }

    /// ไม่มี toolchain อยู่เลย (หลังสแกน) → ไม่โชว์แถว เวอร์ชัน (ไม่มีกลุ่มว่าง / placeholder)
    var sections: [AppSection] {
        AppSection.allCases.filter { $0 != .versions || !s.hasScanned || !s.groups.isEmpty || s.section == .versions }
    }

    func badge(_ sec: AppSection) -> String? {
        guard s.hasScanned else { return nil }
        if let t = sec.tier {
            return Fmt.size(s.items.filter { $0.tier == t && $0.group == nil && !$0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) })
        }
        if sec == .versions {
            guard !s.groups.isEmpty else { return nil }
            return Fmt.size(s.items.filter { $0.group != nil && !$0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) })
        }
        if sec == .manual { return Fmt.size(s.manual.reduce(0) { $0 + ($1.sizeKB ?? 0) }) }
        return nil
    }
}

// MARK: ภาพรวม

struct OverviewPane: View {
    @EnvironmentObject var s: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 32) {
            DiskColumn().frame(width: 190)
            VStack(alignment: .leading, spacing: 12) {
                switch s.phase {
                case .idle: idle
                case .scanning: scanning
                case .results: results
                }
            }
        }
        .padding(28)
    }

    var idle: some View {
        VStack(alignment: .leading, spacing: 14) {
            freeHero
            DiskBar(disk: s.disk, reclaimKB: 0, indeterminate: false)
            Text("กด สแกน เพื่อดูว่าลบอะไรได้บ้าง").foregroundStyle(.secondary)
            Button("สแกน") { s.scan() }.buttonStyle(PrimaryButtonStyle()).controlSize(.large)
            Spacer()
        }
    }

    var scanning: some View {
        VStack(alignment: .leading, spacing: 14) {
            freeHero
            DiskBar(disk: s.disk, reclaimKB: 0, indeterminate: true)
            HStack {
                Text("วัด \(s.currentPath)").font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 8)
                Button("ยกเลิก") { s.cancelScan() }.controlSize(.small)
            }
            Spacer()
        }
    }

    var freeHero: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("ว่าง").font(.title3).foregroundStyle(.secondary)
            Text(s.disk.map { Fmt.size($0.freeKB) } ?? "…")
                .font(.system(size: 34, weight: .medium, design: .rounded)).monospacedDigit()
        }
    }

    var results: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("คืนได้").font(.title3).foregroundStyle(.secondary)
                Text(Fmt.size(s.selectedKB))
                    .font(.system(size: 34, weight: .medium, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Palette.teal)
                    .animation(.easeOut(duration: 0.35), value: s.selectedKB)
                Spacer()
                Button("สแกนใหม่") { s.scan() }.controlSize(.small)
            }
            if s.offerableKB < 1024 * 1024 {
                Text("เครื่องค่อนข้างสะอาดแล้ว").font(.callout).foregroundStyle(.secondary)
            }
            if let d = s.disk {
                Text("ว่าง \(Fmt.size(d.freeKB)) · ใช้ \(Fmt.size(d.usedKB))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            Divider()
            ItemList(items: s.items)
            Divider()
            DeleteBar()
        }
    }
}

/// แท่งดิสก์จริง: บน→ล่าง = ว่าง / คืนได้ / ล็อกไว้ / ข้อมูลจริง สัดส่วนตรงตามขนาดจริง ไม่มี floor
/// band ที่บางกว่า 3pt วาดตามจริง แล้วใช้เส้นนำไปหา label
struct DiskColumn: View {
    @EnvironmentObject var s: AppState
    let colW: CGFloat = 44
    let minGap: CGFloat = 40

    struct Band { let label: String; let value: String; let kb: Int64; let kind: Int }  // 0 free 1 reclaim 2 locked 3 real

    var bands: [Band] {
        guard let d = s.disk else { return [] }
        let reclaim = s.phase == .results ? min(s.selectedKB, d.usedKB) : 0
        let locked = s.phase == .results ? min(s.items.filter { $0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) }, d.usedKB - reclaim) : 0
        let real = max(d.usedKB - reclaim - locked, 0)
        var b = [Band(label: "ว่าง", value: Fmt.size(d.freeKB), kb: d.freeKB, kind: 0)]
        if s.phase == .results {
            b.append(Band(label: "คืนได้", value: Fmt.size(reclaim), kb: reclaim, kind: 1))
            b.append(Band(label: "ล็อกไว้", value: Fmt.size(locked), kb: locked, kind: 2))
        }
        b.append(Band(label: s.phase == .results ? "ข้อมูลจริง" : "ใช้อยู่", value: Fmt.size(real), kb: real, kind: 3))
        return b
    }

    var body: some View {
        GeometryReader { geo in
            let H = geo.size.height
            let list = bands
            let total = Double(max(list.reduce(Int64(0)) { $0 + $1.kb }, 1))
            let hs = list.map { H * CGFloat(Double($0.kb) / total) }
            let centers: [CGFloat] = {
                var y: CGFloat = 0
                return hs.map { h in defer { y += h }; return y + h / 2 }
            }()
            let labelY: [CGFloat] = {
                var ys = centers
                for i in ys.indices {
                    ys[i] = max(ys[i], i == 0 ? 12 : ys[i - 1] + minGap)
                }
                if let last = ys.last, last > H - 12 {
                    let shift = last - (H - 12)
                    for i in ys.indices { ys[i] -= shift }
                    for i in ys.indices.reversed() where i + 1 < ys.count { ys[i] = min(ys[i], ys[i + 1] - minGap) }
                }
                return ys
            }()
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.offset) { (i, b) in
                        band(b.kind).frame(height: hs[i])
                    }
                }
                .frame(width: colW, height: H)
                .overlay(Rectangle().strokeBorder(Palette.slate.opacity(0.5), lineWidth: 0.5))
                .animation(.easeOut(duration: 0.35), value: s.selectedKB)
                ForEach(Array(list.enumerated()), id: \.offset) { (i, b) in
                    let tint: Color = b.kind == 1 ? Palette.teal : Color.secondary
                    Path { p in
                        p.move(to: CGPoint(x: colW, y: centers[i]))
                        p.addLine(to: CGPoint(x: colW + 10, y: centers[i]))
                        p.addLine(to: CGPoint(x: colW + 18, y: labelY[i]))
                    }.stroke(tint, lineWidth: 0.75)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(b.label).font(.caption).foregroundStyle(.secondary)
                        Text(b.value).font(.callout.weight(.medium)).monospacedDigit()
                            .foregroundStyle(b.kind == 1 ? Palette.teal : Color.primary)
                    }
                    .offset(x: colW + 22, y: labelY[i] - 16)
                }
            }
        }
    }

    @ViewBuilder func band(_ kind: Int) -> some View {
        switch kind {
        case 0: Rectangle().fill(Color.clear)
        case 1: Rectangle().fill(Palette.teal)
        case 2: Hatch(color: Palette.slate)
        default: Rectangle().fill(Palette.slate)
        }
    }
}

/// รายการ: ที่ลบได้ก่อน แล้วตามด้วยแถวเดียวที่พับไว้สำหรับรายการที่ล็อก
struct ItemList: View {
    let items: [CleanItem]
    var body: some View {
        if items.isEmpty {
            Text("ไม่พบอะไรให้ลบ").font(.caption).foregroundStyle(.secondary)
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(items.filter { !$0.isLocked }) { ItemRow(item: $0) }
                    let locked = items.filter { $0.isLocked }
                    if !locked.isEmpty { LockedGroup(items: locked).padding(.top, 6) }
                }
            }
        }
    }
}

struct LockedGroup: View {
    @EnvironmentObject var s: AppState
    let items: [CleanItem]
    var title: String? = nil
    @State private var open = false

    func who(_ it: CleanItem) -> String {
        var parts: [String] = []
        if it.pinnedBy.isEmpty {
            parts.append(it.lockedReason ?? "")
        } else {
            let names = it.pinnedBy.map { ($0 as NSString).lastPathComponent }
            parts.append("ใช้โดย " + names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " และอีก \(names.count - 3)" : ""))
            parts += it.lockExtra
        }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { open.toggle() } label: {
                HStack {
                    Image(systemName: "lock").font(.caption)
                    Text(title ?? "\(items.count) รายการที่ล็อกไว้ (pin / active / ใหม่สุด)")
                    Spacer()
                    Text(Fmt.size(items.reduce(0) { $0 + ($1.sizeKB ?? 0) })).monospacedDigit()
                    Image(systemName: open ? "chevron.up" : "chevron.down").font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
            if open {
                ForEach(items) { it in
                    VStack(alignment: .leading, spacing: 1) {
                        HStack {
                            Text(it.name).lineLimit(1)
                            TagList(tags: it.tags)
                            Spacer(minLength: 8)
                            Text(Fmt.size(it.sizeKB ?? 0)).monospacedDigit().foregroundStyle(.secondary)
                        }
                        Text(who(it)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    .padding(.horizontal, 6)
                    .help(it.pinnedBy.map(abbreviate).joined(separator: "\n"))
                }
            }
        }
        .onAppear { open = s.expandLocked }
        .onChange(of: s.expandLocked) { v in open = v }
    }
}

struct TagList: View {
    let tags: [String]
    var body: some View {
        ForEach(tags, id: \.self) { t in
            Text(t).font(.caption2).foregroundStyle(t == "Need setup" ? Palette.amber : Color.secondary)
                .padding(.horizontal, 5).padding(.vertical, 1)
                .overlay(RoundedRectangle(cornerRadius: 4).stroke((t == "Need setup" ? Palette.amber : Color.secondary).opacity(0.6), lineWidth: 0.5))
        }
    }
}

struct DeleteBar: View {
    @EnvironmentObject var s: AppState
    /// ยอดที่เลือกอยู่ในหน้าปัจจุบัน (ปุ่มลบลบ "ทุกหน้าที่เลือกไว้" ไม่ใช่เฉพาะหน้านี้)
    var scopeKB: Int64 {
        let sec = s.section
        return s.selectedItems.filter { it in
            if sec == .versions { return it.group != nil }
            if let t = sec.tier { return it.tier == t && it.group == nil }
            return true
        }.reduce(0) { $0 + ($1.sizeKB ?? 0) }
    }
    var body: some View {
        let wider = scopeKB != s.selectedKB
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Toggle("Dry run", isOn: $s.dryRun).toggleStyle(.switch).controlSize(.small)
                Spacer()
                if wider {
                    Text("หน้านี้ \(Fmt.size(scopeKB)) · รวมทุกหน้าที่เลือก \(Fmt.size(s.selectedKB))")
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Button(s.busy ? "กำลังลบ …" : (wider ? "ลบที่เลือกทั้งหมด \(Fmt.size(s.selectedKB))" : "ลบ \(Fmt.size(s.selectedKB))")) { s.confirmAndDelete() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(s.selectedItems.isEmpty || s.busy)
            }
            if !s.resultLine.isEmpty {
                Text(s.resultLine).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: ส่วนระดับ tier

struct TierPane: View {
    @EnvironmentObject var s: AppState
    let section: AppSection

    var items: [CleanItem] { s.items.filter { $0.tier == section.tier && $0.group == nil } }
    var kb: Int64 { items.filter { !$0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(section.title).font(.title2.weight(.medium))
            Text(section.blurb).font(.caption).foregroundStyle(.secondary)
            if !s.hasScanned {
                ScanPrompt()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("คืนได้").foregroundStyle(.secondary)
                    Text(Fmt.size(kb)).font(.system(.title3, design: .rounded).weight(.medium))
                        .monospacedDigit().foregroundStyle(Palette.teal)
                }
                Divider()
                ItemList(items: items)
                Divider()
                DeleteBar()
            }
        }
        .padding(28)
    }
}

struct ScanPrompt: View {
    @EnvironmentObject var s: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(s.scanning ? "วัด \(s.currentPath)" : "กด สแกน เพื่อดูว่าลบอะไรได้บ้าง")
                .foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            if s.scanning {
                Button("ยกเลิก") { s.cancelScan() }
            } else {
                Button("สแกน") { s.scan() }.buttonStyle(PrimaryButtonStyle()).controlSize(.large)
            }
            Spacer()
        }
        .padding(.top, 8)
    }
}

// MARK: เวอร์ชัน (fvm / nvm / Android SDK / Go)

struct VersionsPane: View {
    @EnvironmentObject var s: AppState
    var kb: Int64 { s.items.filter { $0.group != nil && !$0.isLocked }.reduce(0) { $0 + ($1.sizeKB ?? 0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("เวอร์ชัน").font(.title2.weight(.medium))
            if !s.hasScanned {
                ScanPrompt()
            } else if s.groups.isEmpty {
                Text("ไม่พบ fvm / nvm / Android SDK / Go ในเครื่องนี้").font(.callout).foregroundStyle(.secondary)
                Spacer()
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("คืนได้").foregroundStyle(.secondary)
                    Text(Fmt.size(kb)).font(.system(.title3, design: .rounded).weight(.medium))
                        .monospacedDigit().foregroundStyle(Palette.teal)
                }
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 22) {
                            ForEach(s.groups) { VersionGroupView(group: $0).id($0.id) }
                        }
                        .padding(.trailing, 4)
                    }
                    .onChange(of: s.scrollTarget) { t in
                        if let t { withAnimation { proxy.scrollTo(t, anchor: .top) } }
                    }
                }
                Divider()
                DeleteBar()
            }
        }
        .padding(28)
    }
}

struct VersionGroupView: View {
    @EnvironmentObject var s: AppState
    let group: VersionGroup
    @State private var showMissing = false

    var all: [CleanItem] { s.items.filter { $0.group == group.id } }
    func ordered(_ xs: [CleanItem]) -> [CleanItem] {
        func ki(_ i: CleanItem) -> Int { group.kinds.firstIndex(where: { $0.id == i.kind }) ?? 99 }
        return xs.sorted { a, b in
            if ki(a) != ki(b) { return ki(a) < ki(b) }
            return a.vkey != b.vkey ? Scanner.lessThan(b.vkey, a.vkey) : a.name < b.name
        }
    }
    var helpText: String {
        (["แสดงและลบเท่านั้น ไม่มีปุ่มสลับเวอร์ชัน — ตัวจัดการเวอร์ชันทำงานผ่าน PATH ใน shell profile ปุ่มใน GUI จะไม่เห็นผลหรือทำให้ terminal ไม่ตรงกัน"]
         + group.notes).joined(separator: "\n")
    }
    var offerable: [CleanItem] { all.filter { !$0.isLocked } }
    var locked: [CleanItem] { ordered(all.filter { $0.isLocked }) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: group.icon).foregroundStyle(.secondary)
                Text(group.title).font(.headline)
                Image(systemName: "info.circle").font(.caption).foregroundStyle(.secondary)
                Spacer()
                let off = offerable.reduce(Int64(0)) { $0 + ($1.sizeKB ?? 0) }
                Text("ลบได้ \(off == 0 ? "0" : Fmt.size(off)) · ติดตั้ง \(Fmt.size(all.reduce(0) { $0 + ($1.sizeKB ?? 0) }))")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
            .help(helpText)
            if let w = group.warning {
                Text(w).font(.caption).foregroundStyle(Palette.amber).help(group.warningHelp)
            }
            ForEach(group.kinds, id: \.id) { k in
                let rows = ordered(offerable.filter { $0.kind == k.id })
                if !rows.isEmpty {
                    if group.kinds.count > 1 {
                        Text(k.title).font(.caption.weight(.medium)).foregroundStyle(.secondary).padding(.top, 4).padding(.horizontal, 6)
                    }
                    ForEach(rows) { ItemRow(item: $0) }
                }
            }
            if !locked.isEmpty { LockedGroup(items: locked).padding(.top, 2) }
            if !group.missing.isEmpty {
                Button { showMissing.toggle() } label: {
                    HStack {
                        Image(systemName: "questionmark.circle").font(.caption)
                        Text("\(group.missing.count) \(group.missingTitle)")
                        Spacer()
                        Image(systemName: showMissing ? "chevron.up" : "chevron.down").font(.caption)
                    }
                    .foregroundStyle(.secondary).padding(.horizontal, 6).contentShape(Rectangle())
                }.buttonStyle(.plain)
                if showMissing {
                    ForEach(group.missing) { m in
                        VStack(alignment: .leading, spacing: 1) {
                            HStack {
                                Text(m.label).lineLimit(1)
                                Spacer(minLength: 8)
                                Text("\(m.projects.count) โปรเจกต์").font(.caption).foregroundStyle(.secondary)
                            }
                            let names = m.projects.map { ($0 as NSString).lastPathComponent }
                            Text("ใช้โดย " + names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " และอีก \(names.count - 3)" : "")
                                 + (m.note.isEmpty ? "" : " · " + m.note))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        .padding(.horizontal, 6)
                        .help(m.projects.map(abbreviate).joined(separator: "\n"))
                    }
                }
            }
        }
    }
}

// MARK: ต้องทำเอง

struct ManualPane: View {
    @EnvironmentObject var s: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                Text("ต้องทำเอง").font(.title2.weight(.medium))
            }.foregroundStyle(Palette.amber)
            Text("แอปไม่ลบให้ ปุ่มคัดลอกให้คำสั่งไปรันเองหลังเช็กแล้ว").font(.caption).foregroundStyle(.secondary)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { ForEach(s.manual) { ManualRow(item: $0) } }
            }
        }
        .padding(28)
    }
}

// MARK: รายงาน

struct ReportPane: View {
    @EnvironmentObject var s: AppState
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("รายงาน").font(.title2.weight(.medium))
                Spacer()
                Button(s.reportRunning ? "กำลังรัน …" : "รัน report") { s.runReport() }
                    .buttonStyle(PrimaryButtonStyle()).disabled(s.reportRunning)
            }
            Divider()
            if s.reportText.isEmpty && !s.reportRunning {
                Text("กด รัน report เพื่อดูภาพรวมดิสก์แบบละเอียด").foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    Text(s.reportText).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(28)
    }
}
