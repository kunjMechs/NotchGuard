import Testing
@testable import GuardCore

@Test func servicesStripDisabledMarkerAndKeepSpaces() throws {
    let sh = FakeShell(dns: [:])
    sh.listingOverride = "An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n*USB 10/100/1000 LAN\niPhone USB\n"
    #expect(try NetworkDNS(shell: sh).services() == ["Wi-Fi", "USB 10/100/1000 LAN", "iPhone USB"])
}

@Test func setEmptyPassesEmptyWordAsOneArg() throws {
    let sh = FakeShell(dns: ["USB 10/100/1000 LAN": ["1.2.3.4"]])
    try NetworkDNS(shell: sh).set([], for: "USB 10/100/1000 LAN")
    #expect(sh.calls.last == ["/usr/sbin/networksetup", "-setdnsservers", "USB 10/100/1000 LAN", "Empty"])
}

@Test func serversReadsAutomaticAsEmpty() throws {
    let sh = FakeShell(dns: ["Wi-Fi": []])
    #expect(try NetworkDNS(shell: sh).servers(for: "Wi-Fi") == [])
    sh.dns["Wi-Fi"] = ["1.1.1.3", "1.0.0.3"]
    #expect(try NetworkDNS(shell: sh).servers(for: "Wi-Fi") == ["1.1.1.3", "1.0.0.3"])
}
