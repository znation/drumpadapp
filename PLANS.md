# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned
_None yet.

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

### A silent recording never replaces a pad's sound: a near-silent capture is rejected and the failure says so (planned 2026-12-11 by the plan role)

**Goal.** `VoicePool.setOverride` peak-normalizes every committed recording to
full scale. A recording that captured only the room (a child holds a pad for
the 8 s auto-cap in a quiet room, or the mic path returns a near-silent
buffer) therefore has its noise floor amplified to ±1.0: the pad's kit sound
is replaced by a loud hiss blast at master volume — startling for a 4–6-year-old
and destructive of the pad's sound. An all-zero buffer is stored as-is today
(a silently dead pad), and a denormal peak is normalized cleanly but is still
silence. A near-silent capture should be **rejected** like the other corrupt
captures: the pad keeps its current sound, and the grown-ups sheet reports the
lost recording through the existing `lastCaptureFailed` read-out — the pinned
wording "The last recording didn't take — that pad still plays its original
sound. Hold the pad again to try once more." is exactly true of this case.
The gesture-side half landed 2026-12-11: `RecordingGesture.handle`'s
`.stopped` branch no longer swallows the `applyRecordingOverride` throw —
the existing rejections (oversized, non-finite) already raise
`lastCaptureFailed`, reported after the mirror republish so a newer armed
gesture's republish cannot wipe the flag. Still open in this plan: the
quiet-rejection guard in `VoicePool` above. One contract throughout: a
recording that did not land is reported.

**Approach.**

- `Sources/DrumPadCore/VoicePool.swift`:
  - New `static let quietPeakThreshold: Double = 0.01` (≈ −40 dBFS: room tone
    on an iPad mic sits well below it; a child's voice or strike sound at toy
    distance peaks far above it — the threshold separates "said something"
    from "silence" with wide margin on both sides).
  - New case `VoicePoolError.quietRecording(peak: Double)`.
  - In `setOverride`, after the non-finite guard and before normalization:
    compute the peak (the existing `reduce`), and throw
    `.quietRecording(peak:)` when `peak < quietPeakThreshold`. This subsumes
    the all-zeros store-as-is branch (peak 0 < threshold) — delete that
    branch; a silent buffer must never become an override. The Double-domain
    scaling stays (it is the normal path for every accepted buffer); its
    overflow rationale note gains a sentence that peaks below the threshold
    are now rejected first.
  - `Sources/DrumPadCore/PadErrors.swift`: a one-line `errorDescription` for
    `.quietRecording` naming the peak and the threshold, matching the file's
    existing style.
- `Sources/DrumPadApp/RecordingGesture.swift`: in `handle`'s `.stopped`
  branch, where `applyRecordingOverride` is called through `try?`, keep the
  throw-swallowing commit but call `onCaptureFailure()` when the commit
  throws (the gesture state is already ended — `AppState` sets
  `lastCaptureFailed = true` through the existing callback; a successful
  commit still clears it via `onOverrideCommit`). The `.tooShort` discard
  path stays untouched and silent by design — it never reaches the commit.
- `Sources/DrumPadApp/GrownUpsSheet.swift`: doc-comment update only —
  `captureFailedRow`'s doc says "a thrown mic finalization is the one capture
  loss the sheet can name"; after this change a rejected commit (quiet,
  oversized, non-finite) is named too. The pinned wording string is unchanged.
- Tests:
  - `Tests/DrumPadCoreTests/VoicePoolTests.swift`: rewrite
    `testSetOverrideWithAllZeroBufferStoresItAsIs` and
    `testSetOverrideNormalizesDenormalPeakWithoutOverflow` to expect
    `.quietRecording` throws with the pad's previous voice untouched (both
    buffers are silence); add `testSetOverrideThrowsQuietRecordingBelowThreshold`
    (peak 0.005 → throws, kit voice intact) and
    `testSetOverrideAcceptsBufferAtThreshold` (peak exactly 0.01 → accepted,
    normalized to 1.0 at the peak sample — the boundary is `<`, not `<=`).
  - `Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift`: pin the new
    `.quietRecording` description's wording.
  - `Tests/DrumPadAppTests/AppStateRecordTests.swift`: extend
    `testOversizedCaptureBufferEndsGestureWithoutCommit` (and the adjacent
    non-finite-capture test) to also assert `lastCaptureFailed == true` —
    the rejected-commit path now reports; add a quiet-capture test: mic
    `stopResult` a near-silent buffer (e.g. all zeros or peak 0.001), long
    press, release past the 0.5 s floor → gesture ends, `recordingPad` nil,
    `voiceIsOverride == false`, `audio.replaceCalls` empty,
    `lastCaptureFailed == true`, and the grown-ups sheet's Recordings section
    shows the pinned capture-failed row (`GrownUpsSheet.captureFailedRow`).
    A quiet-commit test must also pin that a subsequent successful recording
    on another pad clears the flag (the existing supersede rule).
- `docs/invariants.md`: the VoicePool section's normalization bullet gains
  the quiet-rejection guarantee (threshold, subsumed all-zeros case, pinned
  tests); the "PadSession record integration" section gains a sentence that a
  rejected commit raises the app-layer failure flag, naming the extended
  AppStateRecordTests pins.

**Files touched.** `Sources/DrumPadCore/VoicePool.swift`,
`Sources/DrumPadCore/PadErrors.swift`,
`Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift` (doc only),
`Tests/DrumPadCoreTests/VoicePoolTests.swift`,
`Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `setOverride` with a buffer whose peak is below `quietPeakThreshold`
   (including an all-zero buffer) throws `.quietRecording(peak:)` and leaves
   the pad's previous voice untouched (`hasOverride` unchanged, kit sound
   plays); a buffer whose peak is at or above the threshold is normalized and
   installed exactly as before. Pinned by the new/rewritten VoicePoolTests.
2. Given a long-press recording whose mic finalization returns a near-silent
   buffer, after the release: the gesture ends, the pad does not hold an
   override (`voiceIsOverride == false`), the audio seam is never asked to
   replace or play, `AppState.lastCaptureFailed` is true, and the grown-ups
   sheet's Recordings section shows the pinned "The last recording didn't
   take…" row. Pinned by the new AppStateRecordTests case.
3. Any rejected commit — quiet, over-length, or non-finite — raises
   `lastCaptureFailed` the same way (the existing oversized/non-finite tests
   extended), while a later successful commit on any pad clears the flag
   again (existing supersede behavior unchanged).
4. A too-short discard stays silent: no flag, no read-out (existing
   `GrownUpsSheetWordingTests` and tooShort pins pass unmodified).
5. The `.quietRecording` description is a single line naming the peak and
   the accepted minimum, pinned by `PadErrorDescriptionTests`.
6. `swift build` and `swift test` pass.

## Done
_None yet._
