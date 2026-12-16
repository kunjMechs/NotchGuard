import Testing
import Foundation
@testable import GuardCore

@Test func policiesApplyPreserveOtherKeysAndRemoveCleanly() throws {
    let dir = tempDir()
    let ff = dir.appendingPathComponent("Preferences/org.mozilla.firefox.plist")
    let ch = dir.appendingPathComponent("Managed Preferences/com.google.Chrome.plist")
    try FileManager.default.createDirectory(at: ch.deletingLastPathComponent(), withIntermediateDirectories: true)
    try PropertyListSerialization.data(fromPropertyList: ["HomepageLocation": "x"], format: .xml, options: 0).write(to: ch)
    let p = BrowserPolicies(firefoxPlist: ff, chromePlist: ch)
    #expect(!p.isApplied())
    try p.apply()
    #expect(p.isApplied())
    try p.remove()
    #expect(!p.isApplied())
    let left = try PropertyListSerialization.propertyList(from: Data(contentsOf: ch), format: nil) as! [String: Any]
    #expect(left["HomepageLocation"] as? String == "x")
    #expect(left["DnsOverHttpsMode"] == nil)
    #expect(!FileManager.default.fileExists(atPath: ff.path))
}
