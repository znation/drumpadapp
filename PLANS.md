# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### M0 capture path: every MIDI event and endpoint change also mirrors to the system log (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md M0's exit criterion — "Pad note port + note ranges identified on real hardware; quirks documented" — needs the user to capture the full event history from the real SMC-PAD across presets/banks, over BLE and USB. The merged Controller activity monitor (PLANS-DONE, 2026-12-09) shows only the newest 32 events, in-sheet, vanishing at relaunch — too small to document 16 presets' note ranges and not capturable to a file. `os_log` is the device-side capture path (Console.app / Xcode devices / `log collect`), and it stays on-device, so "Data Not Collected" still holds. Add a small diagnostics seam mirroring every decoded MIDI event — the same event set the activity monitor records — plus endpoint appearance/removal (the multi-port enumeration M0 must identify). The sheet monitor stays exactly as-is: live viewing versus a capturable record, two audiences, one event source.

**Approach.** Follow the injected-seam pattern `PadHaptics`/`SilentHaptics` already uses:

- New `Sources/DrumPadApp/MIDIDiagnostics.swift`:
  - `protocol MIDIDiagnostics` with three methods: `logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?)`, `logEndpointAppeared(id: String, name: String)`, `logEndpointDisappeared(id: String)`.
  - `SilentMIDIDiagnostics` — no-op; the init default (tests, previews, haptics-less hosts).
  - `OSLogMIDIDiagnostics` — `os.Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")`, events at `.debug` and endpoint changes at `.info`, fields marked `privacy: .public` (note numbers and endpoint names are not user content). Wrapped in `if #available(macOS 14, iOS 17, *)` exactly like `AppState.logAudioFailure` — below that floor nothing is logged (same availability floor; keeps `swift build` green on the macOS 13 host).
- `Sources/DrumPadApp/AppState.swift`: new init parameter `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` after `haptics`; `launch` passes `OSLogMIDIDiagnostics()`. Wiring at the existing single points, no new routing logic:
  - `routeStrike(_:from:)` — right after the `midiLog.append(...)` call, mirroring the same endpoint-name/note/velocity/outcome-pad values into `midiDiagnostics.logEvent(...)`.
  - `midiEndpointAppeared(id:name:)` and `midiEndpointDisappeared(id:)` — one log call each after the session call.
  - The seam is non-throwing and never touches routing, playback, or the activity log.
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` gains `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` and passes it through, like `haptics`.
- New `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — a `RecordingMIDIDiagnostics` fake capturing calls, driven through the live-MIDI seams (`midiData(endpointID:endpointName:bytes:)` and the endpoint lifecycle methods) the way `AppStateTests` and `MIDIActivityLogTests` drive them.

**Files touched.**
- `Sources/DrumPadApp/MIDIDiagnostics.swift` — new
- `Sources/DrumPadApp/AppState.swift` — init parameter, `launch` wiring, the three call sites
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` pass-through
- `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — new
- `docs/invariants.md` — bullet + coverage index

**Acceptance criteria.**

1. With discovery completed and a mapped strike fed through `midiData(endpointID:endpointName:bytes:)` with endpoint name "SMC-PAD", the fake's recorded events include one entry whose endpointName is "SMC-PAD", whose note and velocity are the fed values, and whose pad equals the pad the strike routed to — the same values `midiActivity.first` holds. Pinned in MIDIDiagnosticsTests (e.g. `testMIDIDataEventMirrorsToDiagnostics`).
2. `midiEndpointAppeared(id:name:)` records one appeared call with the given id and name, and `midiEndpointDisappeared(id:)` one disappeared call; an event fed after an endpoint disappears still logs its event (the seam does not depend on endpoint lifecycle state). Pinned in MIDIDiagnosticsTests.
3. Default construction (no `midiDiagnostics` argument) routes strikes with `SilentMIDIDiagnostics`: every existing AppState test passes unchanged — the seam adds no observable behavior beyond the calls it receives.
4. Verifiable by reading `MIDIDiagnostics.swift` against `AppState.logAudioFailure`: the `OSLogMIDIDiagnostics` body sits inside the `#available(macOS 14, iOS 17, *)` guard, and below it nothing is logged; no host-side os_log assertion is made (the fake pins the contract).
5. `docs/invariants.md`: the "RootView + GrownUpsSheet + DrumPadApp" section gains a bullet — every decoded MIDI event and every endpoint appearance/removal mirrors to os_log (subsystem `com.drumpad.DrumPadApp`, category `MIDI`) while the sheet's Controller activity monitor stays capped, newest-first, and in-memory — naming MIDIDiagnosticsTests; the coverage index gains `MIDIDiagnostics.swift`.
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
