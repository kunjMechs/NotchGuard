import Foundation

public enum PendingKind: String, Codable, Sendable { case off, uninstall }
public enum TamperKind: String, Codable, Sendable { case hosts, dns, browserPolicy, daemonGap }

public struct Pending: Codable, Equatable, Sendable {
    public var kind: PendingKind
    public var firstSeenAt: Date
    public var elapsedSeconds: Double
    public init(kind: PendingKind, firstSeenAt: Date, elapsedSeconds: Double) {
        self.kind = kind; self.firstSeenAt = firstSeenAt; self.elapsedSeconds = elapsedSeconds
    }
}

public struct Tamper: Codable, Equatable, Sendable {
    public var at: Date
    public var kind: TamperKind
    public init(at: Date, kind: TamperKind) { self.at = at; self.kind = kind }
}

public struct ClockMark: Codable, Equatable, Sendable {
    public var bootSessionID: String
    public var continuousNanos: UInt64
    public init(bootSessionID: String, continuousNanos: UInt64) {
        self.bootSessionID = bootSessionID; self.continuousNanos = continuousNanos
    }
}

/// Written only by notchguardd; read by notchguardctl and the notch app. Never holds domain names.
public struct GuardState: Codable, Equatable, Sendable {
    public var schemaVersion: Int
    public var enabled: Bool
    public var enabledSince: Date
    public var pending: Pending?
    public var offAt: Date?
    public var lastRunAt: Date
    public var lastTamper: Tamper?
    public var listCount: Int
    public var listUpdatedAt: Date
    /// service -> DNS servers at install time; [] means automatic (DHCP).
    public var originalDNS: [String: [String]]
    public var clock: ClockMark?

    public init(schemaVersion: Int = 1, enabled: Bool, enabledSince: Date, pending: Pending? = nil,
                offAt: Date? = nil, lastRunAt: Date, lastTamper: Tamper? = nil, listCount: Int,
                listUpdatedAt: Date, originalDNS: [String: [String]], clock: ClockMark? = nil) {
        self.schemaVersion = schemaVersion; self.enabled = enabled; self.enabledSince = enabledSince
        self.pending = pending; self.offAt = offAt; self.lastRunAt = lastRunAt; self.lastTamper = lastTamper
        self.listCount = listCount; self.listUpdatedAt = listUpdatedAt; self.originalDNS = originalDNS
        self.clock = clock
    }

    public static func decode(_ data: Data) throws -> GuardState {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(GuardState.self, from: data)
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try e.encode(self)
    }
}
