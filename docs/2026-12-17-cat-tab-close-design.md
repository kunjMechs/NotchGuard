# Cat closes blocked tabs (approved 2026-12-17)

**Why:** a tab vanishing abruptly feels harsh; a cat that pops out of the notch and swats it closed feels kind.

**Approaches:** (1) cat pops out of the notch and swats — picked: fixed spot, small, fits a notch app. (2) cat walks to the browser's tab bar — rejected: needs browser window geometry and a full-screen overlay, more fragile.

**Design**
- `CatPanel`: click-through transparent NSPanel (same setup as `BoringNotchWindow`), centred under the notch on the built-in screen, shown only during the animation.
- Cat: original SwiftUI shapes, no NotchMate art. Drop from notch, paw swat, climb back (~1.5 s).
- `TabGuard`: a sweep that finds blocked tabs starts one cat run; all blocked tabs close at the swat. No new sweep while a run is pending.
- The close fires on its own 1.2 s timer, independent of the animation.
- Reduce Motion: fade in/out, no movement.

**Non-goals:** cat for Spotify quits, sounds, outfits/pets. Daemon and DNS block unchanged.

**Check:** Safari A/B test — cat visible, blocked tab closed within ~5 s.

## v2 (2026-12-17, replaces the notch pop-out): walking 3D cat
The owner picked mockup D (real 3D, walks). Original cat built from SceneKit primitives (`CatModel`), played on a full-screen
click-through overlay (`CatStage`). Timeline and tab-position estimate are pure code in FocusCore (`CatScript`, `TabGeometry`, tested).
- Tabs: cat enters from the nearer screen edge, walks the browser window's top edge (or the tab row when the window is full height), swats; `TabGuard` closes at `swatTime` on its own timer.
- Spotify: `SpotifyCat` sends the cat at 9:40 of a launch, then quits Spotify on the swat; the root daemon's 10-min kill stays the backstop (daemon unchanged).
- Tab x is estimated (tabs share the strip evenly; Safari insets 10/10, Chrome 80/100 unmeasured). Reduce Motion: no cat, act at once.
- Rejected: realistic paid models (cost), AI-video frames (fixed angles), primitives-only look accepted by the owner.
