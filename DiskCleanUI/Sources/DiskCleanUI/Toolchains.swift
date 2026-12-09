import Foundation

// ส่วน "เวอร์ชัน": fvm / nvm / Android SDK / Go
// กติกา: แสดงรายการและลบเท่านั้น — ไม่มีปุ่มสลับเวอร์ชัน (ตัวจัดการเวอร์ชันทำงานผ่าน PATH ใน shell profile)
// ไม่เสนอ: เวอร์ชัน active/global, ใหม่สุดของแต่ละชนิด, หรือเวอร์ชันที่โปรเจกต์ pin ไว้

struct PinRef { var spec: String; var project: String; var source: String }
struct GoDirective { var version: String; var project: String; var isToolchain: Bool }

struct ToolchainDiscovery {
    var nodePins: [PinRef] = []
    var nodeFiles = 0
    var goDirectives: [GoDirective] = []
    var goModFiles = 0
    var compileSdk: [Int: [String]] = [:]        // API level -> โปรเจกต์ (compileSdk / targetSdk)
    var buildTools: [String: [String]] = [:]     // buildToolsVersion -> โปรเจกต์
    var cmake: [String: [String]] = [:]          // cmake version -> โปรเจกต์
    var flutterName: String?                     // Flutter ที่ active (ชื่อโฟลเดอร์เวอร์ชัน)
    var flutterNdk: String?                      // NDK ที่ flutter.ndkVersion ของมัน resolve เป็น
    var fvmBin: String?
    var fvmNeedSetup: Set<String> = []
    var nvmDefault: String?
    var javaHome: String?
    var goBin: String?
    var goModCache: String?
    var goBuildCache: String?
    var goPath: String?
    var nodeDefaultDebug: String { nvmDefault ?? "-" }
}

enum Toolchains {
    static var home: String { Scanner.home }
    static var sdkRoot: String { home + "/Library/Android/sdk" }
    /// A name that reads the same in both languages (a path, a version).
    static func same(_ s: String) -> LocText { LocText(s, s) }
    static func isDir(_ p: String) -> Bool {
        var d: ObjCBool = false
        return FileManager.default.fileExists(atPath: p, isDirectory: &d) && d.boolValue
    }
    static func isExec(_ p: String) -> Bool { FileManager.default.isExecutableFile(atPath: p) }
    static func read(_ p: String) -> String? {
        FileManager.default.contents(atPath: p).flatMap { String(data: $0, encoding: .utf8) }
    }
    static func vkey(_ s: String) -> [Int] { Scanner.versionKey(s) ?? [] }
    static func newestName(_ names: [String], key: (String) -> [Int]?) -> String? {
        names.compactMap { n in key(n).flatMap { $0.isEmpty ? nil : (n, $0) } }
            .max(by: { Scanner.lessThan($0.1, $1.1) })?.0
    }

    // MARK: ตำแหน่งเครื่องมือ (เช็กไฟล์ ไม่รันโปรแกรม)

    static func fvmBinary() -> String? {
        ["/opt/homebrew/bin/fvm", "/usr/local/bin/fvm", home + "/.pub-cache/bin/fvm", home + "/fvm/bin/fvm"].first(where: isExec)
    }

    static func sdkmanager() -> String? {
        let ct = sdkRoot + "/cmdline-tools"
        var c = [ct + "/latest/bin/sdkmanager"]
        c += Scanner.listDirs(ct).sorted().reversed().map { ct + "/" + $0 + "/bin/sdkmanager" }
        c.append(sdkRoot + "/tools/bin/sdkmanager")
        return c.first(where: isExec)
    }

    /// ทุกตำแหน่ง Go SDK ที่แอปรู้จัก (ใช้หา `go` สำหรับ go clean และแสดงรายการ)
    static func goSDKDirs() -> [(source: String, name: String, path: String)] {
        var out: [(String, String, String)] = []
        for n in Scanner.listDirs(home + "/sdk") where n.hasPrefix("go") && n.dropFirst(2).first?.isNumber == true {
            out.append(("sdk", n, home + "/sdk/" + n))
        }
        for n in Scanner.listDirs(home + "/.goenv/versions") { out.append(("goenv", n, home + "/.goenv/versions/" + n)) }
        for n in Scanner.listDirs(home + "/.gvm/gos") where n.hasPrefix("go") { out.append(("gvm", n, home + "/.gvm/gos/" + n)) }
        return out
    }

    static func goBinary() -> String? {
        var c = ["/usr/local/go/bin/go", "/opt/homebrew/bin/go", "/usr/local/bin/go"]
        let sdks = goSDKDirs().sorted { Scanner.lessThan(vkey($1.name.replacingOccurrences(of: "go", with: "")), vkey($0.name.replacingOccurrences(of: "go", with: ""))) }
        c += sdks.map { $0.path + "/bin/go" }
        return c.first(where: isExec)
    }

    static func nvmPaths() -> (dir: String, versions: String)? {
        for d in [home + "/.nvm", home + "/.config/nvm"] where isDir(d + "/versions/node") {
            return (d, d + "/versions/node")
        }
        return nil
    }

    static func brewPrefix() -> String? {
        ["/opt/homebrew", "/usr/local"].first { isExec($0 + "/bin/brew") }
    }

    // MARK: discovery

    static func discover() async -> ToolchainDiscovery {
        async let proj = projectFiles()
        async let and = androidRefs()
        async let cm = cmakeRefs()
        async let fvm = fvmNeedSetup()
        async let nvm = nvmDefault()
        async let java = javaHome()
        async let goenv = goEnv()
        var t = ToolchainDiscovery()
        let (np, nf, gd, gf) = await proj
        t.nodePins = np; t.nodeFiles = nf; t.goDirectives = gd; t.goModFiles = gf
        let (cs, bt) = await and
        t.compileSdk = cs; t.buildTools = bt
        t.cmake = await cm
        t.fvmBin = fvmBinary()
        t.fvmNeedSetup = await fvm
        t.nvmDefault = await nvm
        t.javaHome = await java
        (t.goBin, t.goModCache, t.goBuildCache, t.goPath) = await goenv
        let (fname, fndk) = activeFlutter()
        t.flutterName = fname; t.flutterNdk = fndk
        return t
    }

