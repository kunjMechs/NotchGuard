import Foundation
import GuardCore

public enum StateRead: Sendable { case missing, unreadable, ok(GuardState) }

public struct GuardStatusDisplay: Equatable, Sendable {
    public enum Headline: Equatable, Sendable {
        case clean(days: Int), offPending(kind: PendingKind, remaining: TimeInterval), off, notInstalled, unknown, daemonDown
    }
    public var headline: Headline
    public var tamperWarning: Bool
    public init(headline: Headline, tamperWarning: Bool) {
        self.headline = headline; self.tamperWarning = tamperWarning
    }
    public var needsAttention: Bool {
        switch headline {
        case .daemonDown, .unknown, .offPending: return true
        default: return tamperWarning
        }
    }

    /// Notch copy. Never contains domain names.
    public var text: String {
        switch headline {
        case .clean(let d): return "Clean · \(d) \(d == 1 ? "day" : "days")"
        case .offPending(let kind, let remaining):
            let m = Int(remaining) / 60
            return "\(kind == .uninstall ? "Uninstall" : "Off") in \(String(format: "%02d:%02d", m / 60, m % 60))"
        case .off: return "Blocker off"
        case .notInstalled: return "Blocker not installed"
        case .unknown: return "Blocker status unknown"
        case .daemonDown: return "Blocker not running"
        }
    }
}

public enum GuardStatusPresenter {
    public static func display(_ read: StateRead, now: Date, awakeSince: Date) -> GuardStatusDisplay {
        guard case .ok(let s) = read else {
            if case .missing = read { return GuardStatusDisplay(headline: .notInstalled, tamperWarning: false) }
            return GuardStatusDisplay(headline: .unknown, tamperWarning: false)
        }
        let tamper = s.lastTamper.map { now.timeIntervalSince($0.at) < 86_400 } ?? false
        let sinceRun = now.timeIntervalSince(s.lastRunAt)
        let headline: GuardStatusDisplay.Headline
        if s.enabled, sinceRun > Engine.gapSeconds, now.timeIntervalSince(awakeSince) > Engine.gapSeconds {
            headline = .daemonDown
        } else if let p = s.pending {
            headline = .offPending(kind: p.kind, remaining: max(0, Engine.offWaitSeconds - p.elapsedSeconds - sinceRun))
        } else if !s.enabled {
            headline = .off
        } else {
            headline = .clean(days: Int((now.timeIntervalSince(s.enabledSince) / 86_400).rounded(.down)))
        }
        return GuardStatusDisplay(headline: headline, tamperWarning: tamper)
    }
}
