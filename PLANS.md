# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Refuse a record gesture that starts while remap learn mode is armed (planned 2026-12-10 by the plan role)

**Goal.** Remap learn mode (`AppState.startLearning(pad:)`, `learningPad != nil`)
and the record gesture are independent today: `AppState.recordPress(pad:)`
has no `learningPad` guard, and `RootView`'s pad drag still routes its long
press through `recordPress` while learn mode is armed (the retarget branch
only changes the tap path). A parent who arms "Start remap", forgets it is
armed, and then long-presses a pad gets a live mic recording instead of the
bind/strike their mental model expects — and the same press consumes the
session's single record-gesture slot. The record press must be refused while
learn mode is armed.

**Approach.** One guard, no new files:

1. `Sources/DrumPadApp/AppState.swift` — in `recordPress(pad:)`, return
   early when `learningPad != nil` (same no-op shape as the existing
   `guard permission.status == .granted` line): the record gesture never
   starts, `RecordingGesture.press` is not reached, and no candidate,
   capture, or mic activity occurs. Learn mode stays armed and the pad
   remains retargetable by taps. `recordRelease()` and `tickRecordGesture()`
   are unchanged — with no gesture ever started they are no-ops anyway.
2. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — new test on the
   existing `RecordKit`/`FakeMic` harness.
3. `docs/invariants.md` — in the remap "learn" mode bullet (AppState
   section), pin the refusal and name the new test.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a discovered session with learn mode armed
   (`startLearning(pad: 4)`, so `learningPad == 4`), a long-press on pad 3
   (`await state.recordPress(pad: 3)` followed by `tickRecordGesture()` past
   the 0.6 s threshold): `recordingPad` stays nil, the fake mic's `startCalls`
   stays 0 and `stopCalls` stays 0, `RecordingAudio.replaceCalls` stays empty,
   and `learningPad` is still 4 — the gesture was refused, learn mode is
   untouched.
2. Given the same state, `await state.recordRelease()` and
   `await state.tickRecordGesture()` are no-ops (no mic calls, no mirror
   change), and a later strike still binds normally: `feed(note: 40,
   velocity: 100)` returns nil, `learningPad` clears, and the fake
   `RemapStore` received a `save`.
3. With learn mode NOT armed, the record lifecycle is unchanged: the existing
   `AppStateRecordTests` arm/commit tests pass untouched.
4. `swift build` passes and `docs/invariants.md`'s learn-mode bullet names
   the new test.

**Out of scope.** RootView tap-vs-long-press routing (the guard at the
`AppState` seam covers every caller), audio-session interaction, and any GrownUpsSheet
changes — learn mode's UI stays as is.

### Abort an in-flight record gesture when the app backgrounds (planned 2026-12-10 by the plan role)

**Goal.** A record gesture can outlive the foreground: if a pad's long-press
arms its recording (or the pending long-press is still held) and the iOS app
then goes to the background — the child swipes home, the parent switches
apps — nothing aborts the gesture. `AVMicCapture`'s recorder is left running
against a live capture file, and the pad stays stuck in its red recording
state with the `recordingPad` mirror set, so when the app returns the pad is
still recording an unattended capture. The brief's privacy promise (the mic
pre-prompt's "Nothing is saved or shared.") is about the child's intent, not
the app's bookkeeping — a recording that starts and then keeps running while
the app is backgrounded contradicts that promise even though nothing is
persisted.

**Approach.** Add an end-to-end abort path through the existing seams and
wire it to `scenePhase` at the app root. No new files.

1. `Sources/DrumPadApp/RecordingGesture.swift` — add
   `func abort() async` for the interrupt case: when
   `permission.status == .granted` and a capture is armed (`captureArmed`),
   clear `captureArmed` first and then `await mic.stop()` directly (the
   backend's `stop()` finalizes the recorder and its `samples(from:)` defer
   deletes the capture file — the capture never lands on disk); do NOT route
   through `session.release()`, whose `.stopped` branch would commit the
   finalized buffer via `applyRecordingOverride` before the mirror clears.
   Then republish the mirror through the same `onRecordingPadChange(nil)`
   path `handle(.stopped)` uses. A pending long-press below the threshold
   needs no special case: `session.release()`'s `.cancelled` clears the
   candidate and the `.cancelled` branch of `handle` is a no-op, so abort
   may route `session.release()` only when no capture is armed. Keep the
   mic-stop await on the main-actor-suspended pattern the `.stopped` branch
   already uses — the abort Task must not block the ticker.
2. `Sources/DrumPadApp/AppState.swift` — add
   `func abortRecordGesture() async` forwarding to `recording.abort()`, and
   refresh `recordingSecondsRemaining` to nil the same way
   `tickRecordGesture()` does.
3. `Sources/DrumPadApp/DrumPadApp.swift` — add
   `@Environment(\.scenePhase) private var scenePhase` to `DrumPadApp` and a
   `.onChange(of: scenePhase)` that, on a transition to `.background`, starts
   a `Task { await appState.abortRecordGesture() }` when a success result is
   available. Only `.background` aborts; `.active`/`.inactive` change
   nothing (a control-center pull must not kill a recording).
4. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — add the tests for
   the criteria below, built on the existing `RecordKit`/`FakeMic`
   harness (`Clock`, `RecordingAudio`, `discover(with:)`); the
   scenePhase glue itself stays untested host-side, like the other SwiftUI
   chrome, and its guarantee is pinned at the `abortRecordGesture()`
   level these tests exercise.
5. `docs/invariants.md` — under the RootView + GrownUpsSheet + DrumPadApp
   section, add a bullet pinning the background-abort guarantee and naming
   the tests below.

**Files touched.** `Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.
`Package.swift` untouched.

**Acceptance criteria.**

1. Given a discovered session with an armed recording on pad 3
   (`recordingPad == 3`, `mic.startCalls == 1`), after
   `await state.abortRecordGesture()`: `recordingPad` is nil,
   `recordingSecondsRemaining` is nil, the fake mic's `stopCalls` is 1, and
   `RecordingAudio.replaceCalls` gained no entry — the half-captured buffer
   is discarded, never committed as an override.
2. Given the same session with a pending long-press below the 0.6 s
   threshold (not yet armed, `mic.startCalls == 0`), after abort: nothing
   commits, `stopCalls` stays 0, `recordingPad` stays nil, and a fresh
   long-press at/after the threshold arms normally on the next tick — the
   candidate is cleared, the session is not left poisoned.
3. Given an idle session, `abortRecordGesture()` is a no-op: no mic stop,
   no mirror change, and `RecordingAudio` records nothing.
4. Given an armed recording where the user releases normally, behavior is
   unchanged — the manual-release commit still happens (the existing
   `AppStateRecordTests` arm-commit tests keep passing).
5. `docs/invariants.md`'s new bullet names the tests that pin it, and
   `swift build` passes.

**Out of scope.** Audio-engine pause/resume on backgrounding (the
`SystemAudioInterruptionRecovery` interruption path already exists for the
engine; iOS suspends it itself), MIDILink teardown (CoreMIDI tolerates
backgrounding), and mic-permission re-prompting.

## Done
