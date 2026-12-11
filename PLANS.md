# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A "Test all pads" sweep never starts under a held pad: the toggle also refuses a pending long-press (planned 2026-12-11 by the plan role)

**Goal.** Close the last bleed path between the grown-ups sweep and a child's recording. Today `AppState.toggleTestSweep()` refuses to start a sweep only while a recording is already armed (`recordingPad != nil`), but a long-press spends its first 0.6 s as a *pending candidate* (`RecordingSession.candidatePad`) during which `recordingPad` is nil. If a grown-up taps "Test all pads" inside that window, the sweep starts; the next tick crosses the threshold, the gesture arms, and the running sweep keeps playing pads into the open mic — the child's recording captures the sweep's sounds, exactly what the invariant "a sweep never bleeds into a child's recording" promises cannot happen. The counterpart direction (a record press ends an in-flight sweep, `AppState.recordPress` → `stopTestSweep()`) already landed; this is the missing half.

**Approach.** Expose the pending candidate as a read-only and extend the toggle's guard — no new state, no behavior change for any other path:

1. `RecordingSession` (Sources/DrumPadCore/RecordingSession.swift): add a read-only `pendingPad: Int?` returning `candidatePad` (it is only non-nil while `.idle` with a held candidate; `padUp` and the arming tick already clear it, so no staleness). Pin it in Tests/DrumPadCoreTests/RecordingSessionTests.swift: nil when idle with no gesture, the pad index while a candidate is held, nil after `tick` arms the recording, nil after `padUp` cancels.
2. `PadSession` (Sources/DrumPadCore/PadSession.swift): add a public read-only `pendingRecordPad: Int?` delegating to `recording.pendingPad`, beside the existing `recordingPad` read-out.
3. `AppState.toggleTestSweep()` (Sources/DrumPadApp/AppState.swift): extend the existing guard to `guard recordingPad == nil, session.pendingRecordPad == nil else { return }` — a sweep must never start under a press that is about to arm. Update the method's doc comment ("ignored while a recording gesture is armed" → armed or pending).
4. Tests/DrumPadAppTests/AppStateTestSweepTests.swift: new `testToggleTestSweepIsIgnoredWhileLongPressIsPending` — with the `ArmedTestMic` pattern and `testSweepInterval: 0.001`: `recordPress(pad: 3)` at clock 0 (below `RecordingSession.longPressThreshold`, gesture pending, `recordingPad` nil), then `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false; advancing the clock to the threshold and ticking then arms the recording (`recordingPad == 3`) with the sweep still refused. A dropped guard fails on the `calls` assertion. Also extend the existing armed-guard test's comment only if the wording needs it — no existing assertion changes.
5. docs/invariants.md: in the grown-ups sheet sweep bullet ("The toggle is ignored while a recording gesture is armed (`recordingPad != nil`)…"), widen to "while a record gesture is armed or pending (a held long-press below the 0.6 s threshold)", naming the new test; the record-gesture section near `testRecordPressEndsAnInFlightSweep` gains the matching sentence that the toggle refuses a pending candidate too.

**Files touched.** Sources/DrumPadCore/RecordingSession.swift, Sources/DrumPadCore/PadSession.swift, Sources/DrumPadApp/AppState.swift, Tests/DrumPadCoreTests/RecordingSessionTests.swift, Tests/DrumPadAppTests/AppStateTestSweepTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. Given a held long-press below the 0.6 s threshold (pending candidate, `recordingPad` nil), `toggleTestSweep()` starts nothing: the audio seam records zero calls and `isTestSweeping` stays false; a subsequent tick at the threshold still arms the recording normally (`recordingPad` becomes the pad).
2. Given an armed recording, the existing refusal is unchanged (existing `testToggleTestSweepIsIgnoredWhileRecordingIsArmed` still passes unmodified).
3. Given no gesture in flight, `toggleTestSweep()` still starts a sweep (existing sweep tests pass unmodified).
4. `RecordingSession.pendingPad` reads nil with no gesture, the pad index while a candidate is held, and nil again after arming or cancel — pinned in RecordingSessionTests.
5. `swift build` and `swift test` pass; docs/invariants.md's sweep bullet describes the widened guard and names the pinning tests.

_None yet._

## Done