    /// package.json (engines.node), .node-version, .nvmrc, go.mod ใน ~/Documents
    static func projectFiles() async -> ([PinRef], Int, [GoDirective], Int) {
        let r = await Shell.run("/usr/bin/find", [
            Scanner.docs, "(", "-name", "node_modules", "-o", "-name", ".git", "-o", "-name", "Pods", "-o", "-name", "build",
            "-o", "-name", ".dart_tool", "-o", "-name", ".next", "-o", "-name", "bower_components", "-o", "-name", "vendor", ")", "-prune",
            "-o", "(", "-name", "package.json", "-o", "-name", ".node-version", "-o", "-name", ".nvmrc", "-o", "-name", "go.mod", ")",
            "-type", "f", "-print",
        ])
        var nodePins: [PinRef] = []
        var nodeFiles = 0
        var goDir: [GoDirective] = []
        var goFiles = 0
        for path in r.out.split(separator: "\n").map(String.init) {
            let proj = (path as NSString).deletingLastPathComponent
            let base = (path as NSString).lastPathComponent
            switch base {
            case "package.json":
                guard let data = FileManager.default.contents(atPath: path),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let eng = obj["engines"] as? [String: Any], let n = eng["node"] as? String,
                      !n.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
                nodePins.append(PinRef(spec: n.trimmingCharacters(in: .whitespaces), project: proj, source: "engines"))
                nodeFiles += 1
            case ".node-version", ".nvmrc":
                guard var s = read(path)?.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines).first else { continue }
                if s.hasPrefix("v") { s.removeFirst() }
                guard parsePartial(s) != nil else { continue }    // lts/*, node, system → ไม่ใช่เลข ข้าม
                nodePins.append(PinRef(spec: s, project: proj, source: base))
                nodeFiles += 1
            case "go.mod":
                guard let text = read(path) else { continue }
                var any = false
                for line in text.split(separator: "\n") {
                    let w = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
                    if w.count >= 2, w[0] == "go" { goDir.append(GoDirective(version: String(w[1]), project: proj, isToolchain: false)); any = true }
                    else if w.count >= 2, w[0] == "toolchain", w[1].hasPrefix("go") {
                        goDir.append(GoDirective(version: String(w[1].dropFirst(2)), project: proj, isToolchain: true))
                    }
                }
                if any { goFiles += 1 }
            default: break
            }
        }
        return (nodePins, nodeFiles, goDir, goFiles)
    }

    /// compileSdk / targetSdk / buildToolsVersion — pin แบบอ่อน (โปรเจกต์ส่วนใหญ่ปล่อยให้ AGP เลือก buildTools เอง)
    static func androidRefs() async -> ([Int: [String]], [String: [String]]) {
        let r = await Shell.run("/usr/bin/grep", [
            "-rHoE", "(compileSdk|compileSdkVersion|targetSdk|targetSdkVersion|buildToolsVersion)[^0-9]*[0-9][0-9.]*",
            "--include=build.gradle", "--include=build.gradle.kts", Scanner.docs,
        ])
        var sdk: [Int: Set<String>] = [:]
        var bt: [String: Set<String>] = [:]
        for line in r.out.split(separator: "\n") {
            guard let rng = line.range(of: ".gradle:") ?? line.range(of: ".gradle.kts:") else { continue }
            let file = String(line[..<rng.upperBound].dropLast())
            let match = line[rng.upperBound...]
            let proj = Scanner.projectRoot(ofGradleFile: file)
            guard let v = Scanner.firstVersion(in: match) else { continue }
            if match.hasPrefix("buildToolsVersion") { bt[v, default: []].insert(proj) }
            else if let api = Int(v.split(separator: ".").first ?? "") { sdk[api, default: []].insert(proj) }
        }
        return (sdk.mapValues { $0.sorted() }, bt.mapValues { $0.sorted() })
    }

    static func cmakeRefs() async -> [String: [String]] {
        let r = await Shell.run("/usr/bin/grep", [
            "-rHoE", "version[[:space:]]*=?[[:space:]]*[\"']3\\.[0-9]+\\.[0-9]+[\"']",
            "--include=build.gradle", "--include=build.gradle.kts", Scanner.docs,
        ])
        var out: [String: Set<String>] = [:]
        for line in r.out.split(separator: "\n") {
            guard let rng = line.range(of: ".gradle:") ?? line.range(of: ".gradle.kts:") else { continue }
            let file = String(line[..<rng.upperBound].dropLast())
            guard let v = Scanner.firstVersion(in: line[rng.upperBound...]) else { continue }
            out[v, default: []].insert(Scanner.projectRoot(ofGradleFile: file))
        }
        return out.mapValues { $0.sorted() }
    }

    static func stripANSI(_ s: String) -> String {
        s.replacingOccurrences(of: "\u{1B}\\[[0-9;]*[A-Za-z]", with: "", options: .regularExpression)
    }

    /// fvm list พิมพ์สีแบบ ANSI → ตัดออกก่อน parse; ถ้าไม่มี fvm ใช้ไฟล์ `version` ที่รากของ SDK แทน
    static func fvmNeedSetup() async -> Set<String> {
        let root = home + "/fvm/versions"
        var out = Set<String>()
        if let fvm = fvmBinary() {
            let r = await Shell.run(fvm, ["list"], env: ["NO_COLOR": "1"])
            for line in stripANSI(r.out).split(separator: "\n") where line.contains("Need setup") {
                let cells = line.split(separator: "│").map { $0.trimmingCharacters(in: .whitespaces) }
                if let v = cells.first(where: { !$0.isEmpty }) { out.insert(v) }
            }
            if !out.isEmpty || r.status == 0 { return out }
        }
        for v in Scanner.listDirs(root) where !FileManager.default.fileExists(atPath: root + "/" + v + "/version") { out.insert(v) }
        return out
    }

    /// default alias ของ nvm: อ่านไฟล์ ~/.nvm/alias/default ก่อน; ถ้า resolve ไม่ได้ค่อยเรียก nvm ผ่าน zsh (shell function — ไม่มี binary)
    static func nvmDefault() async -> String? {
        guard let nvm = nvmPaths() else { return nil }
        let installed = Scanner.listDirs(nvm.versions)
        if let s = resolveAlias("default", nvmDir: nvm.dir, installed: installed, depth: 0) { return s }
        let script = ["/opt/homebrew/opt/nvm/nvm.sh", "/usr/local/opt/nvm/nvm.sh", nvm.dir + "/nvm.sh"].first { FileManager.default.fileExists(atPath: $0) }
        guard let script, isExec("/bin/zsh") else { return nil }
        let r = await Shell.run("/bin/zsh", ["-c", "export NVM_DIR=\"\(nvm.dir)\"; source \"\(script)\"; nvm version default"])
        let v = stripANSI(r.out).split(separator: "\n").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        return installed.contains(v) ? v : nil
    }

    static func resolveAlias(_ name: String, nvmDir: String, installed: [String], depth: Int) -> String? {
        guard depth < 6 else { return nil }
        let newest = newestName(installed) { vkey(String($0.dropFirst())) }
        if name == "node" || name == "stable" { return newest }
        if installed.contains(name) { return name }
        if let content = read(nvmDir + "/alias/" + name)?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty {
            return resolveAlias(content, nvmDir: nvmDir, installed: installed, depth: depth + 1)
        }
        // เลขเวอร์ชันบางส่วน เช่น "24" หรือ "v24.1" → ตัวสูงสุดที่ติดตั้ง
        var s = name; if s.hasPrefix("v") { s.removeFirst() }
        if parsePartial(s) != nil {
            let hits = installed.filter { satisfies(s, vkey(String($0.dropFirst()))) }
            return newestName(hits) { vkey(String($0.dropFirst())) }
        }
        return nil
    }

    static func javaHome() async -> String? {
        let env = ProcessInfo.processInfo.environment["JAVA_HOME"]
        var c: [String] = []
        if let env { c.append(env) }
        c += ["/Applications/Android Studio.app/Contents/jbr/Contents/Home",
              home + "/Applications/Android Studio.app/Contents/jbr/Contents/Home",
              "/Applications/Android Studio Preview.app/Contents/jbr/Contents/Home"]
        if let h = c.first(where: { isExec($0 + "/bin/java") }) { return h }
        if isExec("/usr/libexec/java_home") {
            let r = await Shell.run("/usr/libexec/java_home", [])
            let h = r.out.trimmingCharacters(in: .whitespacesAndNewlines)
            if r.status == 0, isExec(h + "/bin/java") { return h }
        }
        return nil
    }

    static func goEnv() async -> (String?, String?, String?, String?) {
        guard let go = goBinary() else { return (nil, nil, nil, nil) }
        let r = await Shell.run(go, ["env", "GOMODCACHE", "GOCACHE", "GOPATH"], env: ["GOTOOLCHAIN": "local"])
        let l = r.out.split(separator: "\n", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
        guard r.status == 0, l.count >= 3 else { return (go, nil, nil, nil) }
        return (go, l[0].isEmpty ? nil : l[0], l[1].isEmpty ? nil : l[1], l[2].isEmpty ? nil : l[2])
    }

    /// Flutter ที่ใช้อยู่ (fvm global ก่อน แล้วค่อยตำแหน่งติดตั้งทั่วไป) และ NDK ที่ flutter.ndkVersion ของมัน resolve เป็น
    static func activeFlutter() -> (String?, String?) {
        let fm = FileManager.default
        var root: String?
        if let t = try? fm.destinationOfSymbolicLink(atPath: home + "/fvm/default") { root = t }
        else {
            root = [home + "/flutter", home + "/development/flutter", home + "/sdk/flutter", "/opt/homebrew/share/flutter"]
                .first { fm.fileExists(atPath: $0 + "/bin/flutter") }
        }
        guard let root else { return (nil, nil) }
        let name = (root as NSString).lastPathComponent
        let g = root + "/packages/flutter_tools/gradle"
        for f in ["/src/main/kotlin/FlutterExtension.kt", "/src/main/groovy/flutter.groovy", "/src/flutter.groovy", "/flutter.gradle"] {
            guard let text = read(g + f),
                  let re = try? NSRegularExpression(pattern: "ndkVersion[^\"\\n]*\"([0-9]+\\.[0-9]+\\.[0-9]+)\""),
                  let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let r = Range(m.range(at: 1), in: text) else { continue }
            return (name, String(text[r]))
        }
        return (name, nil)
    }

    // MARK: semver (พอสำหรับ engines.node / .nvmrc)

    /// "18" → [18], "18.2" → [18,2], "18.x" → [18], "*" → [] ; nil = อ่านไม่ได้
    static func parsePartial(_ s: String) -> [Int]? {
        var t = s.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("v") || t.hasPrefix("=") { t.removeFirst() }
        if t.isEmpty || t == "*" || t == "x" || t == "X" { return [] }
        var out: [Int] = []
        for comp in t.split(separator: ".", omittingEmptySubsequences: false) {
            if comp == "x" || comp == "X" || comp == "*" { break }
            let digits = comp.prefix(while: { $0.isNumber })        // ตัด -rc1 / +build
            guard let n = Int(digits), !digits.isEmpty else { return nil }
            out.append(n)
            if out.count == 3 { break }
        }
        return out
    }

    static func pad(_ a: [Int]) -> [Int] { a + Array(repeating: 0, count: max(0, 3 - a.count)) }
    static func cmp(_ a: [Int], _ b: [Int]) -> Int {
        let x = pad(a), y = pad(b)
        for i in 0..<3 where x[i] != y[i] { return x[i] < y[i] ? -1 : 1 }
        return 0
    }
    /// เพิ่มหลักที่ index (ที่เหลือเป็น 0)
    static func bump(_ a: [Int], at i: Int) -> [Int] {
        var x = pad(a)
        x[i] += 1
        for j in (i + 1)..<3 { x[j] = 0 }
        return x
    }

    static func satisfies(_ range: String, _ v: [Int]) -> Bool {
        guard !v.isEmpty else { return false }
        let r = range.trimmingCharacters(in: .whitespaces)
        if r.isEmpty || r == "*" || r == "latest" { return true }
        return r.components(separatedBy: "||").contains { satisfiesSet($0, v) }
    }

    static func satisfiesSet(_ s: String, _ v: [Int]) -> Bool {
        let toks = s.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "," }).map(String.init)
        var merged: [String] = []
        var i = 0
        while i < toks.count {
            let t = toks[i]
            if t.allSatisfy({ "<>=~^".contains($0) }), i + 1 < toks.count { merged.append(t + toks[i + 1]); i += 2 }
            else { merged.append(t); i += 1 }
        }
        if let h = merged.firstIndex(of: "-"), h > 0, h + 1 < merged.count {
            merged.replaceSubrange((h - 1)...(h + 1), with: [">=" + merged[h - 1], "<=" + merged[h + 1]])
        }
        if merged.isEmpty { return true }
        return merged.allSatisfy { comparator($0, v) }
    }

    static func comparator(_ c: String, _ v: [Int]) -> Bool {
        var op = ""
        for o in [">=", "<=", ">", "<", "=", "^", "~"] where c.hasPrefix(o) { op = o; break }
        guard let p = parsePartial(String(c.dropFirst(op.count))) else { return false }
        let n = p.count
        switch op {
        case "", "=":
            return n == 0 || Array(pad(v).prefix(n)) == p
        case ">=": return cmp(v, p) >= 0
        case ">": return n >= 3 ? cmp(v, p) > 0 : (n == 0 ? false : cmp(v, bump(p, at: n - 1)) >= 0)
        case "<": return cmp(v, p) < 0
        case "<=": return n >= 3 ? cmp(v, p) <= 0 : (n == 0 ? true : cmp(v, bump(p, at: n - 1)) < 0)
        case "^":
            if n == 0 { return true }
            let q = pad(p)
            let idx = (0..<n).first(where: { q[$0] != 0 }) ?? (n - 1)
            return cmp(v, p) >= 0 && cmp(v, bump(p, at: idx)) < 0
        case "~":
            if n == 0 { return true }
            return cmp(v, p) >= 0 && cmp(v, bump(p, at: n >= 2 ? 1 : 0)) < 0
        default: return false
        }
    }

    // MARK: lock helper

    static func lock(_ item: inout CleanItem, pinned: [String], extras: [LocText]) {
        if !pinned.isEmpty {
            let n = pinned.count
            item.lockedReason = LocText(
                "pinned by \(n) project\(n == 1 ? "" : "s")",
                "ถูก pin โดย \(n) โปรเจกต์"
            )
            item.pinnedBy = pinned.sorted()
            item.lockExtra = extras
        } else if !extras.isEmpty {
            item.lockedReason = LocText(extras.map { $0.en }.joined(separator: " · "), extras.map { $0.th }.joined(separator: " · "))
        }
    }

    // MARK: fvm

    static func fvmItems(_ d: Discovery) -> [CleanItem] {
        let root = home + "/fvm/versions"
        let versions = Scanner.listDirs(root)
        guard !versions.isEmpty else { return [] }
        let newest = newestName(versions) { Scanner.versionKey($0) }
        let defTarget = (try? FileManager.default.destinationOfSymbolicLink(atPath: home + "/fvm/default")).map { ($0 as NSString).lastPathComponent }
        return versions.map { v in
            let t = Target(path: root + "/" + v)
            var projs = Set<String>()
            for (pin, ps) in d.fvmPinMap {
                let base = pin.split(separator: "@").first.map(String.init) ?? pin
                if v == pin || v == base { projs.formUnion(ps) }
            }
            var item = CleanItem(id: "fvm:" + v, name: same("Flutter SDK (fvm) " + v), tier: .rebuildable, targets: [t], measure: [t])
            item.group = "fvm"; item.kind = "sdk"; item.vkey = vkey(v)
            if let fvm = d.tc.fvmBin { item.commands = [[fvm, "remove", v]]; item.commandFirst = true }
            var extras: [LocText] = []
            if v == defTarget { extras.append(LocText("fvm global default", "global default ของ fvm")); item.tags.append("global") }
            if v == newest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); item.tags.append(LocText("newest", "ใหม่สุด")) }
            if versions.contains(v), d.tc.fvmNeedSetup.contains(v) {
                item.tags.append("Need setup")
                item.note = LocText("fvm reports Need setup: incomplete install (no version file). Delete it and download again.", "fvm รายงานว่า Need setup — ติดตั้งไม่สมบูรณ์ (ไม่มีไฟล์ version) ลบแล้วโหลดใหม่ได้")
            }
            if Scanner.versionKey(v) == nil { extras.append(LocText("channel / name is not a version number — not offered for deletion", "channel / ชื่อไม่ใช่เลขเวอร์ชัน — ไม่เสนอให้ลบ")) }
            lock(&item, pinned: Array(projs), extras: extras)
            return item
        }
    }

    // MARK: node (nvm)

    static func nodeItems(_ d: Discovery) -> [CleanItem] {
        guard let nvm = nvmPaths() else { return [] }
        let versions = Scanner.listDirs(nvm.versions)
        guard !versions.isEmpty else { return [] }
        let key: (String) -> [Int]? = { n in Scanner.versionKey(n.hasPrefix("v") ? String(n.dropFirst()) : n) }
        let newest = newestName(versions, key: key)
        return versions.map { v in
            let t = Target(path: nvm.versions + "/" + v)
            let k = key(v) ?? []
            var projs = Set<String>()
            for p in d.tc.nodePins where satisfies(p.spec, k) { projs.insert(p.project) }
            var item = CleanItem(id: "node:" + v, name: same("Node " + v + " (nvm)"), tier: .rebuildable, targets: [t], measure: [t])
            item.group = "node"; item.kind = "sdk"; item.vkey = k
            var extras: [LocText] = []
            if v == d.tc.nvmDefault { extras.append(LocText("nvm default alias", "default alias ของ nvm")); item.tags.append("default") }
            if v == newest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); item.tags.append(LocText("newest", "ใหม่สุด")) }
            if key(v) == nil { extras.append(LocText("version name unreadable — not offered for deletion", "ชื่อเวอร์ชันอ่านไม่ได้ — ไม่เสนอให้ลบ")) }
            lock(&item, pinned: Array(projs), extras: extras)
            return item
        }
    }

    // MARK: Android SDK

    static func androidItems(_ d: Discovery) -> [CleanItem] {
        var items: [CleanItem] = []
        let sm = sdkmanager()
        let jh = d.tc.javaHome
        let useSM = sm != nil && jh != nil

        func make(kind: String, label: String, dir: String, name: String, pkg: String) -> CleanItem {
            let t = Target(path: sdkRoot + "/" + dir + "/" + name)
            var it = CleanItem(id: "android:\(kind):\(name)", name: same("Android \(label) \(name)"), tier: .rebuildable, targets: [t], measure: [t])
            it.group = "android"; it.kind = kind
            if useSM, let sm, let jh {
                it.commands = [[sm, "--sdk_root=\(sdkRoot)", "--uninstall", pkg]]
                it.env = ["JAVA_HOME": jh]
                it.commandFirst = true
            }
            return it
        }

        // NDK — pin ตรง ๆ + implicit pin จาก flutter.ndkVersion ของ Flutter ที่ active
        let ndks = Scanner.listDirs(sdkRoot + "/ndk")
        let ndkNewest = newestName(ndks) { Scanner.versionKey($0) }
        for v in ndks {
            var it = make(kind: "ndk", label: "NDK", dir: "ndk", name: v, pkg: "ndk;" + v)
            it.vkey = vkey(v)
            var projs = Set<String>()
            for (pin, ps) in d.ndkPinMap where v == pin || v.hasPrefix(pin + ".") { projs.formUnion(ps) }
            var extras: [LocText] = []
            if let fn = d.tc.flutterNdk, fn == v, let f = d.tc.flutterName {
                extras.append(LocText("implicit pin: flutter.ndkVersion of the active Flutter \(f)", "implicit pin: flutter.ndkVersion ของ Flutter \(f) ที่ใช้อยู่"))
            }
            if v == ndkNewest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); it.tags.append(LocText("newest", "ใหม่สุด")) }
            if Scanner.versionKey(v) == nil { extras.append(LocText("version name unreadable — not offered for deletion", "ชื่อเวอร์ชันอ่านไม่ได้ — ไม่เสนอให้ลบ")) }
            lock(&it, pinned: Array(projs), extras: extras)
            if !it.isLocked, d.flutterNdkProjects > 0 {
                it.note = LocText("\(d.flutterNdkProjects) files use flutter.ndkVersion → Gradle may download the NDK again at build time (slow, but nothing breaks).", "\(d.flutterNdkProjects) ไฟล์ใช้ flutter.ndkVersion → Gradle อาจโหลด NDK ใหม่ตอน build (ช้า แต่ไม่พัง)")
            }
            items.append(it)
        }

        // build-tools — เก็บตัวใหม่สุด + ที่ gradle อ้าง buildToolsVersion
        let bts = Scanner.listDirs(sdkRoot + "/build-tools")
        let btNewest = newestName(bts) { Scanner.versionKey($0) }
        for v in bts {
            var it = make(kind: "build-tools", label: "build-tools", dir: "build-tools", name: v, pkg: "build-tools;" + v)
            it.vkey = vkey(v)
            var extras: [LocText] = []
            if v == btNewest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); it.tags.append(LocText("newest", "ใหม่สุด")) }
            if Scanner.versionKey(v) == nil { extras.append(LocText("version name unreadable — not offered for deletion", "ชื่อเวอร์ชันอ่านไม่ได้ — ไม่เสนอให้ลบ")) }
            lock(&it, pinned: d.tc.buildTools[v] ?? [], extras: extras)
            items.append(it)
        }

        // platforms — android-N; เทียบตามเลข API (ชื่อที่ไม่ใช่ตัวเลข เช่น preview ไม่เสนอให้ลบ)
        func api(_ n: String) -> Int? {
            guard n.hasPrefix("android-") else { return nil }
            return Int(n.dropFirst(8).prefix(while: { $0.isNumber }))
        }
        let pls = Scanner.listDirs(sdkRoot + "/platforms")
        let plNewest = pls.compactMap { api($0) }.max()
        for v in pls {
            var it = make(kind: "platforms", label: "platform", dir: "platforms", name: v, pkg: "platforms;" + v)
            var extras: [LocText] = []
            var pinned: [String] = []
            if let a = api(v) {
                it.vkey = [a]
                pinned = d.tc.compileSdk[a] ?? []
                if a == plNewest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); it.tags.append(LocText("newest", "ใหม่สุด")) }
            } else {
                extras.append(LocText("name is not an API number (preview / extension) — not offered for deletion", "ชื่อไม่ใช่เลข API (preview / extension) — ไม่เสนอให้ลบ"))
            }
            lock(&it, pinned: pinned, extras: extras)
            items.append(it)
        }

        // cmake
        let cms = Scanner.listDirs(sdkRoot + "/cmake")
        let cmNewest = newestName(cms) { Scanner.versionKey($0) }
        for v in cms {
            var it = make(kind: "cmake", label: "cmake", dir: "cmake", name: v, pkg: "cmake;" + v)
            it.vkey = vkey(v)
            var extras: [LocText] = []
            if v == cmNewest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); it.tags.append(LocText("newest", "ใหม่สุด")) }
            if Scanner.versionKey(v) == nil { extras.append(LocText("version name unreadable — not offered for deletion", "ชื่อเวอร์ชันอ่านไม่ได้ — ไม่เสนอให้ลบ")) }
            lock(&it, pinned: d.tc.cmake[v] ?? [], extras: extras)
            items.append(it)
        }
        return items
    }

    // MARK: Go — SDK (เวอร์ชัน) แยกจาก cache (ไปอยู่ใน tier)

    static func goPins(_ d: Discovery, sdk k: [Int]) -> [String] {
        var out = Set<String>()
        for g in d.tc.goDirectives {
            guard let gk = Scanner.versionKey(g.version), !gk.isEmpty, k.count >= 2 else { continue }
            if gk.count == 2 ? (gk[0] == k[0] && gk[1] == k[1]) : cmp(gk, k) == 0 { out.insert(g.project) }
        }
        return Array(out)
    }

    static func goSDKItems(_ d: Discovery) -> [CleanItem] {
        struct S { var id: String; var label: String; var ver: String; var path: String; var active = false
                   var sudo = false; var cmd: [String] = []; var target = true }
        var all: [S] = []
        let fm = FileManager.default
        if fm.fileExists(atPath: "/usr/local/go/bin/go") {
            let v = (read("/usr/local/go/VERSION")?.split(separator: "\n").first.map(String.init) ?? "").replacingOccurrences(of: "go", with: "")
            all.append(S(id: "usrlocal", label: "/usr/local/go (.pkg)", ver: v, path: "/usr/local/go", sudo: true, target: false))
        }
        let goenvGlobal = read(home + "/.goenv/version")?.trimmingCharacters(in: .whitespacesAndNewlines)
        var gvmDefault: String?
        if let e = read(home + "/.gvm/environments/default"),
           let r = e.range(of: "gvm_go_name=") {
            gvmDefault = e[r.upperBound...].prefix(while: { !$0.isWhitespace && $0 != "\"" && $0 != "'" }).description
        }
        for s in goSDKDirs() {
            let ver = s.name.hasPrefix("go") ? String(s.name.dropFirst(2)) : s.name
            switch s.source {
            case "sdk": all.append(S(id: "sdk:" + s.name, label: "~/sdk/" + s.name, ver: ver, path: s.path))
            case "goenv": all.append(S(id: "goenv:" + s.name, label: "goenv " + s.name, ver: ver, path: s.path, active: goenvGlobal == s.name))
            default: all.append(S(id: "gvm:" + s.name, label: "gvm " + s.name, ver: ver, path: s.path, active: gvmDefault == s.name))
            }
        }
        if let bp = brewPrefix() {
            let cellar = bp + "/Cellar"
            for f in Scanner.listDirs(cellar) where f == "go" || f.hasPrefix("go@") {
                guard let vdir = Scanner.listDirs(cellar + "/" + f).sorted().last else { continue }
                var s = S(id: "brew:" + f, label: "brew " + f, ver: vdir, path: cellar + "/" + f, target: false)
                s.cmd = [bp + "/bin/brew", "uninstall", f]
                s.active = (f == "go") && fm.fileExists(atPath: bp + "/bin/go")
                all.append(s)
            }
        }
        guard !all.isEmpty else { return [] }
        let newest = all.compactMap { s in Scanner.versionKey(s.ver).map { (s.id, $0) } }
            .max(by: { Scanner.lessThan($0.1, $1.1) })?.0
        return all.map { s in
            let t = Target(path: s.path)
            var it = CleanItem(id: "go:" + s.id, name: LocText("Go " + s.ver + " — " + s.label, "Go " + s.ver + " — " + s.label), tier: .rebuildable,
                               targets: s.target ? [t] : [], commands: s.cmd.isEmpty ? [] : [s.cmd], measure: [t])
            it.group = "go"; it.kind = "sdk"
            let k = Scanner.versionKey(s.ver) ?? []
            it.vkey = k
            var extras: [LocText] = []
            if s.sudo { extras.append(LocText("installed with .pkg — deleting needs sudo, see Do it yourself", "ติดตั้งด้วย .pkg — ลบต้อง sudo ดู ต้องทำเอง")); it.tags.append(".pkg") }
            if s.active { extras.append(LocText("active version of \(s.label.split(separator: " ").first.map(String.init) ?? "manager")", "เวอร์ชัน active ของ \(s.label.split(separator: " ").first.map(String.init) ?? "manager")")); it.tags.append("active") }
            if s.id == newest { extras.append(LocText("newest installed", "ใหม่สุดที่ติดตั้ง")); it.tags.append(LocText("newest", "ใหม่สุด")) }
            if k.isEmpty { extras.append(LocText("version name unreadable — not offered for deletion", "ชื่อเวอร์ชันอ่านไม่ได้ — ไม่เสนอให้ลบ")) }
            lock(&it, pinned: goPins(d, sdk: k), extras: extras)
            return it
        }
    }

    static func goToolItems(_ d: Discovery) -> [CleanItem] {
        let gp = (d.tc.goPath ?? home + "/go").split(separator: ":").first.map(String.init) ?? home + "/go"
        let bin = gp + "/bin"
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: bin)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
        return names.compactMap { n in
            let p = bin + "/" + n
            guard !isDir(p) else { return nil }
            let t = Target(path: p)
            var it = CleanItem(id: "gotool:" + n, name: same(n), tier: .rebuildable, targets: [t], measure: [t],
                               note: LocText("Installed with go install; can be installed again.", "ติดตั้งด้วย go install — ติดตั้งกลับได้"))
            it.group = "go"; it.kind = "tools"; it.preselect = false
            return it
        }
    }

    /// cache ของ Go = cache ไม่ใช่เวอร์ชัน → อยู่ใน tier (ลบได้ทันที / ต้อง build ใหม่) และต้องลบด้วย go clean เท่านั้น
    static func goCacheItems(_ d: Discovery) -> [CleanItem] {
        var items: [CleanItem] = []
        let env = ["GOTOOLCHAIN": "local"]
        if let go = d.tc.goBin {
            if let mod = d.tc.goModCache, Scanner.exists(mod) {
                let t = Target(path: mod)
                items.append(CleanItem(
                    id: "gomod", name: "Go module cache", tier: .rebuildable, targets: [],
                    commands: [[go, "clean", "-modcache"]], measure: [t],
                    note: LocText("Delete with go clean -modcache only. Go makes the files read-only, so rm -rf fails halfway and leaves a broken cache. Modules download again at build time.", "ลบด้วย go clean -modcache เท่านั้น — Go ตั้งไฟล์เป็น read-only, rm -rf จะล้มกลางทางและเหลือ cache พัง · module โหลดใหม่ตอน build"),
                    env: env))
            }
            if let c = d.tc.goBuildCache, Scanner.exists(c) {
                let t = Target(path: c)
                items.append(CleanItem(id: "gobuild", name: "Go build cache", tier: .safe, targets: [],
                                       commands: [[go, "clean", "-cache"]], measure: [t], env: env))
            }
        } else {
            let c = home + "/Library/Caches/go-build"
            if Scanner.exists(c) {
                let t = Target(path: c)
                items.append(CleanItem(id: "gobuild", name: "Go build cache", tier: .safe, targets: [t], measure: [t]))
            }
        }
        return items
    }

    // MARK: groups

    static func buildItems(_ d: Discovery) -> [CleanItem] {
        fvmItems(d) + nodeItems(d) + androidItems(d) + goSDKItems(d) + goToolItems(d)
    }

    static func buildGroups(_ d: Discovery, items: [CleanItem]) -> [VersionGroup] {
        func has(_ g: String) -> Bool { items.contains { $0.group == g } }
        func kinds(_ g: String, _ all: [(String, LocText)]) -> [(id: String, title: LocText)] {
            all.filter { k in items.contains { $0.group == g && $0.kind == k.0 } }.map { (id: $0.0, title: $0.1) }
        }
        var out: [VersionGroup] = []

        if has("fvm") {
            var g = VersionGroup(id: "fvm", title: "Flutter — fvm", icon: "bird")
            g.kinds = kinds("fvm", [("sdk", "Flutter SDK")])
            g.notes = [LocText("Deletes with fvm remove <version> · pins are read from .fvmrc (flutter) and .fvm/fvm_config.json (flutterSdkVersion) · no global switch button", "ลบด้วย fvm remove <เวอร์ชัน> · อ่าน pin จาก .fvmrc (flutter) และ .fvm/fvm_config.json (flutterSdkVersion) · ไม่มีปุ่มสลับ global")]
            let setup = d.tc.fvmNeedSetup.filter { v in items.contains { $0.id == "fvm:" + v } }.sorted()
            if !setup.isEmpty { g.notes.append(LocText("\(setup.joined(separator: ", ")): fvm reports Need setup (incomplete install)", "\(setup.joined(separator: ", ")): fvm รายงาน Need setup (ติดตั้งไม่สมบูรณ์)")) }
            let installed = Set(Scanner.listDirs(home + "/fvm/versions"))
            g.missing = d.fvmPinMap.compactMap { (pin, ps) -> MissingPin? in
                let base = pin.split(separator: "@").first.map(String.init) ?? pin
                return installed.contains(pin) || installed.contains(base) ? nil : MissingPin(label: pin, projects: ps)
            }.sorted { Scanner.lessThan(vkey($1.label), vkey($0.label)) }
            out.append(g)
        }

        if has("node") {
            var g = VersionGroup(id: "node", title: "Node — nvm", icon: "hexagon")
            g.kinds = kinds("node", [("sdk", "Node")])
            g.notes = [LocText("No global switch button: nvm is a shell function and nvm use only affects the shell that runs it, so a button here would do nothing.", "ไม่มีปุ่มสลับ global: nvm เป็น shell function และ nvm use มีผลแค่ shell ที่เรียก ปุ่มใน GUI จะไม่เห็นผลอะไร"),
                       LocText("Delete removes the folder in ~/.nvm/versions/node · an engines.node range pins every matching version ('24' pins v24.x)", "ลบ = ลบโฟลเดอร์ใน ~/.nvm/versions/node · ช่วง engines.node ล็อกทุกเวอร์ชันที่เข้าเงื่อนไข ('24' ล็อก v24.x)")]
            let installed = Scanner.listDirs(nvmPaths()?.versions ?? "").map { vkey(String($0.dropFirst())) }
            var by: [String: Set<String>] = [:]
            for p in d.tc.nodePins where !installed.contains(where: { satisfies(p.spec, $0) }) {
                by[p.spec + (p.source == "engines" ? "  (engines)" : "  (" + p.source + ")"), default: []].insert(p.project)
            }
            g.missing = by.map { MissingPin(label: $0.key, projects: $0.value.sorted()) }.sorted { $0.label < $1.label }
            g.missingTitle = LocText("pinned but not installed — no version matches", "pin แต่ไม่ได้ติดตั้ง — ไม่มีเวอร์ชันไหนเข้าเงื่อนไข")
            out.append(g)
        }

        if has("android") {
            var g = VersionGroup(id: "android", title: "Android SDK", icon: "externaldrive")
            g.kinds = kinds("android", [("ndk", "NDK"), ("build-tools", "build-tools"), ("platforms", "platforms"), ("cmake", "cmake")])
            let how = sdkmanager() != nil && d.tc.javaHome != nil
                ? LocText("Deletes with sdkmanager --uninstall (JAVA_HOME = Android Studio JBR or a JDK on this machine). If that fails, the folder is deleted instead and logged.", "ลบด้วย sdkmanager --uninstall (JAVA_HOME = JBR ของ Android Studio / JDK ในเครื่อง) ถ้าไม่สำเร็จจะลบโฟลเดอร์แทนและ log ไว้")
                : LocText("sdkmanager or JDK not found → deletes the version folder directly", "ไม่พบ sdkmanager หรือ JDK → ลบโฟลเดอร์เวอร์ชันโดยตรง")
            g.notes = [how,
                       LocText("Rule: build-tools / platforms / cmake always keep the newest plus whatever gradle references (buildToolsVersion, compileSdk, targetSdk); only the rest is offered · these are soft pins because many projects do not set buildToolsVersion", "กฎ: build-tools / platforms / cmake เก็บตัวใหม่สุดเสมอ + ตัวที่ gradle อ้าง (buildToolsVersion, compileSdk, targetSdk) — เสนอเฉพาะที่เหลือ · pin เหล่านี้เป็น pin แบบอ่อน เพราะหลายโปรเจกต์ไม่ระบุ buildToolsVersion")]
            var w = LocText("\(d.flutterNdkProjects) gradle files use flutter.ndkVersion without a number. This is an implicit pin on the NDK that the active Flutter resolves, so the NDK group may need a version nobody pins directly.", "\(d.flutterNdkProjects) ไฟล์ gradle ใช้ flutter.ndkVersion ซึ่งไม่ได้เขียนเลขไว้ — ถือเป็น implicit pin ของ NDK ที่ Flutter ที่ใช้อยู่ resolve ให้ กลุ่ม NDK จึงอาจต้องใช้เวอร์ชันที่ไม่มีใคร pin ตรง ๆ")
            if let f = d.tc.flutterName, let n = d.tc.flutterNdk {
                let sfx = " (Flutter \(f) → NDK \(n))"
                w = LocText(w.en + sfx, w.th + sfx)
                let short = n.split(separator: ".").prefix(1).joined()
                g.warning = LocText("\(d.flutterNdkProjects) projects use the NDK that Flutter picks (now \(short))", "\(d.flutterNdkProjects) โปรเจกต์ใช้ NDK ตาม Flutter (ตอนนี้ \(short))")
            } else {
                g.warning = LocText("\(d.flutterNdkProjects) projects use the NDK that Flutter picks", "\(d.flutterNdkProjects) โปรเจกต์ใช้ NDK ตาม Flutter")
            }
            if d.flutterNdkProjects == 0 { g.warning = nil }
            if let n = d.tc.flutterNdk, !items.contains(where: { $0.id == "android:ndk:" + n }) {
                let wx = LocText("\nThe active Flutter needs NDK \(n), which is not installed. Gradle will download it.", "\nFlutter ที่ใช้อยู่ต้องการ NDK \(n) ซึ่งยังไม่ได้ติดตั้ง — Gradle จะโหลดเอง")
                w = LocText(w.en + wx.en, w.th + wx.th)
            }
            g.warningHelp = w
            out.append(g)
        }

        if has("go") {
            var g = VersionGroup(id: "go", title: "Go", icon: "chevron.left.forwardslash.chevron.right")
            g.kinds = kinds("go", [("sdk", "SDK"), ("tools", LocText("Tools in go/bin", "เครื่องมือใน go/bin"))])
            g.notes = [LocText("An SDK installed with .pkg (/usr/local/go) needs sudo → listed under Do it yourself · Go caches (module / build) are not versions → they are on the Rebuild needed / Safe to delete pages", "SDK ที่ติดตั้งด้วย .pkg (/usr/local/go) ต้อง sudo → อยู่ใน ต้องทำเอง · cache ของ Go (module / build) ไม่ใช่เวอร์ชัน → อยู่ในหน้า ต้อง build ใหม่ / ลบได้ทันที"),
                       LocText("go.mod states a minimum version, not an exact one: only SDKs matching the directive are pinned (1.21 = go1.21.x, 1.21.6 = exact match)", "go.mod ระบุเวอร์ชันขั้นต่ำ ไม่ใช่เวอร์ชันตายตัว: แอปล็อกเฉพาะ SDK ที่ตรงกับ directive (1.21 = go1.21.x, 1.21.6 = ตรงเป๊ะ)")]
            if !d.tc.goDirectives.isEmpty {
                var cnt: [String: Int] = [:]
                for x in d.tc.goDirectives where !x.isToolchain { cnt[x.version, default: 0] += 1 }
                let s = cnt.sorted { Scanner.lessThan(vkey($1.key), vkey($0.key)) }.map { "\($0.key)×\($0.value)" }.joined(separator: " ")
                g.notes.append(LocText("go.mod \(d.tc.goModFiles) files: \(s)", "go.mod \(d.tc.goModFiles) ไฟล์: \(s)"))
            }
            let sdkKeys = items.filter { $0.group == "go" && $0.kind == "sdk" }.map { $0.vkey }.filter { !$0.isEmpty }
            if let top = sdkKeys.max(by: { Scanner.lessThan($0, $1) }) {
                var by: [String: Set<String>] = [:]
                for x in d.tc.goDirectives {
                    if let k = Scanner.versionKey(x.version), cmp(k, top) > 0 { by[x.version, default: []].insert(x.project) }
                }
                g.missing = by.map { MissingPin(label: "go " + $0.key, projects: $0.value.sorted(),
                                                 note: LocText("Needs a newer Go than installed (up to \(top.map(String.init).joined(separator: ".")))", "ต้องการ Go ใหม่กว่าที่ติดตั้ง (สูงสุด \(top.map(String.init).joined(separator: ".")))")) }
                    .sorted { $0.label < $1.label }
                g.missingTitle = LocText("go.mod needs a newer Go than installed", "go.mod ที่ต้องการ Go ใหม่กว่าที่ติดตั้ง")
            }
            out.append(g)
        }
        return out
    }

    // MARK: ต้องทำเอง (ต้อง sudo) — เฉพาะที่มีอยู่จริงในเครื่อง

    static func manualItems() -> [ManualItem] {
        var out: [ManualItem] = []
        if FileManager.default.fileExists(atPath: "/usr/local/go/bin/go") {
            out.append(ManualItem(
                id: "gosdk", name: "Go SDK (/usr/local/go)", path: "/usr/local/go",
                reason: LocText("Installed with .pkg, outside the home folder; needs root. Check first that no project builds with it.", "ติดตั้งด้วย .pkg อยู่นอก home ต้องสิทธิ์ root · เช็กก่อนว่าไม่มีโปรเจกต์ที่ build ด้วยตัวนี้"),
                short: LocText("Installed with .pkg, needs sudo", "ติดตั้งด้วย .pkg ต้อง sudo"),
                command: "sudo rm -rf /usr/local/go\nsudo rm -f /etc/paths.d/go   # " + L("if present", "ถ้ามี")))
        }
        let jvm = "/Library/Java/JavaVirtualMachines"
        for n in Scanner.listDirs(jvm) where n.hasSuffix(".jdk") {
            out.append(ManualItem(
                id: "jdk:" + n, name: same("JDK " + String(n.dropLast(4))), path: jvm + "/" + n,
                reason: LocText("System install, outside the home folder; needs root. Check that JAVA_HOME / Gradle do not point to it (Android Studio uses its own JBR).", "ติดตั้งระบบ อยู่นอก home ต้องสิทธิ์ root · เช็ก JAVA_HOME / Gradle ว่าไม่ได้ชี้มาที่ตัวนี้ (Android Studio ใช้ JBR ของตัวเอง)"),
                short: LocText("System JDK, needs sudo", "JDK ระบบ ต้อง sudo"),
                command: "sudo rm -rf '\(jvm)/\(n)'"))
        }
        // มี module cache แต่หา go ไม่เจอ → ให้คำสั่ง go clean ไปรันเอง (ห้าม rm -rf)
        let mod = home + "/go/pkg/mod"
        if goBinary() == nil, isDir(mod) {
            out.append(ManualItem(
                id: "gomod-manual", name: "Go module cache", path: mod,
                reason: LocText("The go command was not found where the app looks. Delete with go clean -modcache only (files are read-only, rm -rf fails halfway).", "ไม่พบคำสั่ง go ในตำแหน่งที่แอปรู้จัก — ต้องลบด้วย go clean -modcache เท่านั้น (ไฟล์ read-only, rm -rf จะล้มกลางทาง)"),
                short: LocText("Use go clean -modcache, never rm -rf", "ต้องใช้ go clean -modcache ห้าม rm -rf"),
                command: "go clean -modcache"))
        }
        return out
    }
}
