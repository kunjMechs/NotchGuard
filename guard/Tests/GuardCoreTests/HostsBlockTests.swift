import Testing
@testable import GuardCore

@Test func applyKeepsUserLinesByteIdentical() {
    let original = "127.0.0.1\tlocalhost\r\n10.0.0.5 nas.local"
    let block = HostsBlock.render(domains: ["a.com"])
    let applied = HostsBlock.applying(block, to: original)
    #expect(HostsBlock.contains(block, in: applied))
    // shortcut: a missing final newline gets added once; every other byte is kept.
    #expect(HostsBlock.removing(from: applied) == original + "\n")
    let withNewline = original + "\n"
    #expect(HostsBlock.removing(from: HostsBlock.applying(block, to: withNewline)) == withNewline)
}

@Test func applyReplacesStaleAndDuplicateBlocks() {
    let old = HostsBlock.render(domains: ["old.com"])
    let hosts = old + "192.168.1.9 printer\n" + old
    let block = HostsBlock.render(domains: ["new.com", "x.com"])
    let out = HostsBlock.applying(block, to: hosts)
    #expect(HostsBlock.contains(block, in: out))
    #expect(out.components(separatedBy: HostsBlock.begin).count - 1 == 1)
    #expect(out.contains("192.168.1.9 printer"))
    #expect(!out.contains("old.com"))
}

@Test func containsIsFalseWhenOneLineEdited() {
    let block = HostsBlock.render(domains: ["a.com", "b.com"])
    let hosts = HostsBlock.applying(block, to: "127.0.0.1 localhost\n")
    let edited = hosts.replacingOccurrences(of: "0.0.0.0 b.com", with: "# 0.0.0.0 b.com")
    #expect(!HostsBlock.contains(block, in: edited))
}

@Test func unmatchedBeginDropsToEnd() {
    let hosts = "127.0.0.1 localhost\n\(HostsBlock.begin)\n0.0.0.0 half.com\n"
    #expect(HostsBlock.removing(from: hosts) == "127.0.0.1 localhost\n")
}
