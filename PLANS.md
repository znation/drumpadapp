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

## Done
