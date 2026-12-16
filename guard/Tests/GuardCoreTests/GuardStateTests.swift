import Testing
import Foundation
@testable import GuardCore

@Test func roundTripKeepsEveryField() throws {
    let t = Date(timeIntervalSince1970: 1_800_000_000)
    let original = GuardState(
        schemaVersion: 1, enabled: true, enabledSince: t,
        pending: Pending(kind: .off, firstSeenAt: t, elapsedSeconds: 3600.5),
        offAt: t, lastRunAt: t, lastTamper: Tamper(at: t, kind: .dns),
        listCount: 76843, listUpdatedAt: t,
        originalDNS: ["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]],
        clock: ClockMark(bootSessionID: "abc", continuousNanos: 42))
    let data = try original.encoded()
    #expect(try GuardState.decode(data) == original)
    #expect(String(decoding: data, as: UTF8.self).contains("\"schemaVersion\" : 1"))
}
