# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned
_None yet._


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
