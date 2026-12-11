# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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
