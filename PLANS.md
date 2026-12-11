# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### VoiceOver users cannot tell which pads hold a session recording: the grid pad's accessibility label is identity-only (`RootView.padAccessibilityLabel(pad:)` returns "Pad N" for every pad), while `AppState.recordedPads` already mirrors the recorded-pad set live (refreshed by `sync()` on commit and emptied by `restorePadSounds()`), and the grown-ups sheet's "Recorded this session" row is the only place a blind grown-up can learn which pads were replaced — the commit announcement ("Pad N sound replaced") is transient and gone once focus moves (planned 2026-12-11 by the plan role)

**Goal.** Make a pad's VoiceOver label carry its recording state, so a blind grown-up browsing the grid hears "Pad 3, recorded" for a pad holding a session recording and "Pad 3" for a kit-sound pad — without opening the grown-ups sheet.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: change the pure static to `static func padAccessibilityLabel(pad index: Int, recorded: Bool) -> String` returning `"Pad \(index + 1)"` when `recorded` is false and `"Pad \(index + 1), recorded"` when true — keeping the 1-based wording and appending the state clause. Update the pad cell's `.accessibilityLabel(Self.padAccessibilityLabel(pad: index))` call site to pass `recorded: appState.recordedPads.contains(index)`. `recordedPads` is a `@Published` mirror, so the label re-renders the moment a recording commits or a restore clears it — no new AppState wiring.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: update `testPadLabelMatchesVisibleNumberOverlay` to the new signature (`padAccessibilityLabel(pad: 0, recorded: false) == "Pad 1"`, `(pad: 15, recorded: false) == "Pad 16"` — pinning both ends against an off-by-one) and add pins for the recorded variant: `(pad: 2, recorded: true) == "Pad 3, recorded"` and `(pad: 2, recorded: false) == "Pad 3"`. The exact wording is the contract (VoiceOver reads it verbatim), so it is pinned. The view wiring itself has no host-side SwiftUI test (docs/invariants.md) — verified by reading `RootView`; the `recordedPads` mirror's live-refresh contract is already pinned by `AppStateRecordTests`.
3. `docs/invariants.md`: update the pad-label bullet in the RootView section ("Each grid pad carries an accessibility label from `RootView.padAccessibilityLabel(pad:)`") to state the recorded-state clause and its pin.

No behavior changes: strike, learn-retarget, record gestures, flash, and the named record rotor action are untouched; the label is additive accessibility metadata.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.padAccessibilityLabel(pad: 2, recorded: true)` returns exactly "Pad 3, recorded"; with `recorded: false` it returns exactly "Pad 3" — pinned in `RootViewStatusTests`.
2. A pad cell's `.accessibilityLabel` passes `appState.recordedPads.contains(index)` — reading `RootView` shows the call site; when pad 3 holds a recording, VoiceOver on that pad reads "Pad 3, recorded", and after "Restore pad sounds" it reads "Pad 3" again (the mirror empties in `restorePadSounds()`, already pinned).
3. `swift build` and `swift test` pass with the updated pins.

_None yet._

## Done
