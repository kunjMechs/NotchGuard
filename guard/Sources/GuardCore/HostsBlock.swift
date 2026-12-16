import Foundation

/// The managed section of /etc/hosts. Lines outside the markers are never changed.
public enum HostsBlock {
    public static let begin = "# >>> NotchGuard"
    public static let end = "# <<< NotchGuard"

    public static func render(domains: [String]) -> String {
        ([begin] + domains.map { "0.0.0.0 \($0)" } + [end]).joined(separator: "\n") + "\n"
    }

    /// Removes every existing block, then appends `block`.
    // shortcut: a file without a final newline gets one before the block; harmless for /etc/hosts.
    public static func applying(_ block: String, to hosts: String) -> String {
        let base = removing(from: hosts)
        let sep = base.isEmpty || base.hasSuffix("\n") ? "" : "\n"
        return base + sep + block
    }

    public static func removing(from hosts: String) -> String {
        var out: [Substring] = []
        var inBlock = false
        for line in hosts.split(separator: "\n", omittingEmptySubsequences: false) {
            if !inBlock, isMarker(line, begin) { inBlock = true; continue }
            if inBlock {
                if isMarker(line, end) { inBlock = false }
                continue
            }
            out.append(line)
        }
        if inBlock { out.append("") } // unterminated block ran to EOF: keep the final newline
        return out.joined(separator: "\n")
    }

    /// True only if the exact block appears once and no other block exists.
    public static func contains(_ block: String, in hosts: String) -> Bool {
        hosts.components(separatedBy: block).count == 2
            && hosts.components(separatedBy: begin).count == 2
    }

    private static func isMarker(_ line: Substring, _ marker: String) -> Bool {
        line.trimmingCharacters(in: .whitespacesAndNewlines) == marker
    }
}
