# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned
### Grown-up state transitions are silent to VoiceOver users: arming/disarming remap learn, arming a record gesture, committing a recording, resetting the remap, and the "Test all pads" sweep are visible only through on-screen color, border, or row title, so a blind grown-up gets no announcement that a gated action took effect — every interactive control now carries a label (pads, status dot, slider, gated rows), but no state transition is ever announced (grep of `Sources/` for `UIAccessibility` finds no hits) (planned 2026-12-11 by the plan role)

**Goal.** VoiceOver announces the four grown-up-facing state transitions that are currently visual-only, so a blind grown-up knows remap learn armed, a recording committed to pad N, the remap reset, and when the kit sweep starts and ends.

**Approach.**
1. New `Sources/DrumPadApp/AccessibilityAnnouncer.swift` — the repo's only file referencing `UIAccessibility`, following the `PadHaptics.swift`/`ScreenAwake.swift` seam pattern: `protocol AccessibilityAnnouncer { func announce(_ text: String) }`, a no-op `SilentAnnouncer` default, and a `SystemAnnouncer` under `#if canImport(UIKit)` that calls `UIAccessibility.post(notification: .announcement, argument: text)` (macOS host stays silent — no availability break on this host's build). Each transition's wording is a pure static string constant so tests pin it.
2. `AppState.init` gains `announcer: AccessibilityAnnouncer = SilentAnnouncer()` (mirroring `hapticsStore: HapticsStore = NoHapticsStore()`), stored private; the production construction site in `Sources/DrumPadApp/DrumPadApp.swift` (the one passing `UserDefaultsHapticsStore()`) passes `SystemAnnouncer()`.
3. Fire announcements only on real state changes:
   - `startLearning(pad:)` after the validity guard passes: armed announcement naming the pad.
   - `stopLearning()` when `learningPad != nil`: stopped announcement (no announcement when already disarmed).
   - The `recording.onRecordingPadChange` closure when the pad is non-nil: recording announcement naming pad N (1-based, matching `padAccessibilityLabel`); the `recording.onOverrideCommit` closure: "pad N sound replaced" announcement.
   - `runTestSweep()`: start announcement at entry; end announcement in the existing `defer` (however the sweep ends).
   - `clearRemap()`: reset announcement.
4. Tests in `Tests/DrumPadAppTests/`: a recording fake announcer (alongside the existing shared fakes in `AppStateTestSupport.swift`) pins which announcement fires for each transition and that no-op paths (invalid pad to `startLearning`, already-nil `stopLearning`, sweep guard refusal) announce nothing; wording tests pin each constant.
5. `docs/invariants.md`: extend the "AppState (app-target state bridge)" section — transitions announce exactly once on a real change, the default announcer is silent, and `UIAccessibility` is referenced only inside the seam file.

**Files touched:** new `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`, `Tests/DrumPadAppTests/` (fake + tests), `docs/invariants.md`.

**Acceptance criteria:**
1. With a fake announcer injected, arming remap learn announces the armed wording once, disarming announces the stopped wording once, and an invalid-pad arm or an already-disarmed stop announces nothing.
2. Arming a record gesture announces the pad being recorded (1-based), and committing a recording announces that pad N's sound was replaced.
3. Starting the "Test all pads" sweep announces its start, and — completion, cancellation, or backgrounding — announces its end exactly once via the existing defer.
4. A default-constructed `AppState` announces nothing; the production app wires `SystemAnnouncer`; grep of `Sources/` for `UIAccessibility` matches only `AccessibilityAnnouncer.swift`.
5. `swift build` succeeds on the macOS host (no UIKit import outside the `#if canImport(UIKit)` guard), and the new tests pin every announcement's wording and firing point.



## Done
