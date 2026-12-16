import Foundation
@testable import GuardCore

/// In-memory stand-in for networksetup / dscacheutil / killall.
final class FakeShell: Shell, @unchecked Sendable {
    var services: [String]
    var dns: [String: [String]]
    var listingOverride: String?
    var calls: [[String]] = []
    var psOutput = ""

    init(dns: [String: [String]], order: [String]? = nil) {
        self.dns = dns
        self.services = order ?? dns.keys.sorted()
    }

    var flushCount: Int { calls.filter { $0.first == "/usr/bin/dscacheutil" }.count }
    var setCalls: [[String]] { calls.filter { $0.count > 1 && $0[1] == "-setdnsservers" } }

    func run(_ executable: String, _ args: [String]) throws -> ShellResult {
        calls.append([executable] + args)
        if executable == "/bin/ps" { return ShellResult(status: 0, stdout: psOutput) }
        guard executable == "/usr/sbin/networksetup" else { return ShellResult(status: 0, stdout: "") }
        switch args.first {
        case "-listallnetworkservices":
            let listing = listingOverride
                ?? (["An asterisk (*) denotes that a network service is disabled."] + services).joined(separator: "\n") + "\n"
            return ShellResult(status: 0, stdout: listing)
        case "-getdnsservers":
            let s = args[1]
            let servers = dns[s] ?? []
            return ShellResult(status: 0, stdout: servers.isEmpty
                ? "There aren't any DNS Servers set on \(s).\n" : servers.joined(separator: "\n") + "\n")
        case "-setdnsservers":
            let rest = Array(args.dropFirst(2))
            dns[args[1]] = rest == ["Empty"] ? [] : rest
            if !services.contains(args[1]) { services.append(args[1]) }
            return ShellResult(status: 0, stdout: "")
        default:
            return ShellResult(status: 1, stdout: "")
        }
    }
}

func tempDir() -> URL {
    let u = FileManager.default.temporaryDirectory.appendingPathComponent("ng-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
    return u
}
