import Foundation
import GuardCore

let paths = GuardPaths(root: URL(fileURLWithPath: "/"))
let usage = "usage: notchguardctl status | sudo notchguardctl on|off|uninstall|cancel"

func fail(_ s: String) -> Never { FileHandle.standardError.write(Data((s + "\n").utf8)); exit(1) }

func status() {
    guard let d = try? Data(contentsOf: paths.state) else { fail("NotchGuard is not installed.") }
    guard let s = try? GuardState.decode(d) else { fail("state.json is unreadable; the daemon will rebuild it.") }
    let now = Date()
    print("enabled: \(s.enabled)")
    if s.enabled { print("clean: \(Int(now.timeIntervalSince(s.enabledSince) / 86_400)) days") }
    if let p = s.pending {
        let left = max(0, Engine.offWaitSeconds - p.elapsedSeconds) / 3600
        print("pending: \(p.kind.rawValue), \(String(format: "%.1f", left)) hours of Mac time left")
    }
    if let t = s.lastTamper { print("last tamper: \(t.kind.rawValue) at \(t.at)") }
    print("domains: \(s.listCount)  last run: \(Int(now.timeIntervalSince(s.lastRunAt))) s ago")
}

let args = Array(CommandLine.arguments.dropFirst())
guard args.count == 1 else { fail(usage) }
if args[0] == "status" { status(); exit(0) }
guard let kind = RequestKind(rawValue: args[0]) else { fail(usage) }
guard geteuid() == 0 else { fail("run with sudo") }
guard FileManager.default.fileExists(atPath: paths.requests.path) else {
    fail("NotchGuard is not installed. Run guard/install/install.sh with sudo.")
}
do { try Requests.write(kind, in: paths.requests) } catch { fail("could not save request: \(error)") }
_ = try? ProcessShell().run("/bin/launchctl", ["kickstart", "-k", "system/com.kunj.notchguard"])
switch kind {
case .off, .uninstall:
    print("Request saved. Blocking stays on for 24 hours of Mac time; \"sudo notchguardctl cancel\" stops the request.")
case .cancel: print("Pending request cancelled.")
case .on: print("Blocking is on.")
}
