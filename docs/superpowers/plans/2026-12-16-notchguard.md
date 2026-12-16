# NotchGuard Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A root daemon blocks adult sites system-wide and can only be turned off after a 24 h wait. A boring.notch fork shows the clean streak, runs focus rounds, and quits Spotify during them.

**Architecture:** A Swift package `guard/` (library `GuardCore` + executables `notchguardd`, `notchguardctl`) holds all blocking logic. It runs as a LaunchDaemon and is the only writer of `state.json`. The fork in `app/` reads `state.json` read-only. The fork links a second library, `FocusCore`, from the same package for its testable logic. The app never changes blocking; turning the blocker on, off, cancelling or uninstalling happens through `sudo notchguardctl …` in Terminal.

**Tech Stack:** Swift 6 toolchain (Xcode 27.3, macOS 27.3), Swift Testing, SwiftPM, launchd, `networksetup`, boring.notch @ `b7611bbf32c627a3427408fc142486900d71a23f` (SwiftUI, sandboxed, `Defaults`).

**Spec:** `/Users/robert/Personal/NotchGuard/docs/2026-12-16-notchguard-design.md`. Read it before any task.

## Global Constraints

- Repo root `~/Personal/NotchGuard/` (git). `app/` is its own git clone (the fork), ignored by the root repo.
- Package: `// swift-tools-version:6.0`, `platforms: [.macOS(.v14)]`, `swiftLanguageModes: [.v5]`. No third-party dependencies in `guard/`.
- Blocklist source: `https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn-only/hosts` (76,843 domains on 2026-12-16).
- Filter DNS, exactly: `1.1.1.3`, `1.0.0.3`, `2606:4700:4700::1113`, `2606:4700:4700::1003`.
- Hosts markers, exactly: `# >>> NotchGuard` and `# <<< NotchGuard`. Never change a byte outside them.
- Off wait: `86_400` seconds of `mach_continuous_time` elapsed. Never wall-clock based.
- Weekly refresh: older than `7 * 86_400` s. Reject a refresh with fewer than `ceil(0.8 * oldCount)` domains.
- Daemon-down / gap threshold: `180` s.
- launchd label `com.kunj.notchguard`. Installed paths:
  - `/Library/Application Support/NotchGuard/` root:wheel 755, containing `bin/notchguardd`, `blocklist.txt`, `state.json` (644), `state.json.bak`
  - `/Library/Application Support/NotchGuard/requests/` root:wheel 700
  - `/usr/local/bin/notchguardctl`
  - `/Library/LaunchDaemons/com.kunj.notchguard.plist`
  - log at `/Library/Logs/NotchGuard.log`
- No instant off path anywhere, no debug flag that skips the wait, and no DNS exceptions. These are anti-goals.
- The UI never shows domain names. The app's sandbox exception covers `state.json` only.
- Every external command runs through `Process` with an argument array. Never build a shell string (service names contain spaces).
- Steps marked **HUMAN** need the owner's password. Ask them to run them as `! <command>` in the session.

### Plan-level calls (deviations the owner should check)

- **Controls in Terminal, not app buttons.** The spec lets the notch "Request off / Cancel / Turn on". boring.notch is sandboxed and can't do admin-authorised writes, so its Guard settings page shows each `sudo notchguardctl …` command with a Copy button. Terminal's `sudo` prompt is the password step.
- **launchd triggers.** The spec mentions `KeepAlive` plus "every 60 s". The daemon is instead a one-shot run triggered by `RunAtLoad` + `StartInterval 60` + `WatchPaths` on `/etc/hosts` and `/Library/Preferences/SystemConfiguration/preferences.plist` (DNS changes). `KeepAlive` would respawn a one-shot job in a loop.
- **Request timing.** The daemon stores the pending request in `state.json` (`pending.firstSeenAt`) and deletes the request file. The spec's `offRequestedAt` key becomes `pending.firstSeenAt`.
- **Chromium DoH policy.** Written as a root-owned managed preference (`/Library/Managed Preferences/com.google.Chrome.plist`, `DnsOverHttpsMode = off`). Task 9 verifies it holds. Firefox gets the same through `/Library/Preferences/org.mozilla.firefox.plist`, so the app bundle is never modified.
- **IPv6 hosts entries.** None. Only `0.0.0.0` entries; Cloudflare Family covers AAAA lookups.

## Review Focus

1. **`/etc/hosts` edge cases.** The file may have the owner's own lines, no trailing newline, CRLF line endings, or a stray second marker. Everything outside the markers must stay byte-identical, and exactly one block must exist. Test in Task 2.
2. **Unusual network service names.** Names like `USB 10/100/1000 LAN` or `iPhone USB`, or disabled services listed as `*Wi-Fi`, must each be read and set as one argument with the `*` stripped. Test in Task 3.
3. **Half-written or corrupt `state.json`** after a power loss. The daemon must keep blocking: fall back to `.bak`, else rebuild an enabled state. The app must show "status unknown", never "clean". Tests in Tasks 4 and 6.
4. **Spotify edge cases.** A Spotify launch in the same instant a round starts must be quit. A round that ends while a quit is in flight must not quit later launches. Spotify helper processes must be ignored. Test in Task 6.
5. **Refresh downloads that look fine but aren't.** GitHub may return an HTML error page or a truncated body with HTTP 200, so parsing yields far fewer domains. The old list must be kept. Test in Task 2.

---

