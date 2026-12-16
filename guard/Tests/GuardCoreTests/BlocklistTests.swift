import Testing
@testable import GuardCore

@Test func parseSkipsHeaderAndJunk() {
    let t = "# Title\n127.0.0.1 localhost\n0.0.0.0 0.0.0.0\n\n0.0.0.0 Example.COM # tail\n0.0.0.0 example.com\n::1 localhost\n"
    #expect(Blocklist.parse(t) == ["example.com"])
}

@Test func htmlErrorPageParsesToNothing() {
    #expect(Blocklist.parse("<html><body>429 Too Many Requests</body></html>") == [])
}

@Test func refreshGuard() {
    #expect(Blocklist.acceptRefresh(oldCount: 76843, newCount: 61475))
    #expect(!Blocklist.acceptRefresh(oldCount: 76843, newCount: 61474))
    #expect(!Blocklist.acceptRefresh(oldCount: 76843, newCount: 0))
    #expect(Blocklist.acceptRefresh(oldCount: 0, newCount: 5))
}

@Test func dohListNeverBlocksFamilyEndpoint() {
    #expect(!DoH.blockedHosts.contains("family.cloudflare-dns.com"))
    #expect(DoH.blockedHosts.contains("dns.google"))
}
