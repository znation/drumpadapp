# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The main screen's 16 pads are its only unlabeled interactive elements: the status dot, the ⚙️ button, and the volume slider all carry accessibility labels, but each grid pad cell has none — VoiceOver reads every pad as an unnamed shape while a visible number overlay reads "1"…"16" (planned 2026-12-11 by the plan role)

**Goal.** Give VoiceOver users the grid identity the eyes already have. `RootView`'s pad cells in the `LazyVGrid` expose only visual state — fill color, the "\(index + 1)" overlay text, flash scale/brightness, the learning-pad border — with no `.accessibilityLabel` and no button trait (grep of `Sources/` for `padAccessibilityLabel`/`accessibilityAddTraits`: no hits; the archived plan behind the dot's label covers only `connectionDotLabel`). Every other tappable control on the main screen is already labeled, so the pads are the accessibility hole in the app's core interaction surface.

**Approach.** Keep it a pure-static wording change plus two view modifiers, following the existing `RootView.connectionDotLabel`/`statusText` pattern:

1. `Sources/DrumPadApp/RootView.swift`: add `static func padAccessibilityLabel(pad index: Int) -> String` returning `"Pad \(index + 1)"` — 1-based, matching the grid's visible number overlay and `PadLayout.readingOrder` (top-left pad is index 0 → "Pad 1"). Pure statics stay host-testable; the view body stays read-verified (no host-side SwiftUI tests exist, per `docs/invariants.md`).
2. On each pad cell in the `LazyVGrid`'s `ForEach(PadLayout.readingOrder(), id: \.self)` block, chain `.accessibilityLabel(Self.padAccessibilityLabel(pad: index))` and `.accessibilityAddTraits(.isButton)` on the `RoundedRectangle`. No behavior changes: the tap gesture, learning retarget, zero-distance drag record gesture, flash scale/brightness, and countdown overlay stay exactly as they are; the accessibility label is additive metadata, not a visible change.
3. Tests: extend `Tests/DrumPadAppTests/RootViewStatusTests.swift` with `testPadLabelMatchesVisibleNumberOverlay` — `padAccessibilityLabel(pad: 0)` == "Pad 1" and `padAccessibilityLabel(pad: 15)` == "Pad 16", pinning both ends against an off-by-one; the existing dot/status/degraded-note pins stay untouched.
4. `docs/invariants.md`: extend the top-bar static-wording bullet (the one pinning `statusText`/`connectionDotLabel`/`degradedAudioNote`) with the pad-label guarantee: each grid pad carries `RootView.padAccessibilityLabel(pad:)` ("Pad 1"…"Pad 16", 1-based reading order) plus a button trait, pinned by `RootViewStatusTests`.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With VoiceOver on, focusing any grid pad announces "Pad N" (N = 1…16, row-major reading order — the top-left pad announces "Pad 1") and announces as a button; the announcement matches the pad's visible number overlay.
2. Nothing about behavior changes: tap strikes, learn-mode retarget, long-press recording, the flash scale/brightness, and the recording countdown overlay all work exactly as before, and the pre-existing `RootViewStatusTests` pins (status line, dot label, degraded note) still hold.
3. `swift test` stays green with the two-endpoint label test (index 0 → "Pad 1", index 15 → "Pad 16") added.
4. `docs/invariants.md`'s RootView wording section states the pad-label guarantee in the same commit.

**Plausible-bug guard.** The realistic failure is an off-by-one: a 0-based label would announce "Pad 0"…"Pad 15" while the overlay shows 1–16, desynchronizing VoiceOver from the visible grid — the endpoint test (0 → "Pad 1", 15 → "Pad 16") fails on it.

## Done
