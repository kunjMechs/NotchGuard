import Foundation

public enum Blocklist {
    public static let sourceURL = URL(string: "https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn-only/hosts")!

    private static let skip: Set<String> = ["0.0.0.0", "localhost", "localhost.localdomain", "local", "broadcasthost"]
    private static let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789.-_")

    /// Keeps only well-formed "0.0.0.0 <domain>" entries: lowercased, deduped, source order.
    public static func parse(_ text: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first ?? ""
            let parts = line.split(whereSeparator: \.isWhitespace)
            guard parts.count >= 2, parts[0] == "0.0.0.0" else { continue }
            let d = parts[1].lowercased()
            guard !skip.contains(d), d.contains("."),
                  d.unicodeScalars.allSatisfy(allowed.contains), seen.insert(d).inserted else { continue }
            out.append(d)
        }
        return out
    }

    /// A refresh may not shrink the list by more than 20% (guards against broken downloads).
    public static func acceptRefresh(oldCount: Int, newCount: Int) -> Bool {
        newCount > 0 && Double(newCount) >= (0.8 * Double(oldCount)).rounded(.up)
    }
}
