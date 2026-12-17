# Cat Closes Blocked Tabs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** a cat drops out of the notch and swats; blocked tabs close on the swat.

**Architecture:** new `CatPanel` (click-through NSPanel + SwiftUI `CatView`) in the app's `NotchGuard/` folder (synced group, auto-added to target). `TabGuard.sweep()` starts one cat run, then closes tabs 1.2 s later on its own queue.

**Tech Stack:** Swift, SwiftUI, AppKit, NSAppleScript. macOS 14.0 target.

**Spec:** `docs/2026-12-17-cat-tab-close-design.md`

## Global Constraints
- Original cat drawn from SwiftUI shapes; no NotchMate assets.
- Close timer 1.2 s, independent of the animation. Whole run ~1.5–1.8 s.
- Reduce Motion (`NSWorkspace.shared.accessibilityDisplayShouldReduceMotion`): fade only.
- Daemon and DNS block untouched.

## Review Focus
- Tabs moved/closed by the user during the 1.2 s wait: re-list tabs at swat time and close by fresh indexes, never by indexes captured before the wait.
- Sweep timer fires (every 3 s) while a run is pending: skip, no second cat, no double close.
- Blocked tabs in Safari and Chrome at once: one cat, both closed.
- Non-notch / external main screen: cat still centred at top of the built-in screen (fallback `NSScreen.main`).
- Panel must never take clicks or focus (`ignoresMouseEvents`, `canBecomeKey == false`).

No unit-test target exists in the app; each item is checked in Task 2's live test.

---

### Task 1: CatPanel + CatView

**Files:**
- Create: `app/boringNotch/NotchGuard/CatPanel.swift`

**Interfaces:**
- Produces: `@MainActor final class CatPanel { static let shared; func play() }` — shows panel, runs animation, orders out after ~1.8 s. Calling `play()` while playing is a no-op.

- [ ] Step 1: `CatPanel` wraps an NSPanel set up like `BoringNotchWindow` (clear, non-activating, `.mainMenu + 3`, all spaces, `ignoresMouseEvents = true`). Frame: 140 wide, top edge at screen top, height = notch height (`safeAreaInsets.top`, 0 if none) + 100, centred on the screen with `safeAreaInsets.top > 0`, else `NSScreen.main`.
- [ ] Step 2: `CatView(reduceMotion:)`: head circle, two ear triangles, eyes, nose, whiskers, one paw. Keyframes: start hidden under the notch, drop (spring, 0.35 s), paw swat at ~0.8 s, climb back from 1.25 s. Reduce Motion: opacity 0→1→0, no offsets.
- [ ] Step 3: Build: `xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -derivedDataPath ../.derived build` → `BUILD SUCCEEDED`.

### Task 2: TabGuard uses the cat

**Files:**
- Modify: `app/boringNotch/NotchGuard/TabGuard.swift` (`sweep()`)

**Interfaces:**
- Consumes: `CatPanel.shared.play()`

- [ ] Step 1: In `sweep()`: if `pending`, return. If any running browser has a blocked tab: `pending = true`, `DispatchQueue.main.async { CatPanel.shared.play() }`, `queue.asyncAfter(1.2)` → re-list tabs per browser, close blocked ones (highest window/index first), `pending = false`. `pending` is touched only on `queue`.
- [ ] Step 2: Build as above → `BUILD SUCCEEDED`.
- [ ] Step 3: Live test: relaunch app, open a blocklisted domain as a new Safari tab, take screenshots at ~0.6 s and ~1.0 s after the next sweep → cat visible under notch; blocked tab count 0 within 5 s; unblocked tabs untouched (same count minus blocked).
- [ ] Step 4: Commit `feat: cat pops out of the notch and swats blocked tabs closed`.
