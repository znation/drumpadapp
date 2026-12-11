# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Haptic feedback is always on and a grown-up cannot turn it off: every mapped strike fires the same fixed haptic transient, with no store, toggle, or read-out anywhere (planned 2026-12-11 by the plan role)

**Goal.** The brief puts every configurable thing behind the grown-ups gesture, but haptics is the one feedback the grown-ups sheet cannot configure: `AppState.playStrike` fires `haptics.trigger()` unconditionally for every non-nil strike outcome, `SystemHaptics` runs a `CHHapticEngine` for the whole session on device, and nothing anywhere reads, gates, or persists a haptics preference (grep for `hapticsEnabled`/`HapticsStore`/haptics toggle across `Sources/`, `Tests/`, `docs/`, and both archives: no hits). A grown-up who wants the taps silent — battery, a sensitive child, a quiet room — has no way to ask. Add a persisted on/off toggle, defaulting to on because haptics-on-trigger is part of the brief's core experience.

**Approach.** Follow the `VolumeStore.swift` seam pattern exactly (protocol seam + `UserDefaults` backend + no-op test default):

1. New `Sources/DrumPadApp/HapticsStore.swift`: `protocol HapticsStore { func load() -> Bool?; func save(_ value: Bool) }`; `UserDefaultsHapticsStore` (suite `"drumpadapp"`, key `"hapticsEnabled"`) reading with `object(forKey:)` and an `NSNumber`/`Bool` cast so a missing key AND stored garbage both return nil (the `VolumeStore.load` missing-vs-mute comment is the precedent — nil must never read as "off"); `NoHapticsStore` (load nil, save no-op) as the tests/previews default.
2. `Sources/DrumPadApp/AppState.swift`: new init parameter `hapticsStore: HapticsStore = NoHapticsStore()` after `volumeStore`; `@Published private(set) var hapticsEnabled: Bool` initialized `hapticsStore.load() ?? true`; `func setHapticsEnabled(_ enabled: Bool)` assigns the flag and calls `hapticsStore.save(enabled)`; `playStrike` becomes `if hapticsEnabled { haptics.trigger() }` (the gate sits inside `playStrike`, so the nil-outcome silence contract is untouched); `launch` passes `hapticsStore: UserDefaultsHapticsStore()` alongside `volumeStore: UserDefaultsVolumeStore()`.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: in the `Section("Sounds")` block, add a plain-tap `Toggle("Haptic feedback", isOn: ...)` bound through `appState.setHapticsEnabled` — the same non-destructive plain-tap harmlessness class as the test-sweep button already in that section (flipping it stores a config bit and nothing else; no `LongPressRow` gate).
4. Tests: `Tests/DrumPadAppTests/AppStateTestSupport.swift`'s `makeState` gains `hapticsStore: HapticsStore = NoHapticsStore()` passed through like `volumeStore`; new `Tests/DrumPadAppTests/AppStateHapticsTests.swift` — a strike with the haptics spy counts 1 trigger while enabled and 0 while disabled (audio still plays either way); `setHapticsEnabled(false)` reaches the fake store's `save`; a store whose `load()` returns nil leaves the flag true; a store returning false starts the flag false; `HapticsStore` round-trip through a fake store; plus a `GrownUpsSheetWordingTests` pin that the Sounds section renders the "Haptic feedback" toggle label.
5. `docs/invariants.md`: add `HapticsStore.swift` (suite `"drumpadapp"`, key `"hapticsEnabled"`, nil-degrades-to-on) to the "App persistence seams" section, and add the toggle + gate bullet to the AppState / RootView+GrownUpsSheet sections.

**Files touched.** `Sources/DrumPadApp/HapticsStore.swift` (new), `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateTestSupport.swift`, `Tests/DrumPadAppTests/AppStateHapticsTests.swift` (new), `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. On a host with haptics available, a mapped strike fires the haptic transient by default; after a grown-up flips the toggle off, a strike still plays its sound but no haptic trigger fires — and the flag reads false again after relaunch, because `setHapticsEnabled` persisted it and `AppState`'s init reloads it (`HapticsStore.load() ?? true` is the only default path).
2. A fresh install (nothing ever stored) and a store holding garbage both come up haptics ON: the flag is `load() ?? true`, and the store's `object(forKey:)`-based load returns nil for both cases, pinned by tests that drive a fake store returning nil and a fake store returning false.
3. The toggle is a plain tap in the grown-ups sheet's Sounds section (no long-press gate), pinned by the wording test; the existing test-sweep, recording, and remap rows in the same sections are unchanged.
4. `swift test` stays green; the test sweep and recording paths gain no haptics behavior (the sweep plays sound only and never routes through `playStrike`'s gate change).

**Plausible-bug guard.** The realistic failures are a default flip (`?? false` would ship fresh installs with haptics off, contradicting the brief's core experience — criterion 2's nil-load test fails on it) and a gate placed above the nil-outcome check (which would change the silent-strike contract — the pinned strike tests catch a trigger-count change on nil outcomes).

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
