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

## Done
