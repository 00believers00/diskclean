import SwiftUI

enum Palette {
    static let teal = Color(red: 0x17 / 255, green: 0xA3 / 255, blue: 0x98 / 255)   // #17A398 — พื้นที่ที่คืนได้
    static let slate = Color(red: 0x5B / 255, green: 0x6B / 255, blue: 0x73 / 255)  // #5B6B73 — พื้นที่ที่ไม่ได้คืน
    static let amber = Color(red: 0xD9 / 255, green: 0x90 / 255, blue: 0x0A / 255)  // #D9900A — ต้องทำเอง เท่านั้น
}

/// แผงเล็กใน menu bar — ตัวช่วย: พื้นที่ว่าง, คืนได้, สแกนเร็ว, เปิดหน้าต่างหลัก
struct CompactPanel: View {
    @ObservedObject private var i18n = I18n.shared
    @EnvironmentObject var s: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L("Free", "ว่าง")).font(.body).foregroundStyle(.secondary)
                Text(s.disk.map { Fmt.size($0.freeKB) } ?? "…")
                    .font(.system(size: 34, weight: .medium, design: .rounded)).monospacedDigit()
            }
            DiskBar(disk: s.disk, reclaimKB: s.phase == .results ? s.selectedKB : 0, indeterminate: s.phase == .scanning)
            switch s.phase {
            case .idle:
                Text(L("Not scanned yet", "ยังไม่เคยสแกน")).font(.caption).foregroundStyle(.secondary)
            case .scanning:
                Text(L("Measuring \(s.currentPath)", "วัด \(s.currentPath)")).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            case .results:
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(L("Reclaimable", "คืนได้")).font(.body).foregroundStyle(.secondary)
                    Text(Fmt.size(s.selectedKB)).font(.system(.title3, design: .rounded).weight(.medium))
                        .monospacedDigit().foregroundStyle(Palette.teal)
                }
                if let d = s.lastScan {
                    let f = RelativeDateTimeFormatter()
                    let _ = (f.locale = Locale(identifier: L("en_US", "th_TH")), f.unitsStyle = .short)
                    Text(L("Scanned ", "สแกนเมื่อ ") + f.localizedString(for: d, relativeTo: Date()))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if s.phase == .scanning {
                Button(L("Cancel", "ยกเลิก")) { s.cancelScan() }.frame(maxWidth: .infinity)
            } else {
                Button(s.phase == .idle ? L("Scan", "สแกน") : L("Scan again", "สแกนใหม่")) { s.scan() }
                    .buttonStyle(PrimaryButtonStyle(wide: true)).frame(maxWidth: .infinity)
            }
            Divider()
            HStack {
                Button(L("Open window", "เปิดหน้าต่าง")) { s.reopenMainWindow(fallback: { openWindow(id: "main") }) }
                    .buttonStyle(.plain)
                Spacer()
                Button(L("Quit", "ออก")) { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
            .font(.caption)
        }
        .padding(16)
        .frame(width: 280)
        .background(.regularMaterial)
        .onAppear { s.openWindowFallback = { openWindow(id: "main") } }
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var wide = false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium)).monospacedDigit()
            .foregroundStyle(.white)
            .frame(maxWidth: wide ? .infinity : nil)
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(Palette.teal.opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.35),
                        in: RoundedRectangle(cornerRadius: 7))
    }
}

/// แถบเดียว: ใช้ (ทึบ) / คืนได้ (ลายเฉียงสี teal) / ว่าง (ว่าง)
struct DiskBar: View {
    let disk: DiskUsage?
    let reclaimKB: Int64
    let indeterminate: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let total = Double(max(disk?.totalKB ?? 1, 1))
            let used = Double(disk?.usedKB ?? 0)
            let reclaim = min(Double(reclaimKB), used)
            let solidW = w * (used - reclaim) / total
            let hatchW = w * reclaim / total
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(Color.primary.opacity(0.07))
                HStack(spacing: 0) {
                    Rectangle().fill(Color.primary.opacity(0.35)).frame(width: solidW)
                    Hatch().frame(width: hatchW)
                }
                .animation(.easeOut(duration: 0.35), value: reclaimKB)
                if indeterminate {
                    TimelineView(.animation) { tl in
                        let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        Rectangle().fill(Palette.teal.opacity(0.85))
                            .frame(width: w * 0.25)
                            .offset(x: (w * 1.25) * t - w * 0.25)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .frame(height: 10)
    }
}

struct Hatch: View {
    var color: Color = Palette.teal
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(color.opacity(0.18)))
            var p = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                p.move(to: CGPoint(x: x, y: size.height))
                p.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 4
            }
            ctx.stroke(p, with: .color(color), lineWidth: 1.2)
        }
    }
}

struct ItemRow: View {
    @ObservedObject private var i18n = I18n.shared
    @EnvironmentObject var s: AppState
    let item: CleanItem

    var tip: String {
        var t = item.displayPaths.map(abbreviate).joined(separator: "\n")
        if let r = item.lockedReason { t += "\n🔒 " + r.s } else if let n = item.note { t += "\n" + n.s }
        if !item.tags.isEmpty, item.lockedReason == nil, let n = item.note, !t.contains(n.s) { t += "\n" + n.s }
        return t
    }

    var body: some View {
        HStack(spacing: 8) {
            if item.isLocked {
                Image(systemName: "lock").font(.caption).foregroundStyle(.secondary).frame(width: 16)
            } else {
                Toggle("", isOn: Binding(
                    get: { s.selected.contains(item.id) },
                    set: { on in if on { s.selected.insert(item.id) } else { s.selected.remove(item.id) } }
                ))
                .toggleStyle(.checkbox).labelsHidden().disabled(s.busy)
            }
            Text(item.name.s).lineLimit(1).truncationMode(.tail)
            TagList(tags: item.tags)
            Spacer(minLength: 8)
            if let kb = item.sizeKB { Text(Fmt.size(kb)).monospacedDigit().foregroundStyle(item.isLocked ? .secondary : .primary) }
        }
        .frame(height: 26)
        .padding(.horizontal, 6)
        .background(s.highlighted == item.id ? Color.primary.opacity(0.09) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 5))
        .contentShape(Rectangle())
        .onTapGesture { s.highlighted = (s.highlighted == item.id ? nil : item.id) }
        .opacity(item.isLocked ? 0.55 : 1)
        .help(tip)
    }
}

struct ManualRow: View {
    @ObservedObject private var i18n = I18n.shared
    @EnvironmentObject var s: AppState
    let item: ManualItem

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                HStack {
                    Text(item.name.s)
                    Spacer(minLength: 8)
                    if let kb = item.sizeKB { Text(Fmt.size(kb)).monospacedDigit().foregroundStyle(.secondary) }
                }
                Text(item.short.s).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Button { s.copy(item.command) } label: { Image(systemName: "doc.on.doc") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help(L("Copy command", "คัดลอกคำสั่ง") + "\n" + item.command)
        }
        .help(abbreviate(item.path) + "\n" + item.reason.s)
    }
}

func abbreviate(_ p: String) -> String {
    p.hasPrefix(NSHomeDirectory()) ? "~" + p.dropFirst(NSHomeDirectory().count) : p
}
