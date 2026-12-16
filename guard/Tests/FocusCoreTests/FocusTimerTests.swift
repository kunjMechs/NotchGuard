import Testing
import Foundation
@testable import FocusCore

@Test func timerEndsExactlyOnce() {
    var t = FocusTimer()
    t.start(minutes: 25, now: now)
    let a = t.tick(now: now + 1499), b = t.tick(now: now + 1500), c = t.tick(now: now + 1501)
    #expect(!a && b && !c)
    #expect(!t.isRunning)
}

@Test func remainingNeverNegative() {
    var t = FocusTimer()
    #expect(t.remaining(now: now) == nil)
    t.start(minutes: 25, now: now)
    #expect(t.remaining(now: now + 9999) == 0)
    #expect(t.remaining(now: now + 60) == 1440)
}

@Test func spotifyRuleExactMatch() {
    #expect(SpotifyRule.shouldQuit(bundleID: "com.spotify.client", roundRunning: true))
    #expect(!SpotifyRule.shouldQuit(bundleID: "com.spotify.client.helper", roundRunning: true))
    #expect(!SpotifyRule.shouldQuit(bundleID: "com.spotify.client", roundRunning: false))
    #expect(!SpotifyRule.shouldQuit(bundleID: nil, roundRunning: true))
}
