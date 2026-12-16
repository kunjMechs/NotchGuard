import Foundation
import Darwin

/// Clock for the 24 h off wait. Ignores the wall clock, so changing the date can't shorten it.
public protocol Monotonic: Sendable {
    var bootSessionID: String { get }
    var continuousNanos: UInt64 { get }
}

public struct SystemMonotonic: Monotonic {
    public init() {}
    public var bootSessionID: String { sysctlString("kern.bootsessionuuid") ?? "unknown" }
    public var continuousNanos: UInt64 {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return mach_continuous_time() * UInt64(tb.numer) / UInt64(tb.denom)
    }
}

public struct SystemTimes: Sendable {
    public var boot: Date
    public var lastWake: Date?
    public init(boot: Date, lastWake: Date?) { self.boot = boot; self.lastWake = lastWake }

    public static func current() -> SystemTimes {
        SystemTimes(boot: sysctlTime("kern.boottime") ?? .distantPast, lastWake: sysctlTime("kern.waketime"))
    }
}

func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var buf = [CChar](repeating: 0, count: size)
    guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
    return String(cString: buf)
}

func sysctlTime(_ name: String) -> Date? {
    var tv = timeval()
    var size = MemoryLayout<timeval>.size
    guard sysctlbyname(name, &tv, &size, nil, 0) == 0, tv.tv_sec > 0 else { return nil }
    return Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1e6)
}
