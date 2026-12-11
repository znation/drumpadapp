# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

## Done

### A failed recording is silent to VoiceOver: all three capture-failure paths in `RecordingGesture.handle` (a thrown `mic.start()`, a thrown `mic.stop()`, and the pool rejecting the captured buffer) end on `onCaptureFailure()`, which only raises `AppState.lastCaptureFailed` — a read-only grown-ups-sheet row VoiceOver reads only when focus sits there — while the record gesture's arm ("Recording Pad N"), commit ("Pad N sound replaced"), and abort ("Recording Pad N stopped — not saved") outcomes all announce through the seam; a blind grown-up who armed a recording via the pad's named "Record" accessibility action and whose capture failed hears the arm and then nothing about the outcome (grep of the `onCaptureFailure` closure in `AppState.swift` finds no `announcer.announce`) (planned 2026-12-11 by the plan role)

**Goal.** Announce a failed recording capture exactly once per real failure through the existing `AccessibilityAnnouncer` seam — naming the failed pad, 1-based — so a VoiceOver user hears the gesture's outcome, not just its arm. The `lastCaptureFailed` flag and the sheet's failed-recording row stay exactly as they are.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add to `AccessibilityAnnouncement` — `static func recordingFailed(pad: Int) -> String { "Recording Pad \(pad + 1) failed — that pad still plays its original sound" }`. 1-based pad naming, matching the seam's convention (`learnArmed`, `recordAborted`). Update the file's header comment to include the capture-failure outcome in the enumerated transitions.

2. `Sources/DrumPadApp/RecordingGesture.swift`: change `onCaptureFailure` from `() -> Void` to `(Int) -> Void` — the failed pad. All three call sites in `handle(_:)` already have the pad in scope: the `catch` of `.recordingStarted(let pad)` (thrown `mic.start()`), the `catch` around `mic.stop()` inside `.stopped(let pad, ...)`, and the `commitRejected` branch of `.stopped` — pass that `pad` at each. Update the property's doc comment (it describes the zero-argument callback) and `handle`'s doc comment. The `.stopped(reason: .tooShort)` path keeps calling nothing: an intended micro-recording discard is not a failure (the existing comment pins that contract).

3. `Sources/DrumPadApp/AppState.swift`, the `recording.onCaptureFailure` closure: `{ pad in self?.lastCaptureFailed = true; self?.announcer.announce(AccessibilityAnnouncement.recordingFailed(pad: pad)) }`. Flag semantics unchanged: raised on failure, cleared only by a new non-nil pad republish or a successful commit. The announcement rides the existing callback and inherits its ordering relative to pad republish — a newer gesture armed during the finalization await still hears its own arm, then the older gesture's failure naming the older pad. Each failure event announces once: the callback fires exactly once per failure (start-throw, stop-throw, and pool-rejection each call it once).

4. Tests (`Tests/DrumPadAppTests/AppStateRecordTests.swift` — `makeKit(announcer:)` already accepts an announcer and `RecordingAnnouncer` lives in `AppStateTestSupport.swift`, the pattern `testRecordArmAndCommitAnnouncePads` uses): extend the three existing failure tests — `testCaptureStartFailureEndsGestureWithoutCommit` (`kit.mic.startError = MicCaptureError.unavailable`), `testOversizedCaptureBufferEndsGestureWithoutCommit`, `testNonFiniteCaptureBufferEndsGestureWithoutCommit` — to install a `RecordingAnnouncer` and assert the last announcement is `recordingFailed` with the 1-based name (arm on pad index 3 → "Recording Pad 4 failed — that pad still plays its original sound"). Extend `testTooShortReleaseDiscardsCaptureWithoutCommit` to assert the announcement list is exactly `[AccessibilityAnnouncement.recordingArmed(pad: 3)]` — the discard stays silent. Pin the formatter's endpoints (0 → "Pad 1", 15 → "Pad 16").

**Plausible-bug guard.** The realistic failure is a 0-based pad name: announcing "Pad 3" for pad index 3 while the grid overlay shows 4 — the arm-then-fail assertion fails on it. A second: announcing on the too-short discard path (speech on every accidental release) — the extended `testTooShortReleaseDiscardsCaptureWithoutCommit` fails on it.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/RecordingGesture.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a capture that fails to start (thrown `mic.start()`), arming a record on pad index 3 and ending the gesture yields `recordingArmed(pad: 3)` then `recordingFailed(pad: 3)` ("Recording Pad 4 failed — that pad still plays its original sound") and `lastCaptureFailed` true; a formatter that used 0-based names fails this.
2. Given a capture whose `mic.stop()` throws or whose buffer the pool rejects (over-length or non-finite), the same two-announcement sequence lands, the pad keeps its kit voice (`voiceIsOverride` false), and the audio seam is never asked to swap.
3. Given a too-short release (intended micro-recording discard), only the arm announcement lands — the discard stays silent and `lastCaptureFailed` stays false.
4. The grown-ups sheet's failed-recording row is unchanged: `captureFailedRow(captureFailed:)` still returns the pinned wording, and the flag is still cleared only by a new arm or a successful commit.
5. `docs/invariants.md`'s VoiceOver announcement seam bullet ("the ten grown-up state transitions…") counts the capture-failure announcement among the announced transitions, updated in the same commit.
6. `swift build` and the test suite pass. — done 2026-12-11 by the feature role
