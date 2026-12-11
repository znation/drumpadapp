# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A recording that never started says so: a thrown `mic.start()` raises the grown-ups failed-recording row (planned 2026-12-11 by the plan role)

**Goal.** `RecordingGesture.handle`'s `.recordingStarted` case (Sources/DrumPadApp/RecordingGesture.swift)
catches a throwing `mic.start()` and ends the gesture — no commit, but also no
`onCaptureFailure()`: `AppState.lastCaptureFailed` stays false, and the grown-ups sheet's
failed-recording row (`GrownUpsSheet.captureFailedRow(captureFailed:)`) stays hidden. The
child held the pad, spoke, and nothing recorded; the pad silently keeps its kit sound and
the grown-up gets zero signal. The two adjacent recording-loss paths — a thrown `mic.stop()`
and a pool-rejected buffer — were made reportable by the robustness role 2026-12-11
(commit 89d452c); the start path is the last silent one. The done plan "A failed recording
says so" (PLANS-DONE.md) scoped its surfacing to the thrown-finalization flag only, and no
open or archived entry covers the start path.

**Approach.** In the `.recordingStarted` catch, after ending the gesture
(`await handle(session.release(at: now()))`), call `onCaptureFailure()` — the same callback
the two adjacent paths use. No AppState or view change: the flag is `@Published private(set)`,
cleared when a new gesture arms (`onRecordingPadChange` with a non-nil pad, AppState.swift)
or a later recording commits, and the sheet row already reads it — its wording ("The last
recording didn't take — that pad still plays its original sound. Hold the pad again to try
once more.") fits a failed start exactly. Update the `.recordingStarted` line of `handle`'s
doc comment to say the failure is reported, not just ended.

**Files touched.** `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a mic backend whose `start()` throws, after a long-press that crosses the threshold:
   the gesture ends with no commit (`recordingPad == nil`, `mic.stop()` never called, pad
   keeps its kit sound — the existing pins in
   `testCaptureStartFailureEndsGestureWithoutCommit` keep passing) AND
   `AppState.lastCaptureFailed` is true, so the grown-ups sheet's Recordings section shows
   the failed-recording row (the row follows the flag exactly as the pinned stop-throw path
   does; no view change).
2. After that failure, arming a new record gesture clears the flag — the existing arm-time
   clearing applies to this path too (new assertion or sibling test in
   `AppStateRecordTests.swift`).
3. The intended-discard and abort paths still raise no flag: the existing pins
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure` and the too-short-discard
   test pass unmodified.
4. `docs/invariants.md`'s RecordingGesture section: the "A failed `mic.start()` ends the
   gesture with no commit" sentence gains the reporting guarantee and names the pinning
   test(s).
5. `swift build` and `swift test` pass.

## Done