### Task 1: Repo + package scaffold + `GuardState`

**Files:**
- Create: `.gitignore` (`app/`, `guard/.build/`, `.DS_Store`), `guard/Package.swift`
- Create: `guard/Sources/GuardCore/GuardState.swift`
- Create: `guard/Sources/FocusCore/FocusCore.swift` (empty placeholder `public enum FocusCore {}`)
- Create: `guard/Sources/notchguardd/main.swift` and `guard/Sources/notchguardctl/main.swift` (placeholder `print("todo")`)
- Test: `guard/Tests/GuardCoreTests/GuardStateTests.swift`

**Interfaces:**
- Produces, in `GuardCore`:
  ```swift
  public enum PendingKind: String, Codable, Sendable { case off, uninstall }
  public enum TamperKind: String, Codable, Sendable { case hosts, dns, browserPolicy, daemonGap }
  public struct Pending: Codable, Equatable, Sendable { public var kind: PendingKind; public var firstSeenAt: Date; public var elapsedSeconds: Double }
  public struct Tamper: Codable, Equatable, Sendable { public var at: Date; public var kind: TamperKind }
  public struct ClockMark: Codable, Equatable, Sendable { public var bootSessionID: String; public var continuousNanos: UInt64 }
  public struct GuardState: Codable, Equatable, Sendable {
    public var schemaVersion: Int          // 1
    public var enabled: Bool
    public var enabledSince: Date
    public var pending: Pending?
    public var offAt: Date?
    public var lastRunAt: Date
    public var lastTamper: Tamper?
    public var listCount: Int
    public var listUpdatedAt: Date
    public var originalDNS: [String: [String]]   // service -> servers; [] = automatic
    public var clock: ClockMark?
    public static func decode(_ data: Data) throws -> GuardState
    public func encoded() throws -> Data          // ISO-8601 dates, sorted keys, pretty printed
  }
  ```
- Products in `Package.swift`: libraries `GuardCore`, `FocusCore` (depends on `GuardCore`); executables `notchguardd`, `notchguardctl` (depend on `GuardCore`); test targets `GuardCoreTests`, `FocusCoreTests`.

- [ ] **Step 1:** `git init` in `~/Personal/NotchGuard`, write `.gitignore`, create the package files above.
- [ ] **Step 2: Write the failing test** `roundTripKeepsEveryField`: build a `GuardState` with every optional set (pending `.off` with elapsed `3600.5`, tamper `.dns`, `originalDNS = ["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]]`). Encode, decode, `#expect(decoded == original)`. Also `#expect(String(decoding: data, as: UTF8.self).contains("\"schemaVersion\" : 1"))`.
- [ ] **Step 3:** `cd guard && swift test --filter GuardStateTests`. Expected: FAIL (types missing).
- [ ] **Step 4:** Implement `GuardState.swift` with `JSONEncoder` `.iso8601` dates and `[.sortedKeys, .prettyPrinted]`.
- [ ] **Step 5:** `swift test --filter GuardStateTests`. Expected: PASS. Then `swift build`. Expected: builds all 4 products.
- [ ] **Step 6: Commit** `git add -A && git commit -m "feat(guard): package scaffold and GuardState schema"`

### Task 2: Hosts block, blocklist parsing, refresh guard, DoH list

**Files:**
- Create: `guard/Sources/GuardCore/HostsBlock.swift`, `guard/Sources/GuardCore/Blocklist.swift`, `guard/Sources/GuardCore/DoH.swift`
- Test: `guard/Tests/GuardCoreTests/HostsBlockTests.swift`, `guard/Tests/GuardCoreTests/BlocklistTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum HostsBlock {
    public static let begin = "# >>> NotchGuard"
    public static let end = "# <<< NotchGuard"
    public static func render(domains: [String]) -> String          // begin + "0.0.0.0 <d>" lines + end, "\n"-joined, trailing "\n"
    public static func applying(_ block: String, to hosts: String) -> String  // removes every existing block, appends `block`
    public static func removing(from hosts: String) -> String
    public static func contains(_ block: String, in hosts: String) -> Bool    // exact block present exactly once
  }
  public enum Blocklist {
    public static let sourceURL: URL
    public static func parse(_ text: String) -> [String]   // "0.0.0.0 <domain>" lines only; drops "0.0.0.0", comments, localhost; lowercased, deduped, order kept
    public static func acceptRefresh(oldCount: Int, newCount: Int) -> Bool    // newCount > 0 && newCount >= ceil(0.8 * oldCount)
  }
  public enum DoH {
    public static let blockedHosts: [String]   // public DoH hostnames; MUST NOT contain "family.cloudflare-dns.com"
  }
  ```
- `DoH.blockedHosts` exact list: `dns.google`, `dns.google.com`, `cloudflare-dns.com`, `one.one.one.one`, `1dot1dot1dot1.cloudflare-dns.com`, `mozilla.cloudflare-dns.com`, `chrome.cloudflare-dns.com`, `security.cloudflare-dns.com`, `dns.quad9.net`, `dns9.quad9.net`, `dns10.quad9.net`, `dns11.quad9.net`, `doh.opendns.com`, `dns.nextdns.io`, `dns.adguard-dns.com`, `dns.adguard.com`, `doh.mullvad.net`, `dns.mullvad.net`, `freedns.controld.com`, `doh.dns.sb`, `dns.alidns.com`, `doh.pub`, `doh.libredns.gr`, `ordns.he.net`, `doh.cleanbrowsing.org`.
- The daemon renders one block: `render(domains: blocklist + DoH.blockedHosts)`.

