public enum SpotifyRule {
    public static let bundleID = "com.spotify.client"
    /// Exact match only: Spotify's helper processes are left alone.
    public static func shouldQuit(bundleID: String?, roundRunning: Bool) -> Bool {
        roundRunning && bundleID == Self.bundleID
    }
}
