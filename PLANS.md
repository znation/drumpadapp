# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A record press ends an in-flight "Test all pads" sweep (planned 2026-12-11 by the plan role)

**Goal.** The sweep guard is half-built: `AppState.toggleTestSweep` refuses to start a sweep
while a recording gesture is armed — its doc says "a sweep must never bleed into a child's
armed recording" — but the reverse direction is unguarded. `AppState.recordPress(pad:)` checks
only `learningPad`, so a long-press during a running sweep arms the gesture while
`runTestSweep` keeps playing pads through the speaker; the mic captures the sweep's kit sounds
and commits them as the pad's "recording", permanently replacing the kit sound for the session
with contamination the grown-up cannot see. A record press is the child's explicit intent; the
sweep is the grown-up's diagnostic and one tap restarts it — so a record press ends the sweep.
(Refusing the press instead would silence a core R5 feature for a diagnostic; ending the sweep
matches every other sweep-ending path: sheet dismissal and `.background`.)

**Approach.** One line plus its doc: in `recordPress(pad:)`, after the `learningPad` guard and
before `recording.press(pad:)`, call `stopTestSweep()` — synchronous task cancel, already
idempotent and a pinned no-op when idle. `runTestSweep`'s `Task.sleep` throws on cancellation,
the loop's `Task.isCancelled` check breaks, and the `defer` clears `isTestSweeping`. The sweep
ends even if the gesture itself is later refused inside `RecordingGesture` (mic not granted):
a long-press is an explicit interruption of the diagnostic, and the grown-up restarts it with
one tap — no permission-state read is added to the guard.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Ordering note.** Independent of both waiting entries: it edits `AppState.swift` (the waiting
AudioBringUp split moves the audio cluster, not `recordPress`) and appends to the same test
file and invariants bullet as the waiting sweep-background plan without touching either's
code — merges are append-only overlaps in the test file and one invariants sentence.

**Acceptance criteria.**

1. Given a sweep in flight (`testSweepInterval: 1.0`, first pad played), when
   `recordPress(pad: 3)` is awaited with a granted-permission armed mic (the harness pattern of
   `testToggleTestSweepIsIgnoredWhileRecordingIsArmed`: `ArmedTestMic`), the sweep ends and
   cannot resume: `isTestSweeping` reads false once the sweep task winds down (follow
   `testCancelTestSweepEndsItEarly`'s settle pattern), the record gesture is armed
   (`recordingPad == 3`), and the audio fake records fewer than `PadLayout.padRange.count`
   plays — the remaining pads never sound. New test in `AppStateTestSweepTests` (e.g.
   `testRecordPressEndsAnInFlightSweep`).
2. A record press with no sweep in flight is unchanged: the gesture arms exactly as today
   (`stopTestSweep()` is the pinned idle no-op, `testStopTestSweepIsANoOpWhenIdle` passes
   unmodified), and a press while learn mode is armed still ends before touching the sweep
   (the `learningPad` guard stays first).
3. `toggleTestSweep`'s existing recording guard, `runTestSweep`'s defer, sheet dismissal, and
   the `.background` path are untouched; existing sweep and record tests pass unmodified.
4. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section's sweep bullet and
   the AppState record-gesture bullets gain a sentence that a record press ends an in-flight
   sweep through `stopTestSweep()` — the counterpart of `toggleTestSweep`'s armed-recording
   guard — naming the new test as the pin.
5. `swift build` and `swift test` pass.

## Done
