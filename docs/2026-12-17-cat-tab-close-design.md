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
