import Testing
import Foundation
@testable import GuardCore

let t0 = ISO8601DateFormatter().date(from: "2026-12-16T10:00:00Z")!
let day: TimeInterval = 86_400

func listText(_ n: Int) -> String { (0..<n).map { "0.0.0.0 site\($0).example" }.joined(separator: "\n") }

final class FakeMonotonic: Monotonic, @unchecked Sendable {
    var bootSessionID = "A"
    var continuousNanos: UInt64 = 0
    func advance(_ s: Double) { continuousNanos += UInt64(s * 1e9) }
}

final class Rig {
    let paths = GuardPaths(root: tempDir())
    let shell = FakeShell(dns: ["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]], order: ["Wi-Fi", "USB 10/100/1000 LAN"])
    let mono = FakeMonotonic()
    var times = SystemTimes(boot: t0 - 7200, lastWake: nil)
    var list = listText(1200)
    let userHosts = "127.0.0.1\tlocalhost\n255.255.255.255\tbroadcasthost\n"

    init() {
        try! FileManager.default.createDirectory(at: paths.hosts.deletingLastPathComponent(), withIntermediateDirectories: true)
        try! userHosts.write(to: paths.hosts, atomically: true, encoding: .utf8)
    }
    var engine: Engine { Engine(paths: paths, shell: shell, monotonic: mono, systemTimes: times, fetchList: { self.list }) }
    var state: GuardState { try! GuardState.decode(Data(contentsOf: paths.state)) }
    var hosts: String { try! String(contentsOf: paths.hosts, encoding: .utf8) }
    var blocked: Bool { hosts.contains(HostsBlock.begin) && hosts.contains("0.0.0.0 site0.example") }
    func request(_ k: RequestKind) { try! Requests.write(k, in: paths.requests) }
    func edit(_ f: (inout GuardState) -> Void) { var s = state; f(&s); try! s.encoded().write(to: paths.state) }
    @discardableResult func run(_ at: Date) throws -> Outcome { try engine.runOnce(now: at) }
    static func installed() throws -> Rig { let r = Rig(); try r.engine.install(now: t0); return r }
}

@Test func installBlocksAndRecordsOriginalDNS() throws {
    let r = try Rig.installed()
    #expect(r.blocked && r.hosts.contains("0.0.0.0 dns.google") && r.hosts.hasPrefix(r.userHosts))
    #expect(r.shell.dns.values.allSatisfy { $0 == NetworkDNS.filter })
    #expect(r.state.originalDNS == ["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]])
    #expect(r.state.lastTamper == nil && r.state.enabled && r.state.listCount == 1200)
    let perms = try FileManager.default.attributesOfItem(atPath: r.paths.requests.path)[.posixPermissions] as? Int
    #expect(perms == 0o700)
}

@Test func installTwiceThrowsAlreadyInstalled() throws {
    let r = try Rig.installed()
    #expect(throws: EngineError.alreadyInstalled) { try r.engine.install(now: t0) }
}

@Test func installRejectsTinyList() {
    let r = Rig(); r.list = "<html>error</html>"
    #expect(throws: EngineError.listTooSmall) { try r.engine.install(now: t0) }
}

@Test func editedHostsIsRestoredAndFlagged() throws {
    let r = try Rig.installed()
    try r.hosts.replacingOccurrences(of: "0.0.0.0 site5.example\n", with: "").write(to: r.paths.hosts, atomically: true, encoding: .utf8)
    let flushes = r.shell.flushCount
    try r.run(t0 + 60)
    #expect(r.hosts.contains("0.0.0.0 site5.example") && r.hosts.hasPrefix(r.userHosts))
    #expect(r.state.lastTamper?.kind == .hosts)
    #expect(r.shell.flushCount == flushes + 1)
}

@Test func changedDNSIsRestoredAndFlagged() throws {
    let r = try Rig.installed()
    r.shell.dns["Wi-Fi"] = ["8.8.8.8"]
    try r.run(t0 + 60)
    #expect(r.shell.dns["Wi-Fi"] == NetworkDNS.filter)
    #expect(r.state.lastTamper?.kind == .dns)
}

@Test func cleanRunChangesNothing() throws {
    let r = try Rig.installed()
    let sets = r.shell.setCalls.count
    try r.run(t0 + 60)
    #expect(r.shell.setCalls.count == sets && r.state.lastTamper == nil)
}

@Test func newServiceGetsOriginalRecordedBeforeOverride() throws {
    let r = try Rig.installed()
    r.shell.dns["iPhone USB"] = ["172.20.10.1"]; r.shell.services.append("iPhone USB")
    try r.run(t0 + 60)
    #expect(r.state.originalDNS["iPhone USB"] == ["172.20.10.1"])
    #expect(r.shell.dns["iPhone USB"] == NetworkDNS.filter)
}

@Test func offUnder24hKeepsBlocking() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(day - 1); try r.run(t0 + 60 + day - 1)
    #expect(r.state.enabled && r.blocked)
    #expect(r.state.pending?.kind == .off)
}

@Test func offAt24hDisablesAndRestores() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(day); let out = try r.run(t0 + 60 + day)
    #expect(out == .ok)
    #expect(!r.state.enabled && !r.blocked && r.state.offAt != nil && r.state.pending == nil)
    #expect(r.hosts == r.userHosts)
    #expect(r.shell.setCalls.contains(["/usr/sbin/networksetup", "-setdnsservers", "Wi-Fi", "Empty"]))
    #expect(r.shell.dns["USB 10/100/1000 LAN"] == ["192.168.1.1"])
    #expect(!BrowserPolicies(firefoxPlist: r.paths.firefoxPlist, chromePlist: r.paths.chromePlist).isApplied())
}

