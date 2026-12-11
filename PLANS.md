# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### VoiceOver users cannot record: the record gesture is a zero-distance drag on each pad (`RootView`'s `DragGesture(minimumDistance: 0)` routed through `beginRecord(onPad:)`), and VoiceOver has no drag or long-press — a pad's double-tap fires only the tap gesture (strike, or learning retarget). The grown-ups sheet's gated rows were already made VoiceOver-operable with named/default accessibility actions (docs/invariants.md's "VoiceOver operability" bullet), and the pads carry identity labels only (`padAccessibilityLabel` + `.isButton`, zero `accessibilityAction` calls in `RootView.swift` by grep) — so a blind grown-up can never arm a recording at all, while the record arm/commit announcements already exist for when one is armed by touch (planned 2026-12-11 by the plan role)

**Goal.** A VoiceOver grown-up can record any pad with the same arm/stop semantics the touch drag has: a named rotor action on each pad arms the record gesture (through the existing mic pre-prompt gate), and while any recording is in flight that action on any pad ends it — committing exactly as release-on-pad does. Touch behavior is untouched.

**Approach.**
1. `Sources/DrumPadApp/RootView.swift`: add a pure static next to `padAccessibilityLabel` — `static func padRecordActionName(recording: Bool) -> String` returning `"Record"` for `false` and `"Stop recording"` for `true`, matching the host-testable statics pattern (`GrownUpsSheet.remapRowTitle`'s Start/Stop wording is the precedent). On each pad cell, chain `.accessibilityAction(named: Self.padRecordActionName(recording: appState.recordingPad != nil)) { ... }` after the existing `.accessibilityAddTraits(.isButton)`: the closure is `if appState.recordingPad != nil { Task { await appState.recordRelease() } } else { beginRecord(onPad: index) }` — the in-flight gesture is app-wide single (`recordingPad` is one mirror), so the stop branch ends whichever pad holds it. `beginRecord` already routes through `RecordPromptGate` (the pre-prompt shows on the first press while `.notDetermined`; the alert's answer path `promptGate.answer(granted:)` returns the pending pad without needing a live drag, so the VoiceOver-armed press survives the prompt), and `recordRelease()` ends the in-flight gesture on whichever pad holds it — the same call the drag's `.onEnded` makes. The 8 s auto-cap remains the backstop if the action is never invoked again.
2. Learn-mode safety needs no new code: `AppState.recordPress`'s existing `learningPad == nil` guard refuses the arm while remap learn is armed, and the sheet-dismissal path clears `learningPad` — the named action inherits both.
3. Tests: the wording static is pinned in `Tests/DrumPadAppTests/RootViewStatusTests.swift` alongside the existing `padAccessibilityLabel` pins (`padRecordActionName(recording: false) == "Record"`, `(recording: true) == "Stop recording"`). The view wiring itself has no host-side SwiftUI test (docs/invariants.md): verified by reading `RootView`, and the arm/stop contracts it calls (`recordPress`, `recordRelease`, the `RecordPromptGate` routes) are already pinned by `AppStateRecordTests` and `RecordPromptGateTests`.
4. `docs/invariants.md`: extend the RootView-section "VoiceOver operability" area (currently the sheet's gated rows) with the pad sibling — each pad cell exposes a named rotor action whose wording follows `recordingPad` ("Record" / "Stop recording"): activating it arms the record gesture through `beginRecord`/`RecordPromptGate` when none is in flight, and ends the in-flight gesture through `recordRelease` when one is; the default double-tap action (strike / learning retarget) and all touch gestures are unchanged. Name the pinning wording test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. `RootView.padRecordActionName(recording:)` returns `"Record"` when no recording is in flight and `"Stop recording"` when one is, pinned by the new `RootViewStatusTests` cases.
2. With VoiceOver on, each pad exposes the named rotor action; activating it while no recording is in flight routes through `beginRecord(onPad:)` — permission `.granted` arms the gesture via `recordPress` (existing pinned contract), `.notDetermined` shows the pre-prompt whose Allow answer presses the same pad, `.denied` does nothing.
3. While `appState.recordingPad != nil`, activating the action on any pad calls `recordRelease()`: the in-flight gesture commits exactly as the touch drag's release does (existing `AppStateRecordTests` contract), and the pad's countdown mirror clears.
4. With remap learn armed, the named action arms nothing (`recordPress`'s existing `learningPad` guard refuses); after the sheet is dismissed, it arms normally.
5. Touch behavior is unchanged: tap strikes (or retargets learning), drag records, and the default VoiceOver double-tap on a pad still strikes — the named action is additive rotor metadata, verified by reading `RootView`.
6. `swift build` and `swift test` pass, and the invariants bullet names the pinning test.

## Done
