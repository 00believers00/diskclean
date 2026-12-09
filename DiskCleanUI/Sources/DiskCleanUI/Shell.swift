import Foundation

struct ShellResult {
    var status: Int32
    var out: String
    var err: String
}

/// เรียกโปรแกรมด้วย argument array เสมอ — ไม่เคยประกอบ path ลงใน command line ของ shell
enum Shell {
    static func runSync(_ exe: String, _ args: [String], cwd: String? = nil,
                        env extra: [String: String] = [:]) -> ShellResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        var env = ProcessInfo.processInfo.environment
        for (k, v) in extra { env[k] = v }
        p.environment = env
        let o = Pipe(), e = Pipe()
        p.standardOutput = o
        p.standardError = e
        p.standardInput = FileHandle.nullDevice

        final class Box: @unchecked Sendable { var data = Data() }
        let ob = Box(), eb = Box()
        let group = DispatchGroup()
        do { try p.run() } catch {
            return ShellResult(status: -1, out: "", err: L("Could not run \(exe) — \(error.localizedDescription)", "รันไม่ได้: \(exe) — \(error.localizedDescription)"))
        }
        group.enter()
        DispatchQueue.global().async { ob.data = o.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        group.enter()
        DispatchQueue.global().async { eb.data = e.fileHandleForReading.readDataToEndOfFile(); group.leave() }
        p.waitUntilExit()
        group.wait()
        return ShellResult(status: p.terminationStatus,
                           out: String(decoding: ob.data, as: UTF8.self),
                           err: String(decoding: eb.data, as: UTF8.self))
    }

    /// รันนอก main thread เสมอ
    static func run(_ exe: String, _ args: [String], cwd: String? = nil,
                    env: [String: String] = [:]) async -> ShellResult {
        await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .utility).async {
                cont.resume(returning: runSync(exe, args, cwd: cwd, env: env))
            }
        }
    }
}
