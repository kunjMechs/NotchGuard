# NotchGuard — design

Date: 2026-12-16 · Scope: personal use, one MacBook, Apple Silicon, macOS 27

## Intent

Two personal add-ons, living in a notch app:

1. **Adult-content blocker.** Adult sites are blocked. It must be on all the time, not only during focus, and hard to undo on impulse.
2. **Spotify off while working.** Spotify should not run during a focus round.

Why a new build: NotchMate (reverse-engineered 2026-12-16) only closes tabs in 7 browsers while its timer runs, and quitting the app turns it off. That is too weak for an always-on blocker. NotchMate also has no plugin API, so nothing can be added to it.

## Goals

- Adult sites are blocked in every browser, private windows and every app, at all times.
- Turning the blocker off takes the Mac password **and** a 24-hour wait that cannot be skipped. The request can be cancelled during the wait.
- If anything removes the block (hosts edited, DNS changed), it comes back within about 1 minute.
- The notch shows the clean streak (days the blocker has been on) and any pending off-request countdown.
- During a focus round Spotify is quit, and quit again if reopened. The notch shows "music off".

## Non-goals

- Distribution, signing, notarization, licensing. Personal build, run from Xcode/local build.
- A general site/app blocker with lists and groups (NotchMate-style). Only adult content and Spotify.
- Blocking the Spotify web player (open.spotify.com). Not requested.
- Stopping a determined admin. The owner is an admin; `sudo launchctl bootout` plus deleting files will always beat option B. The planned upgrade for that is option C (below), not more code.
- Accountability features (reports to another person, screenshots).

## Anti-goals (failure even if it "works")

- A blocker that is off whenever the notch app is not running, crashed or quit.
- Any instant off switch, hidden or not, including a debug flag left in the build.
- Breaking normal browsing: lookups noticeably slower, or everyday sites wrongly blocked.
- Showing blocked domain names anywhere in the UI (the list must never be browsable from the app).

## Constraints

- macOS 27, Apple Silicon, single admin user account.
- The notch fork must stay GPL-3.0 (boring.notch licence). Fine for personal use.
- Blocklist: StevenBlack/hosts `alternates/porn-only/hosts` (MIT, 76,843 domains on 2026-12-16).
- DNS filter: Cloudflare for Families, adult + malware: `1.1.1.3`, `1.0.0.3`, `2606:4700:4700::1113`, `2606:4700:4700::1003`.

## Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| **A. App-level** (notch app closes blocked tabs) | Simple; off when app is quit; misses non-scripted browsers | Rejected: fails the main goal |
| **B. System-level, separate root daemon + notch UI** | Covers all browsers/apps; survives app quit; 24 h off delay; admin can still force-remove | **Picked by the owner** |
| C. B + Screen Time "Limit Adult Websites", passcode held by a trusted person | Strongest; needs another person | Optional later upgrade; setup steps only, no code |

