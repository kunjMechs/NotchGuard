import Foundation

/// Requests are empty files named after the kind, in a root-only folder, written by notchguardctl.
public enum RequestKind: String, CaseIterable, Sendable { case on, off, uninstall, cancel }

public enum Requests {
    public static func present(in dir: URL) -> Set<RequestKind> {
        Set(RequestKind.allCases.filter {
            FileManager.default.fileExists(atPath: dir.appendingPathComponent($0.rawValue).path)
        })
    }
    public static func write(_ kind: RequestKind, in dir: URL) throws {
        try Data().write(to: dir.appendingPathComponent(kind.rawValue))
    }
    public static func clear(_ kind: RequestKind, in dir: URL) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(kind.rawValue))
    }
}
