import Foundation

public struct GuardPaths: Sendable {
    public let root: URL
    public init(root: URL) { self.root = root }

    private func at(_ p: String) -> URL { root.appendingPathComponent(p) }
    public var hosts: URL { at("etc/hosts") }
    public var support: URL { at("Library/Application Support/NotchGuard") }
    public var state: URL { support.appendingPathComponent("state.json") }
    public var stateBackup: URL { support.appendingPathComponent("state.json.bak") }
    public var blocklist: URL { support.appendingPathComponent("blocklist.txt") }
    public var requests: URL { support.appendingPathComponent("requests") }
    public var firefoxPlist: URL { at("Library/Preferences/org.mozilla.firefox.plist") }
    public var chromePlist: URL { at("Library/Managed Preferences/com.google.Chrome.plist") }
}
