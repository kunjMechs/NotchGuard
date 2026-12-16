import Foundation

public enum Outcome: Equatable, Sendable { case ok, uninstall }
public enum EngineError: Error, Equatable { case notInstalled, alreadyInstalled, listFetchFailed, listTooSmall }

/// One daemon run. The only writer of state.json.
public struct Engine {
    public static let offWaitSeconds: Double = 86_400
    public static let gapSeconds: TimeInterval = 180
    public static let refreshInterval: TimeInterval = 7 * 86_400

    let paths: GuardPaths
    let shell: Shell
    let monotonic: Monotonic
    let systemTimes: SystemTimes
    let fetchList: () throws -> String

    public init(paths: GuardPaths, shell: Shell, monotonic: Monotonic, systemTimes: SystemTimes,
                fetchList: @escaping () throws -> String) {
        self.paths = paths; self.shell = shell; self.monotonic = monotonic
        self.systemTimes = systemTimes; self.fetchList = fetchList
    }

    var dns: NetworkDNS { NetworkDNS(shell: shell) }
    var policies: BrowserPolicies { BrowserPolicies(firefoxPlist: paths.firefoxPlist, chromePlist: paths.chromePlist) }
    var fm: FileManager { .default }
    var mark: ClockMark { ClockMark(bootSessionID: monotonic.bootSessionID, continuousNanos: monotonic.continuousNanos) }

    // MARK: install

