import Foundation

/// Decides whether a browser tab's URL is on the blocklist (the domain or any parent domain).
public struct BlockMatcher: Sendable {
    let domains: Set<String>
    public init<S: Sequence>(domains: S) where S.Element == String { self.domains = Set(domains) }

    public func isBlocked(_ urlString: String) -> Bool {
        guard let host = URL(string: urlString)?.host?.lowercased() else { return false }
        var labels = host.split(separator: ".")
        while labels.count >= 2 {
            if domains.contains(labels.joined(separator: ".")) { return true }
            labels.removeFirst()
        }
        return false
    }
}
