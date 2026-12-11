# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Dismissing the grown-ups sheet cancels an armed remap learn mode (planned 2026-12-11 by the plan role)

**Goal.** `RootView` presents `GrownUpsSheet` via `.sheet(isPresented: $showingGrownUps)`
with no dismiss handling (`Sources/DrumPadApp/RootView.swift` — the sheet modifier has no
`.onDismiss`). A grown-up who long-presses "Start remap" (arming `AppState.learningPad = 0`,
`GrownUpsSheet`'s remap row) and then dismisses the sheet without striking a hardware pad
leaves learn mode armed indefinitely, with three user-visible consequences:

- hardware strikes bind their note to pad 1 instead of playing it — `routeStrike` →
  `routedOutcome` (`Sources/DrumPadApp/AppState.swift`) takes the learn branch whenever
  `learningPad != nil` and consumes the strike;
- an on-screen pad tap re-arms learning instead of striking (`RootView`'s tap branch on
  `appState.learningPad != nil`), so the child's taps play nothing;
- `recordPress(pad:)` returns early while `learningPad != nil`, silently blocking recording.

The only recovery is reopening the sheet and tapping "Stop learning". The brief's premise is
that neither a child mashing pads nor a grown-up who changes their mind leaves the session
half-configured; a dismiss-without-striking is the ordinary abandon path (swipe-down, or the
sheet's own dismiss), and today it strands the session. Grep finds no dismiss handling or
cancel-on-close anywhere: `stopLearning()` exists and is pinned
(`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `testStopLearningRestoresNormalTriggering`),
but nothing calls it when the sheet closes.

**Approach.** One wiring line — the state change already exists and is tested.

1. `Sources/DrumPadApp/RootView.swift` — add `.onDismiss { appState.stopLearning() }` to the
   `GrownUpsSheet` sheet modifier. `.onDismiss` fires whenever the sheet closes for any
   reason, so every abandon path is covered. The completed-remap path is unaffected: a
   successful bind consumes `learningPad = nil` inside `routedOutcome` before any dismissal,
   so `stopLearning()` on dismiss is a no-op then. Learn mode while the sheet stays open is
   unchanged (the "Stop learning" row still works).
2. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp" section's
   child-safety bullet (the one already noting "No host-side SwiftUI test exists … the gate
   itself is verified on a device") with the dismissal guarantee and its read-verification.

No change to `AppState`, `GrownUpsSheet`, or DrumPadCore: the dismiss cancels via the
existing, pinned `stopLearning()` seam, so no new app-layer state surface — and per the
repo's established pattern for pure view wiring (the merged grown-ups-sheet plan verified
its top-bar/sheet criteria "by reading `RootView`"), the wiring is read-verified while the
state-level guarantee keeps its existing test pins.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. **Dismissal cancels learn mode (verifiable by reading `RootView`):** the `GrownUpsSheet`
   sheet modifier carries an `.onDismiss` that calls `appState.stopLearning()`; no other
   sheet or dismiss path in the app touches `learningPad`.
2. **The stranded-session outcomes are gone once the sheet closes:** after arming learn mode
   and dismissing the sheet, `learningPad` reads nil (the state change is the existing,
   pinned `stopLearning()` — `testStopLearningRestoresNormalTriggering` shows a strike
   afterwards triggers normally and `testRecordPressWhileLearningIsRefused`'s refusal no
   longer applies), so a hardware strike plays its mapped sound, an on-screen tap strikes
   instead of re-arming, and `recordPress` proceeds.
3. **A completed remap is unchanged:** the successful-bind path (`routedOutcome` clearing
   `learningPad` and persisting) and every existing remap, record, and strike test pass
   without modification; `swift build` and `swift test` pass.
4. `docs/invariants.md`'s RootView/GrownUpsSheet child-safety bullet states the guarantee —
   dismissing the grown-ups sheet cancels an armed learn mode, so a strike after dismissal
   triggers normally and no half-configured state survives a sheet close — and names
   `testStopLearningRestoresNormalTriggering` as the state-level pin.

### Resetting the remap also cancels an armed remap learn mode (planned 2026-12-11 by the plan role)

**Goal.** `AppState.clearRemap()` (`Sources/DrumPadApp/AppState.swift`) erases every manual
binding and re-derives auto-map, but it never touches `learningPad`. The grown-ups sheet keeps
both remap rows live at once (`Sources/DrumPadApp/GrownUpsSheet.swift` — "Start remap" and
"Reset remap" sit in the same Remap section, each behind its own 0.6 s long-press, with no
mutual exclusion), so a grown-up who arms learn mode and then long-presses "Reset remap"
instead is left with the same stranded session the sheet-dismiss path produces: `learningPad`
still reads 0, so the very next hardware strike takes the learn branch of `routeStrike` →
`routedOutcome` and is written back as a manual binding on pad 0 — immediately undoing the
reset the grown-up just performed — on-screen taps retarget learning instead of striking
(`RootView`'s tap branch on `learningPad != nil`), and `recordPress` stays refused. Grep
confirms no code path disarms learn on reset: `clearRemap` is the only reset entry point and
calls only `session.clearRemap()`, `remapStore.save`, and `sync()`; the existing remap tests
(`Tests/DrumPadAppTests/AppStateRemapTests.swift`) assert nothing about `learningPad` around
`clearRemap`. The brief's premise — a grown-up who changes their mind does not leave the
session half-configured — covers this abandon path.

**Approach.** One state line — the disarm seam already exists and is tested.

1. `Sources/DrumPadApp/AppState.swift` — in `clearRemap()`, set `learningPad = nil` (the same
   seam `stopLearning()` uses) before the `sync()` call, with a comment noting that a reset
   supersedes any armed learn gesture. The completed-bind path is unaffected: a successful bind
   already clears `learningPad` inside `routedOutcome`, so reset-after-bind is unchanged.
2. `Tests/DrumPadAppTests/AppStateRemapTests.swift` — add a test that arms learn mode with
   `startLearning(pad: 4)`, calls `clearRemap()`, and asserts `learningPad` reads nil; plus a
   strike test modeled on `testStopLearningRestoresNormalTriggering` showing that after
   arm-then-reset a hardware strike triggers its mapped sound instead of binding.
3. `docs/invariants.md` — extend the "AppState (app-target state bridge)" section with the
   guarantee and its new test pin.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. **Reset disarms learn mode (test-pinned):** after `startLearning(pad:)` followed by
   `clearRemap()`, `learningPad` reads nil — a new test in `AppStateRemapTests` asserts it.
2. **Strikes after a reset-while-learning trigger normally:** the test from criterion 1's
   strike case shows a struck note plays its mapped pad's sound instead of being consumed as a
   learn bind, and no manual binding is written after the reset (the store's saved bindings
   stay empty, per the existing `clearRemap` persistence assertions).
3. **On-screen taps and recording recover:** since the stranded outcomes all read
   `learningPad`, its nil-after-reset state means the `RootView` tap branch strikes and
   `recordPress` proceeds — the same outcomes `testStopLearningRestoresNormalTriggering` and
   `testRecordPressWhileLearningIsRefused` already pin for `stopLearning`.
4. **Nothing else changes:** the successful-bind path, "Start remap" arming, and every
   existing remap, record, and strike test pass without modification; `swift build` and
   `swift test` pass.
5. `docs/invariants.md`'s AppState section states that resetting the remap cancels an armed
   learn mode, naming the new test as the pin.

## Done