- [ ] **Step 1: Write failing tests** in `HostsBlockTests`:
  - `applyKeepsUserLinesByteIdentical`: hosts = `"127.0.0.1\tlocalhost\r\n10.0.0.5 nas.local"` (CRLF, no trailing newline). After `applying(render(domains:["a.com"]))` and then `removing`, `#expect(result == original)`.
  - `applyReplacesStaleAndDuplicateBlocks`: hosts holding two old blocks around a user line. After applying, `contains(newBlock, in:)` is true, the count of `begin` occurrences is 1, and the user line is still present.
  - `containsIsFalseWhenOneLineEdited`: change one `0.0.0.0` line inside the block, `#expect(!HostsBlock.contains(block, in: edited))`.
- [ ] **Step 2: Write failing tests** in `BlocklistTests`:
  - `parseSkipsHeaderAndJunk`: input with `127.0.0.1 localhost`, `0.0.0.0 0.0.0.0`, `# comment`, `0.0.0.0 Example.COM # tail`, a duplicate `0.0.0.0 example.com`, and a blank line. `#expect(parse(t) == ["example.com"])`.
  - `htmlErrorPageParsesToNothing`: `parse("<html><body>429 Too Many Requests</body></html>") == []`.
  - `refreshGuard`: `acceptRefresh(oldCount: 76843, newCount: 61475) == true`; `(76843, 61474) == false`; `(76843, 0) == false`; `(0, 5) == true`.
  - `dohListNeverBlocksFamilyEndpoint`: `#expect(!DoH.blockedHosts.contains("family.cloudflare-dns.com"))` and `#expect(DoH.blockedHosts.contains("dns.google"))`.
- [ ] **Step 3:** `swift test --filter "HostsBlockTests|BlocklistTests"`. Expected: FAIL.
- [ ] **Step 4:** Implement the three files. `applying`/`removing` work on lines split while keeping the original line endings. Only lines from a `begin` through the next `end` inclusive are dropped. An unmatched `begin` drops to the end of the file.
- [ ] **Step 5:** Same command. Expected: PASS.
- [ ] **Step 6: Commit** `feat(guard): hosts block, blocklist parse, refresh guard, DoH list`

### Task 3: System adapters — DNS via `networksetup`, browser policies, shell

**Files:**
- Create: `guard/Sources/GuardCore/Shell.swift`, `guard/Sources/GuardCore/NetworkDNS.swift`, `guard/Sources/GuardCore/BrowserPolicies.swift`
- Test: `guard/Tests/GuardCoreTests/NetworkDNSTests.swift`, `guard/Tests/GuardCoreTests/BrowserPoliciesTests.swift`, `guard/Tests/GuardCoreTests/Fakes.swift` (`FakeShell`)

**Interfaces:**
- Produces:
  ```swift
  public struct ShellResult: Sendable { public var status: Int32; public var stdout: String }
  public protocol Shell: Sendable { func run(_ executable: String, _ args: [String]) throws -> ShellResult }
  public struct ProcessShell: Shell { public init() }   // Foundation.Process, no shell
  public struct NetworkDNS: Sendable {
    public static let filter = ["1.1.1.3", "1.0.0.3", "2606:4700:4700::1113", "2606:4700:4700::1003"]
    public init(shell: Shell)
    public func services() throws -> [String]                // `networksetup -listallnetworkservices`, skip line 1, strip leading "*"
    public func servers(for service: String) throws -> [String]   // [] when output starts with "There aren't any DNS Servers set"
    public func set(_ servers: [String], for service: String) throws   // [] -> passes "Empty"
    public func flushCache() throws   // /usr/bin/dscacheutil -flushcache ; /usr/bin/killall -HUP mDNSResponder
  }
  public struct BrowserPolicies: Sendable {
    public init(firefoxPlist: URL, chromePlist: URL)
    public func isApplied() -> Bool
    public func apply() throws    // Firefox: EnterprisePoliciesEnabled=true, DNSOverHTTPS={Enabled:false, Locked:true}; Chrome: DnsOverHttpsMode="off". Other keys preserved.
    public func remove() throws   // removes only those keys; deletes the file if it becomes empty
  }
  ```
- `FakeShell` (test helper) holds `var dns: [String: [String]]` and `var serviceListing: String`, records every call, and answers `networksetup` and `killall` / `dscacheutil` calls. Later tasks reuse it.

- [ ] **Step 1: Write failing tests**:
  - `servicesStripDisabledMarkerAndKeepSpaces`: listing `"An asterisk (*) denotes that a network service is disabled.\nWi-Fi\n*USB 10/100/1000 LAN\niPhone USB\n"`. `#expect(services == ["Wi-Fi", "USB 10/100/1000 LAN", "iPhone USB"])`.
  - `setEmptyPassesEmptyWordAsOneArg`: `set([], for: "USB 10/100/1000 LAN")` records the args `["-setdnsservers", "USB 10/100/1000 LAN", "Empty"]`.
  - `serversReadsAutomaticAsEmpty`: output `"There aren't any DNS Servers set on Wi-Fi.\n"` gives `[]`.
  - `policiesApplyPreserveOtherKeysAndRemoveCleanly`: in a temp dir, pre-seed the Chrome plist with `HomepageLocation = "x"`. After `apply()`, `isApplied() == true` and `HomepageLocation` is still there. After `remove()`, `isApplied() == false`, `HomepageLocation` is still there, and the Firefox plist file no longer exists.