@Test func wallClockJumpDoesNotShortenWait() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(60); try r.run(t0 + 3 * day)
    #expect(r.state.enabled && r.blocked)
    #expect(abs((r.state.pending?.elapsedSeconds ?? -1) - 60) < 0.01)
}

@Test func rebootKeepsElapsedAndAddsNoDowntime() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(36_000); try r.run(t0 + 36_060)
    r.mono.bootSessionID = "B"; r.mono.continuousNanos = 5_000_000_000
    try r.run(t0 + 50_000)
    #expect(abs((r.state.pending?.elapsedSeconds ?? -1) - 36_000) < 0.01)
    r.mono.advance(100); try r.run(t0 + 50_100)
    #expect(abs((r.state.pending?.elapsedSeconds ?? -1) - 36_100) < 0.01)
}

@Test func cancelClearsPending() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.request(.cancel); try r.run(t0 + 120)
    #expect(r.state.pending == nil)
    r.mono.advance(2 * day); try r.run(t0 + 2 * day)
    #expect(r.state.enabled && r.blocked)
}

@Test func uninstallAfter24hReturnsUninstall() throws {
    let r = try Rig.installed()
    r.request(.uninstall); try r.run(t0 + 60)
    r.mono.advance(day); #expect(try r.run(t0 + day + 60) == .uninstall)
    #expect(!r.blocked)
}

@Test func onAfterOffReenablesAndRestartsStreak() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(day); try r.run(t0 + day + 60)
    let tamperBefore = r.state.lastTamper
    let tOn = t0 + day + 120
    r.request(.on); try r.run(tOn)
    #expect(r.state.enabled && r.state.enabledSince == tOn && r.blocked)
    #expect(r.state.lastTamper == tamperBefore)
}

@Test func unexplainedGapResetsStreak() throws {
    let r = try Rig.installed()
    r.times = SystemTimes(boot: t0 - 7200, lastWake: t0 - 3600)
    try r.run(t0 + 600)
    #expect(r.state.enabledSince == t0 + 600 && r.state.lastTamper?.kind == .daemonGap)
}

@Test func sleepGapKeepsStreak() throws {
    let r = try Rig.installed()
    r.times = SystemTimes(boot: t0 - 7200, lastWake: t0 + 590)
    try r.run(t0 + 600)
    #expect(r.state.enabledSince == t0 && r.state.lastTamper == nil)
}

@Test func corruptStateFallsBackToBackupAndKeepsBlocking() throws {
    let r = try Rig.installed()
    try r.run(t0 + 60)   // creates .bak
    try Data("{".utf8).write(to: r.paths.state)
    try r.run(t0 + 120)
    #expect(r.state.enabled && r.blocked && r.state.enabledSince == t0)
    try Data("{".utf8).write(to: r.paths.state); try Data("{".utf8).write(to: r.paths.stateBackup)
    try r.run(t0 + 180)
    #expect(r.state.enabled && r.blocked && r.state.enabledSince == t0 + 180)
}

@Test func badRefreshKeepsOldList() throws {
    let r = try Rig.installed()
    r.edit { $0.listUpdatedAt = t0 - 8 * day }
    let before = r.hosts
    r.list = "<html><body>500</body></html>"
    try r.run(t0 + 60)
    #expect(r.state.listCount == 1200 && r.hosts == before)
}

@Test func goodRefreshAppliesWithoutTamper() throws {
    let r = try Rig.installed()
    r.edit { $0.listUpdatedAt = t0 - 8 * day }
    r.list = listText(1250)
    try r.run(t0 + 60)
    #expect(r.state.listCount == 1250 && r.hosts.contains("0.0.0.0 site1249.example"))
    #expect(r.state.lastTamper == nil)
}

@Test func disabledTouchesNothing() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(day); try r.run(t0 + day + 60)
    r.shell.dns["Wi-Fi"] = ["8.8.8.8"]
    let sets = r.shell.setCalls.count, hosts = r.hosts
    try r.run(t0 + day + 120)
    #expect(r.shell.setCalls.count == sets && r.hosts == hosts)
}

@Test func offIgnoredWhileDisabled() throws {
    let r = try Rig.installed()
    r.request(.off); try r.run(t0 + 60)
    r.mono.advance(day); try r.run(t0 + day + 60)
    r.request(.off); try r.run(t0 + day + 120)
    #expect(r.state.pending == nil)
}

@Test func notInstalledThrows() {
    #expect(throws: EngineError.notInstalled) { try Rig().run(t0) }
}
