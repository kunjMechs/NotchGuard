import Testing
import Foundation
@testable import GuardCore

let psSample = """
  101      09:59 /Applications/Spotify.app/Contents/MacOS/Spotify
  102      10:00 /Applications/Spotify.app/Contents/Frameworks/Spotify Helper.app/Contents/MacOS/Spotify Helper
  103   01:02:03 /Applications/Spotify.app/Contents/MacOS/Spotify
  104 2-00:00:01 /Applications/Safari.app/Contents/MacOS/Safari
"""

@Test func spotifyOverdueOnlyMainProcessPastTenMinutes() {
    let o = SpotifyLimit.overdue(psOutput: psSample)
    #expect(o.map(\.pid) == [103])
    #expect(o.first?.age == 3723)
    #expect(SpotifyLimit.overdue(psOutput: "  7 10:00 /Applications/Spotify.app/Contents/MacOS/Spotify").map(\.pid) == [7])
    #expect(SpotifyLimit.elapsed("2-00:00:01") == 172_801)
}

@Test func engineQuitsOverdueSpotifyWhileEnabled() throws {
    let r = try Rig.installed()
    r.shell.psOutput = "  101 09:59 /Applications/Spotify.app/Contents/MacOS/Spotify\n  105 10:30 /Applications/Spotify.app/Contents/MacOS/Spotify"
    try r.run(t0 + 60)
    #expect(r.shell.calls.contains(["/bin/kill", "-TERM", "105"]))
    #expect(!r.shell.calls.contains { $0.first == "/bin/kill" && $0.last == "101" })
    r.shell.psOutput = psSample   // 103 has run 1 h: past the grace period
    try r.run(t0 + 120)
    #expect(r.shell.calls.contains(["/bin/kill", "-KILL", "103"]))
}

@Test func matcherBlocksDomainAndSubdomainsOnly() {
    let m = BlockMatcher(domains: ["bad.example"])
    #expect(m.isBlocked("https://bad.example/x"))
    #expect(m.isBlocked("https://www.bad.example/watch?v=1"))
    #expect(!m.isBlocked("https://notbad.example/"))
    #expect(!m.isBlocked("chrome://newtab/"))
    #expect(!m.isBlocked(""))
    #expect(!m.isBlocked("https://example/"))
}
