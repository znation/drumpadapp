# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Backgrounding ends an in-flight "Test all pads" sweep (planned 2026-12-11 by the plan role)

**Goal.** The "Test all pads" sweep is the only session-owned behavior that ignores the
scene lifecycle: a record gesture aborts on `.background` via `RecordAbort`, the sheet's
dismissal stops the sweep (RootView's `onDismiss` — "closing the sheet must not leave the
kit playing on its own"), and `ScreenAwakeRearm` re-arms on `.active`. Backgrounding does
not stop it. The app holds no background-audio entitlement: iOS suspends the app mid-sweep
and interrupts `AVAudioEngine`; the sweep's `Task` suspends with it, and on foreground
`AppStateLaunch.sceneBecameActive()` restarts the engine — and the suspended sweep resumes,
playing the remaining pads after the grown-up walked away from the iPad. The backgrounding
transition should end the sweep exactly as sheet dismissal does.

**Approach.** No AppState change: `stopTestSweep()` already cancels `testSweepTask`, is
idempotent, and is a pinned no-op when idle, and `runTestSweep`'s `defer` clears
`isTestSweeping` however the sweep ends.

- `DrumPadApp.swift`: a new private `ViewModifier` `SweepStop`, modeled exactly on
  `RecordAbort` — `if #available(macOS 14, iOS 17, *)` gate, `content.onChange(of:
  scenePhase)`, `guard newPhase == .background`, `guard case .success(let appState) =
  launch.result`, then `appState.stopTestSweep()` — a synchronous cancel, so no `Task`
  wrapper is needed. Attach it beside the existing modifiers on the `WindowGroup`'s root.
  `.inactive` (a Control Center pull) changes nothing — the same reading `RecordAbort`'s
  doc gives.
- No `.active` counterpart is needed: `Task.isCancelled` survives suspension, so a sweep
  cancelled at `.background` cannot resume at foreground — unlike the record gesture's
  `captureArmed` case, no state can outlive the transition.

**Files touched.** `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a sweep in flight, when the scene transitions to `.background`, the sweep ends
   and cannot resume: `isTestSweeping` is false, no further `play` calls occur, and the
   later `.active` transition (which restarts the engine) has nothing left to play. The
   host-side SwiftUI `scenePhase` glue has no test path (existing precedent: `RecordAbort`
   — AppStateRecordTests does not exercise the glue, "this pins the abort the handler
   performs"); the `.background` handler calling `AppState.stopTestSweep()` is verifiable
   by reading `DrumPadApp.swift`.
2. New test in `AppStateTestSweepTests` (e.g. `testStopTestSweepEndsAnInFlightSweep`):
   with `testSweepInterval: 1.0`, after the first pad plays, `state.stopTestSweep()`
   completes the sweep, clears `isTestSweeping`, and leaves fewer than
   `PadLayout.padRange.count` audio calls — pinning the exact method the backgrounding
   wiring calls. (`testCancelTestSweepEndsItEarly` cancels the `Task` directly and
   `testStopTestSweepIsANoOpWhenIdle` covers only the idle state; neither goes through
   `stopTestSweep()` on a running sweep.)
3. `stopTestSweep()` on an idle state stays a pinned no-op
   (`testStopTestSweepIsANoOpWhenIdle` passes unmodified), and sheet-dismissal behavior is
   unchanged (RootView's `onDismiss` untouched).
4. Below the macOS 14 / iOS 17 floor the modifier attaches nothing, matching `RecordAbort`'s
   availability fallback — the macOS host build is unaffected.
5. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section's sweep bullet
   (the one describing `toggleTestSweep`/`runTestSweep`) gains a sentence that the
   `.background` scene transition ends an in-flight sweep through the same
   `stopTestSweep()` call, naming the new test and the read-verify of the `DrumPadApp`
   wiring.
6. `swift build` and `swift test` pass.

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