How it gets built (Claude's call, the owner handed over the how):

| Approach | Trade-off | Verdict |
|---|---|---|
| **Fork boring.notch** + separate daemon | Notch UI, music, calendar, file shelf already exist; add 3 small features | **Picked** |
| Own Swift notch app from scratch | Full control; weeks of UI work already solved upstream | Rejected |
| No notch: daemon + menu-bar script | Least work; not what the owner asked for | Rejected |

## Design

Two parts. The daemon does all blocking; the notch app only shows state and sends requests. Quitting the app never affects blocking.

### Part 1 — `notchguardd` (root daemon)

- Installed once with `sudo ./install.sh`. Files:
  - `/Library/Application Support/NotchGuard/` (root:wheel, 755): daemon, blocklist snapshot, `state.json` (world-readable).
  - `/Library/LaunchDaemons/com.kunj.notchguard.plist`: `RunAtLoad`, `KeepAlive`, runs every 60 s and on `WatchPaths` `/etc/hosts`.
- Each run, while enabled:
  1. **Hosts block.** Make sure `/etc/hosts` contains the blocklist between `# >>> NotchGuard` and `# <<< NotchGuard`, entries `0.0.0.0 <domain>`. Lines outside the markers are never touched. If missing or changed, rewrite and flush (`dscacheutil -flushcache; killall -HUP mDNSResponder`). Log a tamper event.
  2. **DNS.** For every network service from `networksetup -listallnetworkservices`, make sure DNS is the 4 Cloudflare Family addresses. If not, set it and log a tamper event.
  3. **Browser secure-DNS.** Close the DNS-over-HTTPS bypass in installed browsers (see Builder checks). Re-apply if removed. Preferred mechanisms, because they need no user approval and the daemon can re-apply them:
     - a second hosts section blocking known public DoH hostnames (e.g. `dns.google`, `cloudflare-dns.com`, `mozilla.cloudflare-dns.com`, `dns.quad9.net`, `doh.opendns.com`), leaving the Cloudflare **family** DoH endpoint reachable;
     - Firefox `policies.json` with `DNSOverHTTPS: {Enabled: false, Locked: true}`.
     - A configuration profile is used only if testing shows the two above don't hold. A profile needs manual approval in System Settings and can be removed with one click, so if one is used, the notch warns while it is missing.
  - **Network scope.** On 2026-12-16 this Mac has only Wi-Fi and Thunderbolt Bridge, and no VPN apps. DNS is forced on every service. If a VPN is added later, revisit.
  - **Captive portals.** No DNS exception, ever: an exception would be a bypass. If a hotel or airport login page fails, use the phone hotspot. Accepted.
- **Off request.** Two request types, same rules: `off` (disable; daemon stays installed and idle) and `uninstall` (disable, then remove the LaunchDaemon and all files).
  - The request file lives in a root-only folder (e.g. `/Library/Application Support/NotchGuard/requests/`). Writing it needs the Mac password: the app does an admin-authorised write, or the owner runs `sudo notchguardctl off|uninstall`; builder picks.
  - The daemon never trusts a time written in the file. It records when it **first saw** the request.
  - The 24 h wait is counted with a clock that ignores the wall clock (e.g. `mach_continuous_time`, accumulated across reboots in `state.json`). Moving the system clock never shortens the wait.
  - At ≥ 24 h: remove the hosts block and DoH blocks, restore DNS to what it was at install time (saved in `state.json`), remove browser policies, set `enabled: false`, delete the request. For `uninstall`, also remove the daemon and files.
  - Deleting the request (notch "Cancel" or `sudo notchguardctl cancel`) cancels it.
- **Turning on again** (after `off`): notch button or `sudo notchguardctl on`. Instant. Streak restarts. After `uninstall`, turning on means `sudo ./install.sh` again.
- **Daemon down.** If `state.json` has not been updated for more than 3 minutes, the notch app shows a loud warning and the streak resets. This covers the System Settings › Login Items › "Allow in the Background" toggle, which can stop the daemon with one click plus the password. Stopping that toggle itself is an accepted limit of option B; option C is the upgrade.
- **Blocklist refresh**: weekly download of the StevenBlack porn-only list. On any failure, keep the current snapshot. Never shrink the list by more than 20% in one refresh (guards against a broken download).
- **`state.json`**: `enabled`, `enabledSince`, `offRequestedAt` (or null), `offAt` (or null), `lastTamper` (time + kind), `listCount`, `listUpdatedAt`, `originalDNS`. No domain names.
- **Uninstall** happens only through the `uninstall` request (24 h wait, as above).

### Part 2 — notch app (fork of TheBoredTeam/boring.notch)

Add to the fork:

1. **Guard status** in the notch: "Clean · N days" from `enabledSince`; while an off-request is pending, "Off in HH:MM · Cancel". A tamper event in the last 24 h shows a small warning. Reads `state.json` (poll every ~30 s or watch the file).
2. **Guard controls** (in settings, not on the closed notch): Request off (asks password, explains 24 h wait), Cancel request, Turn on.
3. **Focus timer**: start/stop from the notch, 25 / 50 min presets, remaining time shown on the closed notch.
4. **Spotify rule**: when a round starts, quit `com.spotify.client` (`NSRunningApplication.terminate()`; `forceTerminate()` if still running after 5 s). Watch `NSWorkspace.didLaunchApplicationNotification` during the round and quit it again on each launch, showing "music off" for a few seconds. Nothing happens outside a round.

### Option C setup (manual, no code)

System Settings → Screen Time → Content & Privacy → turn on → Store/Web content → "Limit Adult Websites". Set a Screen Time passcode, typed by the trusted person so the owner never knows it.

## Builder checks (must be verified on this Mac before calling it done)

- Blocking works in Safari, Chrome, Brave, Arc, Edge, Firefox, each in a private window too. Test with a known adult domain from the list; never paste the list into chat or logs.
- **Browser DNS-over-HTTPS bypass**: confirm whether each Chromium browser and Firefox bypass the hosts file and system DNS when "secure DNS" is on, and close it. Candidates: Chromium policy `DnsOverHttpsMode=off` (a configuration profile may be needed for it to count as mandatory policy); Firefox `policies.json` `DNSOverHTTPS: {Enabled: false, Locked: true}`. Pick whatever actually holds; document it.
- **iCloud Private Relay** and VPN apps can route around system DNS. Check whether Safari with Private Relay on is still blocked by the hosts file; if not, the notch warns while Private Relay is on.
- `/etc/hosts` with ~77k lines: measure lookup time on normal sites before/after. If noticeably slow, keep DNS filtering and cut hosts to a smaller list; record the decision.
- Captive-portal Wi-Fi (hotel, airport) still reaches its login page with fixed DNS.
- Tamper: edit `/etc/hosts` and change DNS by hand; both restored within about 1 minute.
- Off path: a request < 24 h old does nothing; ≥ 24 h turns everything off and restores original DNS; cancel works.

## Tests

- Daemon logic gets a self-check script that runs it against temp paths (hosts file, state, request file, fake clock, stubbed `networksetup`) and asserts: block inserted between markers and lines outside kept; tamper restored; off-request < 24 h ignored, ≥ 24 h honoured; cancel works; bad refresh keeps the old list.
- Spotify rule: a small unit test with a fake app list, or a manual check documented in the README.

## Left to the builder

- Daemon language (shell or a small Swift binary); exact file paths beyond the ones above; how the password is asked for at off-request time.
- Notch UI look, as long as it fits boring.notch's style.
- Repo layout under `~/Personal/NotchGuard/` (suggested: `app/` fork, `guard/` daemon + installer, `docs/`).

## Calls made by Claude (the owner to check)

- Picked forking boring.notch over building from scratch.
- Spotify rule applies only during focus rounds, not whole work hours.
- 24 h wait, weekly list refresh, 20% shrink guard, timer presets 25/50 min.
- Streak = days since blocker last turned on; also resets if the daemon is found down.
- `off` keeps the daemon installed; `uninstall` is a separate request with the same 24 h wait.
- 24 h wait counted by a clock that ignores the system clock; daemon records the request time itself.
- Stopping the daemon via Login Items is an accepted limit of B, answered with a loud warning plus streak reset.
- DoH bypass closed with hosts entries + Firefox policy first; configuration profile only if needed.
- No DNS exception for captive portals; phone hotspot is the fallback.
