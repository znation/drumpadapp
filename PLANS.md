# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### An accidental micro-recording is discarded, never committed as the pad's sound (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md §8's gesture arms recording after a 0.6 s hold, but nothing bounds how
long the recording itself must last: a press that releases 0.05–0.4 s after arming (a
0.65–1.0 s total hold) commits a sub-half-second buffer through `RecordingGesture.handle`'s
`.stopped` path, silently replacing that pad's kit sound with a click for the rest of the
session. That is exactly the "a child mashing pads cannot trigger [recording] accidentally"
premise of the brief (and of the 2026-12-08 padUp bugfix) — yet today an over-short armed
hold costs the child their pad sound, visible only in the grown-ups sheet's Recorded-pads
row. Grep finds no minimum-duration rule anywhere: `RecordingSession.stopRecording` accepts
any elapsed time on the manual path, and `VoicePool.setOverride` rejects only empty buffers.

**Approach.** A floor in the session, an explicit stop reason, and a discard in the gesture.

1. `Sources/DrumPadCore/RecordingSession.swift` — add
   `static let minimumRecordingDuration: Double = 0.5` beside `longPressThreshold` (0.6) and
   `autoCapSeconds` (8.0); add `case tooShort` to `StopReason`; restore the `at:` time
   parameter on `padUp` (`padUp(at time: Double)`) — it was dropped 2026-12-08 when
   release-ends-the-gesture landed (BUGS-FIXED.md), and the floor needs the release clock.
   In `padUp(at:)`'s `.recording` branch and `padDown(pad:at:)`'s `.recording` branch (which
   already takes `time`), compute `elapsed = time - recordingStartTime`: stop with
   `.stopped(pad:, reason: .tooShort)` when `elapsed < minimumRecordingDuration`, else
   `.manual`. The `tick` auto-cap path is unchanged (8 s ≥ any floor, so it can never be
   `.tooShort`); both manual paths still end the recording and return to `.idle` as today.
2. `Sources/DrumPadCore/PadSession.swift` — `release()` becomes `release(at time: Double)`
   passing through to `recording.padUp(at:)`; update its doc comment. Strike routing is
   untouched: the pad-down strike already sounded at note-on while the session was `.idle`,
   so a discarded hold has played its kit sound before the gesture ends.
3. `Sources/DrumPadApp/RecordingGesture.swift` — `release()` and `abort()` pass their
   injected `now()` to `session.release(at:)`; `handle`'s `.stopped(let pad, let reason)`
   branch keeps the existing mirror-clear + mic-stop flow but for `.tooShort` skips the
   commit: disarm `captureArmed`, `try? await mic.stop()` (finalizes and deletes the capture
   file as `abort` does), republish `session.recordingPad`, and return — no
   `applyRecordingOverride`/`onOverrideCommit`, and no `onCaptureFailure`: a discard is
   intended, not a capture failure. The `.manual`/`.autoCap` commit path is unchanged.

No new user-facing text: the red pulse and countdown already show while armed, and their
absence after an early release reads as "nothing recorded" while the pad keeps its kit
sound; the Recorded-pads row simply never sees the micro-recording.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadCoreTests/RecordingSessionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (mechanical `padUp(at:)`/`release(at:)`
call-site updates preserving existing expectations),
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md` (RecordingSession
section bullet plus the RecordingGesture app-seam bullet).

**Acceptance criteria.**

1. **A too-short manual stop reports the explicit reason and still ends the recording.**
   A session armed on pad 3 (padDown at 0, tick at 0.6): `padUp(at: 1.0)` returns
   `.stopped(pad: 3, reason: .tooShort)` and the state reads `.idle`; a second-finger press
   mid-recording (`padDown(pad: 5, at: 0.9)`) returns `.tooShort` the same way;
   `padUp(at: 1.1)` (elapsed exactly 0.5) returns `.stopped(pad: 3, reason: .manual)`;
   the 8 s auto-cap still returns `.autoCap`. Pinned as new `RecordingSessionTests` tests.
2. **The app layer discards the buffer without committing.** With the fake mic returning a
   non-nil buffer and an injected clock: press at t, arm at t+0.6, release at t+1.0 →
   `mic.stop()` runs, `onOverrideCommit` never fires, `recordedPads` stays empty, and the
   pad's voice buffer is unchanged; the same gesture releasing at t+1.2 commits exactly as
   the existing pins show. Pinned as new `AppStateRecordTests` cases.
3. **Existing release, commit, abort, and interruption behavior is unchanged** — every
   current RecordingSessionTests, PadSession record-integration, and abort/interruption
   test passes with only mechanical `at:` call-site additions, each time chosen so the
   existing expectation holds (a release that previously returned `.manual` passes a time at
   least `minimumRecordingDuration` after arming).
4. `swift build` and `swift test` pass.
5. `docs/invariants.md` states the guarantee — a manual stop less than
   `minimumRecordingDuration` (0.5 s from arming) discards the capture as `.tooShort` and
   never commits an override; the auto-cap path is never `.tooShort`; a discard is silent
   (no capture-failure surfacing) — and names the pinning tests from criteria 1–2.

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
