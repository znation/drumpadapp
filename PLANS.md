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


### Reduce Motion still swells every struck pad: RootView's strike feedback animates scale and brightness unconditionally (planned 2026-12-11 by the plan role)

**Goal.** A user with the system's Reduce Motion setting on (vestibular sensitivity) still sees every struck pad swell (`scaleEffect` 1.05), brighten (`brightness` 0.12), and animate over 0.12 s (`RootView`'s pad cell, the `scaleEffect`/`brightness`/`.animation(.easeOut(duration: 0.12), value: appState.flashingPads)` chain) — grep for `accessibilityReduceMotion`/`reduceMotion` across `Sources/`, `Tests/`, `docs/`, and both archives finds nothing, so no mode adapts it. The strike feedback should honor the setting: suppress the swell/brightness motion, keep the fill-color flash (`padFillColor` switching to `Color.accentColor` while the pad is in `flashingPads`) as the strike signal — a color change is not motion and stays in both modes.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: add `@Environment(\.accessibilityReduceMotion) private var reduceMotion` to `RootView`, and a pure static next to `padAccessibilityLabel`/`connectionDotLabel` — `static func flashSwell(reduceMotion: Bool) -> (scale: Double, brightness: Double)` returning `(1.05, 0.12)` when `false` and `(1.0, 0.0)` when `true` — so the motion decision is host-testable like the other RootView statics (no SwiftUI host tests exist, per docs/invariants.md). The pad cell feeds the static's output into `scaleEffect`/`brightness`, and attaches the implicit animation only when motion is allowed (`reduceMotion ? .easeOut(duration: 0.12) : nil` on the existing `value: appState.flashingPads` animation). The fill-color flash, learning border, countdown overlay, tap/learn/record gestures, and all `AppState` behavior are untouched — view-local change.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: add one test pinning both arms — `flashSwell(reduceMotion: false)` gives scale 1.05 / brightness 0.12, `flashSwell(reduceMotion: true)` gives 1.0 / 0.0.
3. `docs/invariants.md`: add a bullet to the RootView + GrownUpsSheet section beside the `padAccessibilityLabel` bullet: the struck-pad swell is suppressed under Reduce Motion (scale 1.0, brightness 0.0, no implicit animation), the color flash is unchanged, pinned by the new test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.flashSwell(reduceMotion: false)` returns scale 1.05 and brightness 0.12; `RootView.flashSwell(reduceMotion: true)` returns scale 1.0 and brightness 0.0 — pinned by the new test in `RootViewStatusTests.swift`.
2. Verifiable by reading `RootView`: the pad cell's `scaleEffect`/`brightness` come from that static, and the 0.12 s ease-out animation is not applied when `accessibilityReduceMotion` is true; the `padFillColor` accent flash while `flashingPads` contains the pad is identical in both modes.
3. Strike, learn-retarget, record gestures, countdown, and `AppState` behavior are unchanged (view-local); `swift build` and `swift test` pass.
4. `docs/invariants.md`'s RootView + GrownUpsSheet section carries the new bullet naming the pinning test.

## Done
