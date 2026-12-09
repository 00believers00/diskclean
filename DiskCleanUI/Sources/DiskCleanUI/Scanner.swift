import Foundation

/// สแกน: หา pin, หาโฟลเดอร์ build, วัดขนาดจริงบนดิสก์ด้วย `du -sk` (ไม่ใช่ apparent size)
enum Scanner {
    static let home = NSHomeDirectory()
    static var docs: String { home + "/Documents" }
    static let dataVolume = "/System/Volumes/Data"   // ไม่ใช่ "/" (sealed system volume — ตัวเลขหลอก)

    static func exists(_ path: String) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: path)) != nil
    }

    // MARK: df

    static func diskUsage() async -> DiskUsage? {
        let r = await Shell.run("/bin/df", ["-k", dataVolume])
        let lines = r.out.split(separator: "\n")
        guard lines.count >= 2 else { return nil }
        let f = lines[1].split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard f.count >= 4, let total = Int64(f[1]), let used = Int64(f[2]), let avail = Int64(f[3]) else { return nil }
        return DiskUsage(totalKB: total, usedKB: used, freeKB: avail)
    }

    // MARK: du

    /// ขนาดรวม (KB, blocks จริงบนดิสก์) ของทุก target — แบ่ง batch กัน argument ยาวเกิน
    static func duKB(_ targets: [Target]) async -> Int64 {
        let paths = targets.map { $0.path }.filter { exists($0) }
        var total: Int64 = 0
        var i = 0
        while i < paths.count {
            let batch = Array(paths[i..<min(i + 150, paths.count)])
            i += 150
            let r = await Shell.run("/usr/bin/du", ["-sk"] + batch)
            for line in r.out.split(separator: "\n") {
                if let tab = line.firstIndex(of: "\t"), let kb = Int64(line[..<tab]) { total += kb }
            }
        }
        return total
    }

    // MARK: discovery

    static func discover() async -> Discovery {
        async let ndk = ndkPins()
        async let fl = flutterNdkProjects()
        async let fvm = fvmPins()
        async let rust = rustTargets()
        async let fdirs = flutterBuildDirs()
        async let ndirs = nodeBuildDirs()
        async let tcd = Toolchains.discover()
        var d = Discovery()
        let (pins, pinProjects, ndkMap) = await ndk
        d.ndkPins = pins; d.ndkPinProjects = pinProjects; d.ndkPinMap = ndkMap
        d.flutterNdkProjects = await fl
        let (fp, ff, fvmMap) = await fvm
        d.fvmPins = fp; d.fvmPinFiles = ff; d.fvmPinMap = fvmMap
        d.rustTargets = await rust
        d.flutterDirs = await fdirs
        d.nodeDirs = await ndirs
        d.tc = await tcd
        return d
    }

    static func firstVersion(in s: Substring) -> String? {
        var out = ""
        var started = false
        for ch in s {
            if ch.isASCII, ch.isNumber { started = true; out.append(ch) }
            else if started, ch == "." { out.append(ch) }
            else if started { break }
        }
        while out.hasSuffix(".") { out.removeLast() }
        return out.isEmpty ? nil : out
    }

    static func projectRoot(ofGradleFile file: String) -> String {
        if let r = file.range(of: "/android/", options: .backwards) { return String(file[..<r.lowerBound]) }
        return (file as NSString).deletingLastPathComponent
    }

    /// README: grep -rhoE 'ndkVersion[^0-9]*[0-9][0-9.]*' --include=build.gradle --include=build.gradle.kts ~/Documents
    static func ndkPins() async -> ([String: Int], Int, [String: [String]]) {
        let r = await Shell.run("/usr/bin/grep", [
            "-rHoE", "ndkVersion[^0-9]*[0-9][0-9.]*",
            "--include=build.gradle", "--include=build.gradle.kts", docs,
        ])
        var map: [String: Set<String>] = [:]
        var all = Set<String>()
        for line in r.out.split(separator: "\n") {
            guard let rng = line.range(of: ":ndkVersion") else { continue }
            let file = String(line[..<rng.lowerBound])
            guard let v = firstVersion(in: line[rng.upperBound...]) else { continue }
            let proj = projectRoot(ofGradleFile: file)
            map[v, default: []].insert(proj)
            all.insert(proj)
        }
        return (map.mapValues { $0.count }, all.count, map.mapValues { Array($0).sorted() })
    }

    /// README: grep -rl 'flutter.ndkVersion' ... | wc -l
    static func flutterNdkProjects() async -> Int {
        let r = await Shell.run("/usr/bin/grep", [
            "-rlF", "flutter.ndkVersion",
            "--include=build.gradle", "--include=build.gradle.kts", docs,
        ])
        return r.out.split(separator: "\n").count
    }

    /// อ่านทั้ง .fvmrc (key "flutter") และ fvm_config.json (key "flutterSdkVersion") — และเผื่อสองคีย์ในทั้งสองไฟล์
    static func fvmPins() async -> ([String: Int], Int, [String: [String]]) {
        let r = await Shell.run("/usr/bin/find", [
            docs, "(", "-name", ".fvmrc", "-o", "-name", "fvm_config.json", ")", "-type", "f",
        ])
        var map: [String: Set<String>] = [:]
        var files = 0
        for path in r.out.split(separator: "\n").map(String.init) {
            guard let data = FileManager.default.contents(atPath: path),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            var found = false
            var proj = (path as NSString).deletingLastPathComponent
            if proj.hasSuffix("/.fvm") { proj = String(proj.dropLast(5)) }
            for key in ["flutter", "flutterSdkVersion"] {
                if let v = obj[key] as? String, !v.isEmpty {
                    map[v, default: []].insert(proj)
                    found = true
                }
            }
            if found { files += 1 }
        }
        return (map.mapValues { $0.count }, files, map.mapValues { Array($0).sorted() })
    }

    /// README: find ~/Documents -name target -type d -maxdepth 6 และต้องมี Cargo.toml อยู่ข้าง ๆ
    static func rustTargets() async -> [String] {
        let r = await Shell.run("/usr/bin/find", [docs, "-maxdepth", "6", "-name", "target", "-type", "d", "-prune"])
        return r.out.split(separator: "\n").map(String.init).filter {
            exists(($0 as NSString).deletingLastPathComponent + "/Cargo.toml")
        }.sorted()
    }

    /// ตาม scripts/clean/clean_flutter.sh: โปรเจกต์ = โฟลเดอร์ที่มี pubspec.yaml (ข้าม build/.dart_tool/.git/node_modules/Pods)
    static func flutterBuildDirs() async -> [String] {
        let r = await Shell.run("/usr/bin/find", [
            docs, "(", "-name", "build", "-o", "-name", ".dart_tool", "-o", "-name", ".git",
            "-o", "-name", "node_modules", "-o", "-name", "Pods", ")", "-prune",
            "-o", "-name", "pubspec.yaml", "-print",
        ])
        let subs = ["build", ".dart_tool", "ios/Flutter/ephemeral", "linux/flutter/ephemeral",
                    "macos/Flutter/ephemeral", "windows/flutter/ephemeral",
                    "ios/.symlinks", "macos/.symlinks", "ios/Pods"]
        var out: [String] = []
        for p in Set(r.out.split(separator: "\n").map { ($0 as NSString).deletingLastPathComponent }).sorted() {
            for s in subs {
                let full = p + "/" + s
                var isDir: ObjCBool = false
                if FileManager.default.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue { out.append(full) }
            }
        }
        return out
    }

    /// node_modules และ .next ที่มี package.json อยู่ข้าง ๆ
    static func nodeBuildDirs() async -> [String] {
        let r = await Shell.run("/usr/bin/find", [
            docs, "(", "-name", "node_modules", "-o", "-name", ".next", ")", "-type", "d", "-prune", "-print",
        ])
        return r.out.split(separator: "\n").map(String.init).filter {
            exists(($0 as NSString).deletingLastPathComponent + "/package.json")
        }.sorted()
    }

    // MARK: items

    static func versionKey(_ s: String) -> [Int]? {
        let parts = s.split(separator: ".").map { Int($0) }
        if parts.isEmpty || parts.contains(where: { $0 == nil }) { return nil }
        return parts.map { $0! }
    }
    static func lessThan(_ a: [Int], _ b: [Int]) -> Bool {
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
            if x != y { return x < y }
        }
        return false
    }

    static func listDirs(_ path: String) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        return names.filter { n in
            var isDir: ObjCBool = false
            return !n.hasPrefix(".") && FileManager.default.fileExists(atPath: path + "/" + n, isDirectory: &isDir) && isDir.boolValue
        }.sorted()
    }

    static func buildItems(_ d: Discovery) -> [CleanItem] {
        var items: [CleanItem] = []
        func fixed(_ id: String, _ name: String, _ tier: Tier, _ path: String, contentsOnly: Bool = false, note: String? = nil) {
            guard exists(path) else { return }
            let t = Target(path: path, contentsOnly: contentsOnly)
            items.append(CleanItem(id: id, name: name, tier: tier, targets: [t], measure: [t], note: note))
        }
        let h = home
        // 🔴 ลบได้ทันที
        fixed("gradle", "Gradle cache", .safe, h + "/.gradle/caches")
        fixed("crash", "Crash reports", .safe, h + "/Library/Logs/DiagnosticReports", contentsOnly: true)
        fixed("cache", "~/.cache (cache รวมของ toolchain)", .safe, h + "/.cache")
        fixed("dartserver", "Dart analysis server", .safe, h + "/.dartServer")
        fixed("sonarlint", "SonarLint", .safe, h + "/.sonarlint")
        fixed("deriveddata", "Xcode DerivedData", .safe, h + "/Library/Developer/Xcode/DerivedData")
        fixed("wallpaper", "วิดีโอ wallpaper (aerial)", .safe, h + "/Library/Application Support/com.apple.wallpaper",
              note: "โหลดกลับมาเองเมื่อเลือกภาพพื้นหลังแบบ aerial อีกครั้ง")
        if !d.rustTargets.isEmpty {
            let ts = d.rustTargets.map { Target(path: $0) }
            items.append(CleanItem(id: "rust", name: "Rust target/ (\(ts.count) โปรเจกต์)", tier: .safe, targets: ts, measure: ts))
        }
        // 🟡 ลบได้ แต่ต้อง download/build ใหม่
        items += Toolchains.goCacheItems(d)
        items += Toolchains.buildItems(d)
        if exists("/Library/Developer/CoreSimulator"), exists("/usr/bin/xcrun") {
            let t = Target(path: "/Library/Developer/CoreSimulator")
            items.append(CleanItem(
                id: "simulator", name: "iOS Simulator (device + runtime)", tier: .rebuildable, targets: [],
                commands: [["/usr/bin/xcrun", "simctl", "delete", "unavailable"],
                           ["/usr/bin/xcrun", "simctl", "runtime", "delete", "all"]],
                measure: [t],
                note: "โหลด runtime กลับ ~8 GB ผ่าน Xcode → Settings → Components"))
        }
        fixed("avd", "Android AVD / emulator", .rebuildable, h + "/.android/avd")
        if exists("/opt/homebrew/bin/brew") {
            let t = Target(path: h + "/Library/Caches/Homebrew")
            items.append(CleanItem(id: "brew", name: "Homebrew cleanup --prune=all", tier: .rebuildable, targets: [],
                                   commands: [["/opt/homebrew/bin/brew", "cleanup", "--prune=all"]], measure: [t],
                                   note: "ขนาดที่โชว์คือ cache ของ brew — ไม่รวม uninstall (llvm ฯลฯ ต้องทำเอง)"))
        }
        fixed("pub", "pub cache", .rebuildable, h + "/.pub-cache")
        fixed("pods", "CocoaPods repos", .rebuildable, h + "/.cocoapods/repos", note: "`pod install` จะ clone กลับมาเอง")
        fixed("pnpm", "pnpm store", .rebuildable, h + "/Library/pnpm/store")
        fixed("npm", "npm cache", .rebuildable, h + "/.npm/_cacache")
        // 🔵 ลบได้บางส่วน
        fixed("chrome", "Google Chrome cache", .partial, h + "/Library/Caches/Google/Chrome",
              note: "history / password / bookmark ไม่ถูกแตะ")
        fixed("adobe", "Adobe cache", .partial, h + "/Library/Caches/Adobe")
        fixed("teams", "Microsoft Teams cache", .partial,
              h + "/Library/Containers/com.microsoft.teams2/Data/Library/Application Support/Microsoft Teams")
        if !d.flutterDirs.isEmpty {
            let ts = d.flutterDirs.map { Target(path: $0) }
            items.append(CleanItem(id: "flutterbuilds", name: "Flutter project builds", tier: .partial, targets: ts, measure: ts,
                                   note: "build, .dart_tool, ephemeral, .symlinks, ios/Pods ของทุกโปรเจกต์ใน ~/Documents"))
        }
        if !d.nodeDirs.isEmpty {
            let ts = d.nodeDirs.map { Target(path: $0) }
            items.append(CleanItem(id: "nodebuilds", name: "node_modules + .next", tier: .partial, targets: ts, measure: ts,
                                   note: "ต้อง npm/pnpm install ใหม่ตอนเปิดโปรเจกต์"))
        }
        return items
    }

    // MARK: manual (⚠️ ห้ามมีช่องติ๊ก)

    static func manualItems() -> [ManualItem] {
        baseManualItems() + Toolchains.manualItems()
    }

    static func baseManualItems() -> [ManualItem] {
        [
            ManualItem(id: "claude", name: "Claude app VM", path: home + "/Library/Application Support/Claude",
                       reason: "เป็น VM ของแอปที่กำลังรันอยู่ — ลบตอนเปิดอยู่ = แอปเจ๊ง ต้องปิดแอป Claude ก่อน แล้วค่อยลบ vm_bundles",
                       short: "ปิดแอป Claude ก่อน แล้วค่อยลบ vm_bundles",
                       command: "rm -rf ~/Library/Application\\ Support/Claude/vm_bundles   # ปิดแอป Claude ก่อน"),
            ManualItem(id: "docker", name: "Docker.raw",
                       path: home + "/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw",
                       reason: "ลบไฟล์นี้ = หายทั้ง image และ volume (volume อาจมี database จริง) — เป็น sparse file ขนาดบนกระดาษ 60 GB แต่จริง ~9.3 GB",
                       short: "ลบแล้ว image และ volume หายทั้งหมด",
                       command: "docker volume ls   # เช็กก่อน\ndocker system prune -a --volumes   # ยังเสีย volume นะ"),
            ManualItem(id: "dotnet", name: ".NET", path: "/usr/local/share/dotnet",
                       reason: "อยู่นอก home ต้องสิทธิ์ root",
                       short: "อยู่นอก home ต้องใช้สิทธิ์ root",
                       command: "sudo rm -rf /usr/local/share/dotnet"),
            ManualItem(id: "downloads", name: "Downloads", path: home + "/Downloads",
                       reason: "มีไฟล์งานจริงปน (เช่น firmware ECU .pat) ไม่ใช่มีแต่ installer — ดูแล้วเลือกเอง",
                       short: "มีไฟล์งานจริงปนอยู่ ดูแล้วเลือกเอง",
                       command: "ls -lhS ~/Downloads | head -30"),
        ]
    }

    /// path ที่ห้ามลบเด็ดขาด (รวมถึง path ที่เป็นพ่อแม่ของมัน)
    static var protectedPaths: [String] { manualItems().map { $0.path } }
}
