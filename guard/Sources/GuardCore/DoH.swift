/// Public DNS-over-HTTPS hostnames, blocked so browsers can't route around the filter.
/// family.cloudflare-dns.com stays reachable on purpose: it applies the same adult filter.
public enum DoH {
    public static let blockedHosts = [
        "dns.google", "dns.google.com", "cloudflare-dns.com", "one.one.one.one",
        "1dot1dot1dot1.cloudflare-dns.com", "mozilla.cloudflare-dns.com", "chrome.cloudflare-dns.com",
        "security.cloudflare-dns.com", "dns.quad9.net", "dns9.quad9.net", "dns10.quad9.net",
        "dns11.quad9.net", "doh.opendns.com", "dns.nextdns.io", "dns.adguard-dns.com", "dns.adguard.com",
        "doh.mullvad.net", "dns.mullvad.net", "freedns.controld.com", "doh.dns.sb", "dns.alidns.com",
        "doh.pub", "doh.libredns.gr", "ordns.he.net", "doh.cleanbrowsing.org",
    ]
}
