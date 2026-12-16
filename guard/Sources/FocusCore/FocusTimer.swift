import Foundation

public struct FocusTimer: Equatable, Sendable {
    public static let presetMinutes = [25, 50]
    public enum Phase: Equatable, Sendable { case idle, running(endsAt: Date) }

    public private(set) var phase: Phase = .idle
    public init() {}

    public var isRunning: Bool { phase != .idle }

    public mutating func start(minutes: Int, now: Date) {
        phase = .running(endsAt: now.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    public mutating func stop() { phase = .idle }

    /// True exactly once: on the tick that ends the round.
    public mutating func tick(now: Date) -> Bool {
        guard case .running(let end) = phase, now >= end else { return false }
        phase = .idle
        return true
    }

    public func remaining(now: Date) -> TimeInterval? {
        guard case .running(let end) = phase else { return nil }
        return max(0, end.timeIntervalSince(now))
    }
}
