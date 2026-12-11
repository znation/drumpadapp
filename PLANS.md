# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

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
