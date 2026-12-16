import Foundation

public enum GuardError: Error, Equatable { case command(String) }

public struct NetworkDNS: Sendable {
    /// Cloudflare for Families: blocks malware and adult content.
    public static let filter = ["1.1.1.3", "1.0.0.3", "2606:4700:4700::1113", "2606:4700:4700::1003"]
    static let tool = "/usr/sbin/networksetup"

    let shell: Shell
    public init(shell: Shell) { self.shell = shell }

    public func services() throws -> [String] {
        let r = try shell.run(Self.tool, ["-listallnetworkservices"])
        guard r.status == 0 else { throw GuardError.command("listallnetworkservices") }
        return r.stdout.split(separator: "\n").dropFirst()
            .map { $0.hasPrefix("*") ? String($0.dropFirst()) : String($0) }
            .filter { !$0.isEmpty }
    }

    /// [] means automatic (DHCP).
    public func servers(for service: String) throws -> [String] {
        let r = try shell.run(Self.tool, ["-getdnsservers", service])
        guard r.status == 0 else { throw GuardError.command("getdnsservers \(service)") }
        if r.stdout.hasPrefix("There aren't any DNS Servers set") { return [] }
        return r.stdout.split(whereSeparator: \.isNewline).map(String.init)
    }

    public func set(_ servers: [String], for service: String) throws {
        let r = try shell.run(Self.tool, ["-setdnsservers", service] + (servers.isEmpty ? ["Empty"] : servers))
        guard r.status == 0 else { throw GuardError.command("setdnsservers \(service)") }
    }

    public func flushCache() throws {
        _ = try shell.run("/usr/bin/dscacheutil", ["-flushcache"])
        _ = try shell.run("/usr/bin/killall", ["-HUP", "mDNSResponder"])
    }
}
