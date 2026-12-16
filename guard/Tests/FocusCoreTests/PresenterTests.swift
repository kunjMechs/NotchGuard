import Testing
import Foundation
import GuardCore
@testable import FocusCore

let now = ISO8601DateFormatter().date(from: "2026-12-20T10:00:00Z")!
let day: TimeInterval = 86_400

func st(enabled: Bool = true, since: TimeInterval = -3 * day, lastRun: TimeInterval = -30,
        pending: Pending? = nil, tamperAgo: TimeInterval? = nil) -> StateRead {
    .ok(GuardState(enabled: enabled, enabledSince: now + since, pending: pending, lastRunAt: now + lastRun,
                   lastTamper: tamperAgo.map { Tamper(at: now - $0, kind: .dns) }, listCount: 1,
                   listUpdatedAt: now, originalDNS: [:]))
}
func show(_ r: StateRead, awake: TimeInterval = -3600) -> GuardStatusDisplay {
    GuardStatusPresenter.display(r, now: now, awakeSince: now + awake)
}

@Test func cleanDaysFloor() {
    #expect(show(st(since: -2.9 * day)).headline == .clean(days: 2))
    #expect(show(st(since: -2.9 * day)).text == "Clean · 2 days")
    #expect(!show(st()).needsAttention)
}

@Test func staleButJustWokeIsNotDaemonDown() {
    #expect(show(st(lastRun: -600), awake: -30).headline == .clean(days: 3))
}

@Test func staleWhileAwakeIsDaemonDown() {
    let d = show(st(lastRun: -600))
    #expect(d.headline == .daemonDown && d.needsAttention && d.text == "Blocker not running")
}

@Test func pendingRemaining() {
    let d = show(st(lastRun: -60, pending: Pending(kind: .off, firstSeenAt: now, elapsedSeconds: 82_800)))
    #expect(d.headline == .offPending(kind: .off, remaining: 3540))
    #expect(d.text == "Off in 00:59")
}

@Test func unreadableIsUnknownNeverClean() {
    let d = show(.unreadable)
    #expect(d.headline == .unknown && d.needsAttention)
}

@Test func missingIsNotInstalled() { #expect(show(.missing).headline == .notInstalled) }

@Test func disabledIsOff() { #expect(show(st(enabled: false, lastRun: -9999)).headline == .off) }

@Test func tamperWarningWindow() {
    #expect(show(st(tamperAgo: 23 * 3600)).tamperWarning)
    #expect(!show(st(tamperAgo: 25 * 3600)).tamperWarning)
}