- [ ] **Step 2:** `swift test --filter "NetworkDNSTests|BrowserPoliciesTests"`. Expected: FAIL.
- [ ] **Step 3:** Implement. `ProcessShell` captures stdout and throws on launch failure only, so callers read `status`. Plists are read and written with `PropertyListSerialization` (XML format).
- [ ] **Step 4:** Same command. Expected: PASS.
- [ ] **Step 5: Commit** `feat(guard): networksetup DNS adapter, browser DoH policies, shell`

### Task 4: `Engine` — the whole daemon behaviour

**Files:**
- Create: `guard/Sources/GuardCore/GuardPaths.swift`, `guard/Sources/GuardCore/Clock.swift`, `guard/Sources/GuardCore/Requests.swift`, `guard/Sources/GuardCore/Engine.swift`
- Test: `guard/Tests/GuardCoreTests/EngineTests.swift`

**Interfaces:**
- Consumes: Tasks 1–3.
- Produces:
  ```swift
  public struct GuardPaths: Sendable {
    public init(root: URL)                 // production: URL(fileURLWithPath: "/")
    public var hosts: URL                  // <root>/etc/hosts
    public var support: URL                // <root>/Library/Application Support/NotchGuard
    public var state: URL; public var stateBackup: URL; public var blocklist: URL; public var requests: URL
    public var firefoxPlist: URL           // <root>/Library/Preferences/org.mozilla.firefox.plist
    public var chromePlist: URL            // <root>/Library/Managed Preferences/com.google.Chrome.plist
  }
  public protocol Monotonic: Sendable { var bootSessionID: String { get }; var continuousNanos: UInt64 { get } }
  public struct SystemMonotonic: Monotonic { public init() }   // sysctl kern.bootsessionuuid + mach_continuous_time scaled by mach_timebase_info
  public struct SystemTimes: Sendable { public var boot: Date; public var lastWake: Date?
    public static func current() -> SystemTimes }               // sysctl kern.boottime / kern.waketime
  public enum RequestKind: String, CaseIterable, Sendable { case on, off, uninstall, cancel }
  public enum Requests {
    public static func present(in dir: URL) -> Set<RequestKind>   // file named exactly the raw value
    public static func write(_ kind: RequestKind, in dir: URL) throws
    public static func clear(_ kind: RequestKind, in dir: URL)
  }
  public enum Outcome: Equatable, Sendable { case ok, uninstall }
  public enum EngineError: Error { case notInstalled, alreadyInstalled, listFetchFailed, listTooSmall }
  public struct Engine {
    public static let offWaitSeconds: Double = 86_400
    public static let gapSeconds: TimeInterval = 180
    public static let refreshInterval: TimeInterval = 7 * 86_400
    public init(paths: GuardPaths, shell: Shell, monotonic: Monotonic, systemTimes: SystemTimes, fetchList: @escaping () throws -> String)
    public func install(now: Date) throws               // fails .alreadyInstalled if state exists; .listTooSmall if parse < 1000
    public func runOnce(now: Date) throws -> Outcome    // throws .notInstalled if no state and no backup
    public func disableAll() throws                     // remove block, restore originalDNS ([] or missing -> "Empty"), remove policies, flush
  }
  ```
- `runOnce` order (the algorithm — implement exactly):
  1. Load `state.json`. If it is unreadable, use `.bak`. If that is unreadable too: an enabled state with `enabledSince = now`, `originalDNS = [:]`, `listCount` = number of lines in `blocklist.txt`. If none of the files exist, throw `.notInstalled`.
  2. If enabled: `gap = now − max(lastRunAt, systemTimes.lastWake ?? .distantPast, systemTimes.boot)`. If `gap > 180`, set `enabledSince = now` and `lastTamper = (now, .daemonGap)`.
  3. If `pending != nil`: if `clock.bootSessionID == monotonic.bootSessionID`, add `(continuousNanos − clock.continuousNanos) / 1e9` to `elapsedSeconds`. If the boot session changed, add 0. Then set `clock` to the current mark.
  4. Requests:
     - `cancel` clears `pending`.
     - `on`, when disabled, sets `enabled = true`, `enabledSince = now`, `offAt = nil` (an expected change, not tamper).
     - `off` / `uninstall` sets `pending = Pending(kind, firstSeenAt: now, elapsedSeconds: 0)`. It replaces a pending request of the other kind and leaves one of the same kind unchanged.
     - Delete every request file that was read.
  5. If `pending.elapsedSeconds ≥ 86_400`: `disableAll()`, `enabled = false`, `offAt = now`, `pending = nil`. Save. Return `.uninstall` if the kind was `uninstall`, else `.ok`.
  6. If enabled:
     - **Refresh.** If `now − listUpdatedAt ≥ 7 d`: fetch, `parse`, and if `acceptRefresh` passes, write `blocklist.txt` and update `listCount` / `listUpdatedAt`. Any error is logged to stderr and the old list kept.
     - **Hosts.** If `!HostsBlock.contains(block, in: hosts)`: atomic write (temp file in the same dir, then `rename`), then flush. Tamper `.hosts` unless the change is expected (just turned on, or the list was refreshed).
     - **DNS.** For each service: if it has no `originalDNS` entry, record its current servers first. If its servers ≠ `NetworkDNS.filter` (set compare), set them and record tamper `.dns`, unless expected. Flush once if anything changed.
     - **Browser policies.** If `!isApplied()`: `apply()` and record tamper `.browserPolicy`, unless expected.
  7. `lastRunAt = now`. Copy the old `state.json` to `.bak`, write the new one atomically with mode `0644`, return `.ok`.