    public func install(now: Date) throws {
        guard !fm.fileExists(atPath: paths.state.path), !fm.fileExists(atPath: paths.stateBackup.path)
        else { throw EngineError.alreadyInstalled }
        let domains = try fetchDomains()
        guard domains.count >= 1000 else { throw EngineError.listTooSmall }
        try fm.createDirectory(at: paths.support, withIntermediateDirectories: true)
        try fm.createDirectory(at: paths.requests, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
        try writeBlocklist(domains)
        var original: [String: [String]] = [:]
        for s in try dns.services() { original[s] = try dns.servers(for: s) }
        var st = GuardState(enabled: true, enabledSince: now, lastRunAt: now, listCount: domains.count,
                            listUpdatedAt: now, originalDNS: original, clock: mark)
        try enforce(&st, now: now, expected: true)
        try save(st)
    }

    // MARK: run

    public func runOnce(now: Date) throws -> Outcome {
        var st = try load(now: now)

        // A gap not explained by boot or sleep means the daemon was stopped: the streak restarts.
        if st.enabled {
            let lastAlive = max(st.lastRunAt, systemTimes.lastWake ?? .distantPast, systemTimes.boot)
            if now.timeIntervalSince(lastAlive) > Self.gapSeconds {
                st.enabledSince = now
                st.lastTamper = Tamper(at: now, kind: .daemonGap)
            }
        }

        // Count the off wait in continuous time, same boot only (time powered off doesn't count).
        let m = mark
        if var p = st.pending, let c = st.clock, c.bootSessionID == m.bootSessionID, m.continuousNanos >= c.continuousNanos {
            p.elapsedSeconds += Double(m.continuousNanos - c.continuousNanos) / 1e9
            st.pending = p
        }
        st.clock = m

        var expected = false
        let reqs = Requests.present(in: paths.requests)
        if reqs.contains(.cancel) {
            st.pending = nil
        } else if reqs.contains(.uninstall) {
            if st.pending?.kind != .uninstall { st.pending = Pending(kind: .uninstall, firstSeenAt: now, elapsedSeconds: 0) }
        } else if reqs.contains(.off), st.enabled {
            if st.pending?.kind != .off { st.pending = Pending(kind: .off, firstSeenAt: now, elapsedSeconds: 0) }
        }
        if reqs.contains(.on), !st.enabled {
            st.enabled = true; st.enabledSince = now; st.offAt = nil; expected = true
        }
        reqs.forEach { Requests.clear($0, in: paths.requests) }

        if let p = st.pending, p.elapsedSeconds >= Self.offWaitSeconds {
            try disableAll(st)
            st.enabled = false; st.offAt = now; st.pending = nil; st.lastRunAt = now
            try save(st)
            return p.kind == .uninstall ? .uninstall : .ok
        }

        if st.enabled {
            if now.timeIntervalSince(st.listUpdatedAt) >= Self.refreshInterval, refresh(&st, now: now) { expected = true }
            try enforce(&st, now: now, expected: expected)
            limitSpotify()
        }
        st.lastRunAt = now
        try save(st)
        return .ok
    }

    /// Removes the hosts block, restores DNS as recorded at install ([] or unknown -> automatic), removes policies.
    public func disableAll(_ st: GuardState) throws {
        let hosts = (try? String(contentsOf: paths.hosts, encoding: .utf8)) ?? ""
        let cleaned = HostsBlock.removing(from: hosts)
        if cleaned != hosts { try writeAtomic(Data(cleaned.utf8), to: paths.hosts) }
        for s in try dns.services() { try dns.set(st.originalDNS[s] ?? [], for: s) }
        try policies.remove()
        try dns.flushCache()
    }

    // MARK: helpers

    /// Quits Spotify once it has run 10 minutes (TERM first; KILL if it is still there 2 minutes later).
    private func limitSpotify() {
        guard let ps = try? shell.run("/bin/ps", ["-axo", "pid=,etime=,comm="]) else { return }
        for p in SpotifyLimit.overdue(psOutput: ps.stdout) {
            let signal = p.age >= SpotifyLimit.limitSeconds + 120 ? "-KILL" : "-TERM"
            _ = try? shell.run("/bin/kill", [signal, String(p.pid)])
        }
    }

    private func enforce(_ st: inout GuardState, now: Date, expected: Bool) throws {
        var flush = false
        func tamper(_ k: TamperKind) { if !expected { st.lastTamper = Tamper(at: now, kind: k) } }

        let block = HostsBlock.render(domains: readBlocklist() + DoH.blockedHosts)
        let hosts = (try? String(contentsOf: paths.hosts, encoding: .utf8)) ?? ""
        if !HostsBlock.contains(block, in: hosts) {
            try writeAtomic(Data(HostsBlock.applying(block, to: hosts).utf8), to: paths.hosts)
            flush = true; tamper(.hosts)
        }

        let filter = Set(NetworkDNS.filter)
        for s in try dns.services() {
            let cur = try dns.servers(for: s)
            // A service first seen already filtered (e.g. after a state rebuild) restores to automatic.
            if st.originalDNS[s] == nil { st.originalDNS[s] = Set(cur) == filter ? [] : cur }
            if Set(cur) != filter {
                try dns.set(NetworkDNS.filter, for: s)
                flush = true; tamper(.dns)
            }
        }

        if !policies.isApplied() { try policies.apply(); tamper(.browserPolicy) }
        if flush { try dns.flushCache() }
    }

    /// Returns true when a new list was accepted.
    private func refresh(_ st: inout GuardState, now: Date) -> Bool {
        if let d = try? fetchDomains(), Blocklist.acceptRefresh(oldCount: st.listCount, newCount: d.count),
           (try? writeBlocklist(d)) != nil {
            st.listCount = d.count; st.listUpdatedAt = now
            return true
        }
        log("blocklist refresh rejected or failed; keeping \(st.listCount) domains")
        // Retry in a day instead of every run.
        st.listUpdatedAt = now.addingTimeInterval(-Self.refreshInterval + 86_400)
        return false
    }

    private func fetchDomains() throws -> [String] {
        guard let text = try? fetchList() else { throw EngineError.listFetchFailed }
        return Blocklist.parse(text)
    }

    private func readBlocklist() -> [String] {
        ((try? String(contentsOf: paths.blocklist, encoding: .utf8)) ?? "")
            .split(separator: "\n").map(String.init)
    }

    private func writeBlocklist(_ domains: [String]) throws {
        try writeAtomic(Data((domains.joined(separator: "\n") + "\n").utf8), to: paths.blocklist)
    }

    private func load(now: Date) throws -> GuardState {
        for url in [paths.state, paths.stateBackup] {
            if let d = try? Data(contentsOf: url), let s = try? GuardState.decode(d) { return s }
        }
        guard fm.fileExists(atPath: paths.state.path) || fm.fileExists(atPath: paths.stateBackup.path)
        else { throw EngineError.notInstalled }
        log("state.json and backup unreadable; rebuilding an enabled state")
        return GuardState(enabled: true, enabledSince: now, lastRunAt: now, listCount: readBlocklist().count,
                          listUpdatedAt: now, originalDNS: [:])
    }

    private func save(_ st: GuardState) throws {
        if fm.fileExists(atPath: paths.state.path) {
            try? fm.removeItem(at: paths.stateBackup)
            try? fm.copyItem(at: paths.state, to: paths.stateBackup)
        }
        try writeAtomic(try st.encoded(), to: paths.state)
    }

    private func writeAtomic(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: url.path)
    }

    private func log(_ s: String) { FileHandle.standardError.write(Data("[notchguardd] \(s)\n".utf8)) }
}
