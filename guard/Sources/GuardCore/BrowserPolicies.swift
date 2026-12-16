import Foundation

/// Turns off browser DNS-over-HTTPS through root-owned preference files. Other keys are preserved.
public struct BrowserPolicies: Sendable {
    let firefoxPlist: URL
    let chromePlist: URL

    public init(firefoxPlist: URL, chromePlist: URL) {
        self.firefoxPlist = firefoxPlist; self.chromePlist = chromePlist
    }

    private var wanted: [(URL, [String: Any])] {
        [(firefoxPlist, ["EnterprisePoliciesEnabled": true,
                         "DNSOverHTTPS": ["Enabled": false, "Locked": true]]),
         (chromePlist, ["DnsOverHttpsMode": "off"])]
    }

    public func isApplied() -> Bool {
        wanted.allSatisfy { url, keys in
            let current = read(url)
            return keys.allSatisfy { k, v in (current[k] as? NSObject)?.isEqual(v) == true }
        }
    }

    public func apply() throws {
        for (url, keys) in wanted {
            var current = read(url)
            keys.forEach { current[$0.key] = $0.value }
            try write(current, to: url)
        }
    }

    public func remove() throws {
        for (url, keys) in wanted {
            var current = read(url)
            keys.keys.forEach { current.removeValue(forKey: $0) }
            if current.isEmpty { try? FileManager.default.removeItem(at: url) }
            else { try write(current, to: url) }
        }
    }

    private func read(_ url: URL) -> [String: Any] {
        guard let d = try? Data(contentsOf: url),
              let p = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any]
        else { return [:] }
        return p
    }

    private func write(_ dict: [String: Any], to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
            .write(to: url, options: .atomic)
    }
}
