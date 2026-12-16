import Foundation

/// Spotify may run 10 minutes per launch; the daemon then quits it.
public enum SpotifyLimit {
    public static let limitSeconds: TimeInterval = 600
    static let executableSuffix = "/Spotify.app/Contents/MacOS/Spotify"

    /// Parses `ps -axo pid=,etime=,comm=` and returns Spotify main processes running at least `limitSeconds`.
    public static func overdue(psOutput: String) -> [(pid: Int32, age: TimeInterval)] {
        psOutput.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, parts[2].hasSuffix(executableSuffix),
                  let pid = Int32(parts[0]), let age = elapsed(String(parts[1])), age >= limitSeconds
            else { return nil }
            return (pid, age)
        }
    }

    /// "[[dd-]hh:]mm:ss" -> seconds.
    static func elapsed(_ s: String) -> TimeInterval? {
        let dayParts = s.split(separator: "-")
        let days = dayParts.count == 2 ? Double(dayParts[0]) : 0
        let clock = (dayParts.last ?? "").split(separator: ":").map { Double($0) }
        guard let days, !clock.isEmpty, clock.count <= 3, clock.allSatisfy({ $0 != nil }) else { return nil }
        let secs = clock.reduce(0.0) { $0 * 60 + $1! }
        return days * 86_400 + secs
    }
}