- `install`: needs no existing state. Fetch and parse (≥ 1000 domains, else `.listTooSmall`). Write `blocklist.txt`. Record `originalDNS` for every service. Create `requests/` with mode `0700`. Write state `enabled = true`, `enabledSince = now`, `listUpdatedAt = now`, `lastRunAt = now`. Enforce hosts, DNS and policies with no tamper flags.

- [ ] **Step 1: Write failing tests** (temp root, `FakeShell` with services `["Wi-Fi", "USB 10/100/1000 LAN"]` and DNS `["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]]`, `FakeMonotonic`, fixed fetch text with 1,200 domains, `t0 = 2026-12-16T10:00:00Z`):
  - `installBlocksAndRecordsOriginalDNS`: the hosts file contains the block (both lists). Both services have `NetworkDNS.filter`. `state.originalDNS == ["Wi-Fi": [], "USB 10/100/1000 LAN": ["192.168.1.1"]]`. `state.lastTamper == nil`. `requests/` has permissions `0700`.
  - `installTwiceThrowsAlreadyInstalled`.
  - `editedHostsIsRestoredAndFlagged`: after install, append a line inside the block, then `runOnce(t0+60)`. The block is exact again, user lines are untouched, `lastTamper?.kind == .hosts`, and a flush was recorded.
  - `changedDNSIsRestoredAndFlagged`: set Wi-Fi to `["8.8.8.8"]` and run. Wi-Fi is back to `filter`, tamper `.dns`.
  - `newServiceGetsOriginalRecordedBeforeOverride`: add `"iPhone USB": ["172.20.10.1"]` and run. `originalDNS["iPhone USB"] == ["172.20.10.1"]` and its servers are now `filter`.
  - `offUnder24hKeepsBlocking`: write `off`, run at t0 (continuous 0). Advance continuous by `86_399 s` (same boot) and run. Still enabled, block present.
  - `offAt24hDisablesAndRestores`: as above but advance by `86_400 s`. Then `enabled == false`, there is no block, Wi-Fi is set with `["Empty"]`, USB gets `["192.168.1.1"]`, policies are removed, `offAt` is set.
  - `wallClockJumpDoesNotShortenWait`: write `off` and run at t0. Run at `t0 + 3 days` wall-clock with continuous `+60 s`. Still enabled, `pending.elapsedSeconds ≈ 60`.
  - `rebootKeepsElapsedAndAddsNoDowntime`: 10 h elapsed in boot A, then a run in boot B with continuous starting at `5 s`. Elapsed stays ≈ `36_000`. The next run in boot B at `+100 s` gives ≈ `36_100`.
  - `cancelClearsPending`: after `off`, a `cancel` request makes `pending == nil`. Running past 24 h afterwards keeps it enabled.
  - `uninstallAfter24hReturnsUninstall`: `runOnce` returns `.uninstall` and blocking is removed.
  - `onAfterOffReenablesAndRestartsStreak`: `enabled == true`, `enabledSince == now`, `lastTamper` unchanged.
  - `unexplainedGapResetsStreak`: `lastRunAt = t0`, run at `t0 + 600` with `lastWake = t0 − 3600`, `boot = t0 − 7200`. `enabledSince == now`, tamper `.daemonGap`.
  - `sleepGapKeepsStreak`: same, but `lastWake = t0 + 590`. `enabledSince` is unchanged.
  - `corruptStateFallsBackToBackupAndKeepsBlocking`: write `"{"` to `state.json` and run. It uses `.bak`, stays enabled, block present. With both files corrupt: enabled, `enabledSince == now`.
  - `badRefreshKeepsOldList`: `listUpdatedAt = t0 − 8 d`, fetch returns an HTML error page. `listCount` is unchanged and the block is unchanged.
  - `goodRefreshAppliesWithoutTamper`: fetch returns 1,250 domains. `listCount == 1250`, block rewritten, `lastTamper == nil`.
  - `disabledTouchesNothing`: after off completes, change Wi-Fi DNS and run. No `-setdnsservers` call, no hosts write.
  - `notInstalledThrows`.
- [ ] **Step 2:** `swift test --filter EngineTests`. Expected: FAIL.
- [ ] **Step 3:** Implement the four files to the algorithm above.
- [ ] **Step 4:** `swift test`. Expected: all GuardCore tests PASS.
- [ ] **Step 5: Commit** `feat(guard): engine with 24h continuous-clock off path, tamper repair, gap streak reset`

### Task 5: Executables, launchd plist, installer — and the real install

**Files:**
- Modify: `guard/Sources/notchguardd/main.swift`, `guard/Sources/notchguardctl/main.swift`
- Create: `guard/install/com.kunj.notchguard.plist`, `guard/install/install.sh`, `guard/README.md`
- Test: `guard/install/smoke.sh` (runs after the HUMAN install)

