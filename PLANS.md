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

### Split AppState's audio bring-up cluster into an AudioBringUp seam (planned 2026-12-11 by the organize role)

**Goal.** `Sources/DrumPadApp/AppState.swift` is 852 lines — several times the project's median source file — and holds two responsibilities: session coordination (routing, strikes, recording gesture, remap, volume, MIDI lifecycle) and audio bring-up / degraded-recovery. The audio cluster has its own failure contract ("never silent": log the failing stage, flip `audioDegraded`, retry on foreground return), its own stored state (`audioRetry`), and its own docs, and the app-target already groups the rest of the audio machinery into sibling seams (`AudioSessionConfig.swift`, `AudioPlayback.swift`, `AudioInterruptionRecovery.swift`). Extract the cluster into `Sources/DrumPadApp/AudioBringUp.swift` so AppState is a coordinator again and the audio responsibility has one home.

**Ordering note.** This entry sits behind the in-flight M0 MIDI-diagnostics entry, which also edits `AppState.swift` (init parameter, `launch` wiring, `routeStrike`/`midiData` call sites). Claim assignment takes entries in order, so implementing this after that merge avoids the collision; anchors below are symbol-based — re-grep before editing.

**Approach.** Same extraction pattern as `RecordingGesture` (docs/invariants.md "RecordingGesture" section): the `@Published` mirror stays on the coordinator, the extracted class is wired via callback properties set at the END of `AppState.init` (self cannot be captured before full initialization).

- New `Sources/DrumPadApp/AudioBringUp.swift` — `final class AudioBringUp` (@MainActor), moved verbatim from AppState (bodies and doc comments unchanged):
  - `audioRetry` closure storage (becomes private to the seam);
  - `startEngine(audioSession:sampleRate:sessionConfigTimeout:interruptionRecovery:)`;
  - `holdAudioRetry(audioSession:sampleRate:sessionConfigTimeout:interruptionRecovery:)`;
  - `retryAudio()`;
  - `restartAudioIfStopped()`;
  - `handleAudioRestartFailure(_:)` and `logAudioFailure(stage:error:)` (private to the seam).
- Callbacks the seam needs from AppState, set as properties at the end of init (no `self` capture inside `startEngine`'s hooks):
  - `onDegradedChanged: (Bool) -> Void` — sets `@Published private(set) audioDegraded` (replaces the direct assignments in `retryAudio`/`restartAudioIfStopped`/`handleAudioRestartFailure`);
  - `onEngineStarted: (any AudioPlaying) -> Void` — assigns `state.audio` (replaces `audio = playback` in `startEngine`);
  - `onRecordGestureAbort: () async -> Void` — calls `state.abortRecordGesture()` (replaces the `[weak self]` capture in the `SystemAudioInterruptionRecovery.onInterruptionBegan` hook);
  - `onRecoveryRetained: (AudioInterruptionRecovering) -> Void` — sets AppState's `audioInterruptionRecovery` property at the point `startEngine` assigns it today (the property stays on AppState: `AudioInterruptionRecoveryTests` reads `state.audioInterruptionRecovery` to pin the retention);
  - `currentEngine: () -> (any AudioPlaying)?` — returns `state.audio` for `restartAudioIfStopped`'s `AudioPlaybackRestarting` cast;
  - `voiceBuffers: () -> [Int: [Float]]` — the `PadLayout.padRange` × `session.voiceBuffer(forPad:)` gather `startEngine` builds before `AudioPlayback` start.
- AppState keeps: the `@Published private(set) audioDegraded` mirror (RootView's `degradedAudioNote` and tests read it), the `audio` engine property, the `audioInterruptionRecovery` stored property, and four one-line forwarding methods — `startEngine`, `holdAudioRetry`, `retryAudio()`, `restartAudioIfStopped()` — with signatures byte-identical to today's. `launch`'s audio catch is unchanged (`state.audioDegraded = true; state.holdAudioRetry(...)` still resolve).

**Files touched.**
- `Sources/DrumPadApp/AudioBringUp.swift` — new
- `Sources/DrumPadApp/AppState.swift` — six methods + `audioRetry` storage out; seam property, end-of-init callback wiring, four forwarders in
- `docs/invariants.md` — the "Audio seam" and "Audio session seam" bullets that name `AppState.startEngine` / `retryAudio()` / `restartAudioIfStopped()` (~lines 832–847, 885–911) gain the owning type (`AudioBringUp`, reached through AppState's forwarders); coverage index gains `AudioBringUp.swift`
- Tests: none — criterion 1 pins that

**Acceptance criteria.**

1. `swift build` and `swift test` pass with zero test-file edits: `AppStateLaunchTests`, `RootViewStatusTests`, `AudioInterruptionRecoveryTests`, and `AppStateRecordTests` drive the four forwarders and the `audioDegraded` mirror exactly as today.
2. The bodies of `startEngine`, `holdAudioRetry`, `retryAudio`, `restartAudioIfStopped`, `handleAudioRestartFailure`, `logAudioFailure`, and the `audioRetry` storage exist only in `AudioBringUp.swift` (grep AppState.swift for each name finds only the forwarders/property, no bodies); `AppState.swift` is under 660 lines.
3. Degraded-state semantics unchanged, pinned by the unedited tests: a failed launch logs the stage, sets `audioDegraded`, and a foreground `retryAudio()` clears it on success; a failed `restartAudioIfStopped()` logs and flips the flag; a successful restart clears it.
4. No `project.pbxproj` edit is needed — `Sources/DrumPadApp` is a `PBXFileSystemSynchronizedRootGroup` (verified 2026-12-11 for `MicPermission.swift`).

## Done