**Interfaces:**
- Consumes: `Engine`, `Requests`, `GuardPaths(root: "/")`, `ProcessShell`, `SystemMonotonic`, `SystemTimes.current()`.
- `notchguardd`:
  - no args → `runOnce(now: Date())`. On `.uninstall`, delete `/usr/local/bin/notchguardctl`, the plist and the support dir (the `bin/` binary last), then exec `/bin/launchctl bootout system/com.kunj.notchguard`.
  - `--install` → `install(now:)`.
  - Exit code `0` = ok, `1` = error (message to stderr). `fetchList` is a synchronous `URLSession` GET of `Blocklist.sourceURL` with a 30 s timeout; non-200 throws.
- `notchguardctl on|off|uninstall|cancel|status`:
  - Every subcommand except `status` requires `geteuid() == 0`. Otherwise print `run with sudo` and exit 1.
  - Writes the request, then runs `/bin/launchctl kickstart -k system/com.kunj.notchguard`.
  - `off` and `uninstall` print: `Request saved. Blocking stays on for 24 hours of Mac time; "sudo notchguardctl cancel" stops the request.`
  - `status` prints enabled, days clean, pending kind and remaining hours, last tamper. Never domains.
- Plist:
  - `Label com.kunj.notchguard`
  - `ProgramArguments ["/Library/Application Support/NotchGuard/bin/notchguardd"]`
  - `RunAtLoad true`, `StartInterval 60`
  - `WatchPaths ["/etc/hosts", "/Library/Preferences/SystemConfiguration/preferences.plist"]`
  - `StandardOutPath` / `StandardErrorPath` `/Library/Logs/NotchGuard.log`
- `install.sh`:
  - Must be root. Refuses if the plist already exists.
  - Expects `guard/.build/release/notchguardd` and `notchguardctl` already built by the user (`swift build -c release`, not as root).
  - Creates the dirs and copies the binaries (root:wheel, 755).
  - Runs `notchguardd --install`; aborts on failure and removes what it created.
  - Copies the plist (root:wheel 644), runs `launchctl bootstrap system /Library/LaunchDaemons/com.kunj.notchguard.plist`, then prints `notchguardctl status`.
  - No uninstall script exists: uninstall is `sudo notchguardctl uninstall`.

- [ ] **Step 1:** Implement both mains, the plist and `install.sh`. `plutil -lint guard/install/com.kunj.notchguard.plist`. Expected: `OK`.
- [ ] **Step 2:** `cd guard && swift build -c release && swift test`. Expected: build succeeds, all tests PASS.
- [ ] **Step 3:** Write `smoke.sh`. It needs no root and exits 0 only if all of these hold:
  - `dscacheutil -q host -a name <first domain of blocklist.txt>` resolves to `0.0.0.0`
  - `networksetup -getdnsservers Wi-Fi` equals the four filter addresses
  - `notchguardctl status` shows `enabled: true`
  - `state.json`'s `lastRunAt` is under 120 s old
  - It prints `smoke: ok`. Reading `blocklist.txt` is allowed for root-readable 644 files. Print only `domain #1 blocked`, never the name.
- [ ] **Step 4: HUMAN:** The owner runs `! sudo ~/Personal/NotchGuard/guard/install/install.sh`. Expected: status shows `enabled: true`, `clean: 0 days`.
- [ ] **Step 5:** `guard/install/smoke.sh`. Expected: `smoke: ok`.
- [ ] **Step 6: HUMAN, tamper check.** The owner runs `! sudo networksetup -setdnsservers Wi-Fi 8.8.8.8`. Within 60 s, `networksetup -getdnsservers Wi-Fi` shows the filter again and `notchguardctl status` shows last tamper `dns`.
- [ ] **Step 7: Commit** `feat(guard): daemon, ctl, launchd plist, installer, smoke test`

### Task 6: `FocusCore` — status presenter, focus timer, Spotify rule

**Files:**
- Create: `guard/Sources/FocusCore/GuardStatusPresenter.swift`, `guard/Sources/FocusCore/FocusTimer.swift`, `guard/Sources/FocusCore/SpotifyRule.swift`; delete the placeholder `FocusCore.swift`
- Test: `guard/Tests/FocusCoreTests/PresenterTests.swift`, `guard/Tests/FocusCoreTests/FocusTimerTests.swift`

**Interfaces:**
- Consumes: `GuardState` (Task 1).
- Produces:
  ```swift
  public enum StateRead: Sendable { case missing, unreadable, ok(GuardState) }
  public struct GuardStatusDisplay: Equatable, Sendable {
    public enum Headline: Equatable, Sendable { case clean(days: Int), offPending(kind: PendingKind, remaining: TimeInterval), off, notInstalled, unknown, daemonDown }
    public var headline: Headline
    public var tamperWarning: Bool          // lastTamper within 24 h of now
    public var needsAttention: Bool         // daemonDown || unknown || offPending || tamperWarning
  }
  public enum GuardStatusPresenter {
    public static func display(_ read: StateRead, now: Date, awakeSince: Date) -> GuardStatusDisplay
  }
  public struct FocusTimer: Equatable, Sendable {
    public static let presetMinutes = [25, 50]
    public enum Phase: Equatable, Sendable { case idle, running(endsAt: Date) }
    public private(set) var phase: Phase
    public init()
    public var isRunning: Bool
    public mutating func start(minutes: Int, now: Date)
    public mutating func stop()
    public mutating func tick(now: Date) -> Bool      // true exactly once, on the tick that ends the round
    public func remaining(now: Date) -> TimeInterval? // nil when idle, never negative
  }
  public enum SpotifyRule {
    public static let bundleID = "com.spotify.client"
    public static func shouldQuit(bundleID: String?, roundRunning: Bool) -> Bool   // exact match only
  }
  ```
- Headline precedence: `missing` → `.notInstalled`; `unreadable` → `.unknown`; enabled with `now − lastRunAt > 180` and `now − awakeSince > 180` → `.daemonDown`; `pending` set → `.offPending` with remaining = `max(0, 86_400 − elapsed − (now − lastRunAt))`; disabled → `.off`; otherwise `.clean(days: Int(floor((now − enabledSince) / 86_400)))`.

- [ ] **Step 1: Write failing tests**:
  - `cleanDaysFloor`: `enabledSince = now − 2.9 d` gives `.clean(days: 2)`.
  - `staleButJustWokeIsNotDaemonDown`: `lastRunAt = now − 600`, `awakeSince = now − 30` gives a `.clean` headline.
  - `staleWhileAwakeIsDaemonDown`: `awakeSince = now − 3600` gives `.daemonDown`, `needsAttention == true`.
  - `pendingRemaining`: `elapsed = 82_800`, `lastRunAt = now − 60` gives `.offPending(.off, remaining: 3540)`.
  - `unreadableIsUnknownNeverClean`: `.unreadable` gives `.unknown`, `needsAttention == true`.
  - `missingIsNotInstalled`.
  - `tamperWarningWindow`: tamper 23 h ago → true; 25 h ago → false.
  - `timerEndsExactlyOnce`: `start(25, t0)`; `tick(t0 + 1499)` false; `tick(t0 + 1500)` true; `tick(t0 + 1501)` false; `isRunning == false`.
  - `remainingNeverNegative`: `remaining(t0 + 9999)` when not ticked gives `0`.
  - `spotifyRuleExactMatch`: `("com.spotify.client", true)` → true; `("com.spotify.client.helper", true)` → false; `("com.spotify.client", false)` → false; `(nil, true)` → false.
- [ ] **Step 2:** `swift test --filter FocusCoreTests`. Expected: FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test`. Expected: all PASS.
- [ ] **Step 5: Commit** `feat(focus): status presenter, focus timer, spotify rule`

### Task 7: Fork boring.notch and wire the package in

**Files:**
- Create: `app/` = `git clone https://github.com/TheBoredTeam/boring.notch.git app && git -C app checkout -b notchguard b7611bbf32c627a3427408fc142486900d71a23f`
- Modify: `app/boringNotch.xcodeproj/project.pbxproj` (local package + products, bundle id)
- Modify: `app/boringNotch/boringNotch.entitlements`

**Interfaces:**
- Produces: the app target links `GuardCore` and `FocusCore` from `../guard`.
- Bundle id `com.kunj.notchguard.app`; the helper becomes `com.kunj.notchguard.app.BoringNotchXPCHelper`.

- [ ] **Step 1:** Clone and branch as above.
- [ ] **Step 2:** Edit `project.pbxproj`:
  - Add an `XCLocalSwiftPackageReference` with `relativePath = ../guard;` to the project's `packageReferences` list, next to the existing `XCRemoteSwiftPackageReference` entries.
  - Add two `XCSwiftPackageProductDependency` entries (`productName = GuardCore;` and `FocusCore;`, `package =` the new reference) to the app target's `packageProductDependencies`.
  - Add a matching `PBXBuildFile` (`productRef = …`) to the app target's Frameworks build phase.
  - Change both `PRODUCT_BUNDLE_IDENTIFIER` values to the ids above.
  - Use fresh 24-hex IDs that don't collide with existing ones.
- [ ] **Step 3:** Add to the entitlements: `com.apple.security.temporary-exception.files.absolute-path.read-only` = array `["/Library/Application Support/NotchGuard/state.json"]`.
- [ ] **Step 4:** `xcodebuild -project app/boringNotch.xcodeproj -scheme boringNotch -configuration Debug -derivedDataPath app/.dd build CODE_SIGN_IDENTITY=- 2>&1 | tail -3`. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 5:** Add `import FocusCore` to `app/boringNotch/boringNotchApp.swift` and build again. Expected: `** BUILD SUCCEEDED **` (proves the package link). Remove the import.
- [ ] **Step 6: Commit** (in `app/`) `chore: link NotchGuard package, own bundle id, state.json read exception`

### Task 8: Notch UI — Focus tab, closed-notch activity, Guard settings, Spotify enforcer

**Files:** all new files go in `app/boringNotch/NotchGuard/`, which the synchronized group picks up automatically.
- Create:
  - `GuardStatusModel.swift`: `@MainActor final class GuardStatusModel: ObservableObject`, `static let shared`
  - `FocusModel.swift`: `@MainActor final class FocusModel: ObservableObject`, `static let shared`, which owns `FocusTimer` and the Spotify enforcement
  - `FocusTabView.swift`, `FocusLiveActivity.swift`, `GuardSettingsView.swift`
- Modify:
  - `app/boringNotch/enums/generic.swift`: add `case focus` to `NotchViews`
  - `app/boringNotch/components/Tabs/TabSelectionView.swift`: add `TabModel(label: "Focus", icon: "timer", view: .focus)` to `tabs`
  - `app/boringNotch/ContentView.swift`:
    - in the `switch coordinator.currentView` (around line 347), add `case .focus: FocusTabView()`
    - in the closed-notch if/else chain (around lines 287–293), add a branch before the music live activity: `vm.notchState == .closed && !vm.hideOnClosed && (FocusModel.shared.isRunning || GuardStatusModel.shared.display.needsAttention)` → `FocusLiveActivity()`
  - `app/boringNotch/components/Settings/SettingsView.swift`: add `NavigationLink(value: "Guard") { Label("Guard", systemImage: "lock.shield") }` and `case "Guard": GuardSettingsView()`

**Interfaces:**
- Consumes: `GuardStatusPresenter.display`, `StateRead`, `GuardState.decode`, `FocusTimer`, `SpotifyRule`.
- `GuardStatusModel`:
  - `@Published var display: GuardStatusDisplay`
  - Reads `/Library/Application Support/NotchGuard/state.json` every 30 s and on `NSWorkspace.didWakeNotification`, which also resets `awakeSince`. `awakeSince` starts at app launch.
  - A missing file → `.missing`; a decode error → `.unreadable`.
- `FocusModel`:
  - `@Published var timer: FocusTimer`, `@Published var musicOffUntil: Date?`, `var isRunning: Bool`
  - `start(minutes:)`, `stop()`. A 1 s `Timer` calls `tick`.
  - `start` first quits every running app where `SpotifyRule.shouldQuit` holds.
  - It observes `NSWorkspace.didLaunchApplicationNotification`. For each launch that `shouldQuit` matches *at notification time*:
    - call `terminate()`
    - after 5 s, if it is still running **and the round is still running**, call `forceTerminate()`; if that returns false, run `NSAppleScript("tell application id \"com.spotify.client\" to quit")`
    - set `musicOffUntil = now + 3 s`
- Copy (exact strings):
  - Focus tab: buttons `25 min` / `50 min`; when running, `Stop`. Shows the remaining time `mm:ss` and the guard headline.
  - Closed notch: the remaining time while running. `music off` while `musicOffUntil` is in the future. A red dot when `needsAttention`.
  - Headlines:
    - `.clean` → `Clean · N days`
    - `.offPending` → `Off in HH:MM` (prefix `Uninstall` for that kind)
    - `.daemonDown` → `Blocker not running`
    - `.unknown` → `Blocker status unknown`
    - `.off` → `Blocker off`
    - `.notInstalled` → `Blocker not installed`
  - Guard settings: the headline, plus rows with a Copy button for `sudo notchguardctl off`, `sudo notchguardctl cancel`, `sudo notchguardctl on`, `sudo notchguardctl uninstall`. Each has this line below it:
    - off: "Blocking stays on for 24 hours of Mac time first."
    - cancel: "Stops a pending off or uninstall."
    - on: "Turns blocking back on at once."
    - uninstall: "Removes NotchGuard after 24 hours of Mac time."
  - Footer: "Paste in Terminal. It asks for your Mac password."

- [ ] **Step 1:** Implement the files and modifications above.
- [ ] **Step 2:** Build (Task 7 Step 4 command). Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 3:** Launch `app/.dd/Build/Products/Debug/boringNotch.app`. Check visually with the `computer-use` skill: the Focus tab shows `Clean · 0 days`; the Settings › Guard page shows the four commands.
- [ ] **Step 4:** Open Spotify and start a `25 min` round. Expected: Spotify quits within 5 s. Reopen it; it quits again and the closed notch shows `music off`. Press `Stop`, reopen Spotify: it stays open.
- [ ] **Step 5: Commit** (in `app/`) `feat: focus tab, closed-notch focus/guard activity, guard settings, spotify enforcer`

### Task 9: Live verification of the spec's builder checks

**Files:**
- Create: `docs/verification-2026-12.md`. Record each check's result and every decision taken. Never record a blocked domain name; refer to "list domain #N".

- [ ] **Step 1: Browsers.**
  - Safari and Chrome (both installed), normal and private window, open list domain #1. Expected: it fails to load.
  - Then test the DoH bypass in Chrome: Settings › Privacy › Use secure DNS › custom `https://1.1.1.1/dns-query`.
    - Check `chrome://policy` shows `DnsOverHttpsMode = off`.
    - If the policy isn't listed **and** the IP template loads the domain: record it, then add a follow-up task. The follow-up has the daemon re-apply a configuration profile, and the notch warns when it is missing (spec, Builder checks).
- [ ] **Step 2: iCloud Private Relay.** The owner turns it on if available and retests Safari. If the domain loads, add a follow-up task: the notch warns while Private Relay is on. If unavailable, record "not testable".
- [ ] **Step 3: Lookup speed.** Run `for d in google.com github.com apple.com; do /usr/bin/time -p dscacheutil -q host -a name $d; done` with the block present. Then **HUMAN**: `sudo notchguardctl off` cannot be used for this, because it needs 24 h. Instead compare against the same command run once before the Task 5 install, if it was recorded; otherwise skip and record "no baseline". If any lookup exceeds 1 s, record it and propose cutting the hosts list (DNS filter stays).
- [ ] **Step 4: Login Items.** The owner toggles the background item off in System Settings › Login Items for 4 minutes. Expected: the notch shows `Blocker not running`. Toggle it back on: the next run sets `lastTamper = daemonGap` and the streak resets.
- [ ] **Step 5: Captive portal.** Record "test when next on hotel/airport Wi-Fi" (accepted fallback: phone hotspot).
- [ ] **Step 6:** Commit `docs: live verification results`.
