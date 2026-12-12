<!-- Per-subsystem invariants: App service seams — part of the invariants index in docs/invariants.md -->

## App service seams (Sources/DrumPadApp/AudioPlayback.swift, AudioSessionConfig.swift, ScreenAwake.swift, PadPressTracker.swift)

### Audio seam (app-target playback, plan part 3/5)

- `PadSession.voiceBuffer(forPad:)` (Sources/DrumPadCore/PadSession.swift)
  forwards to the pool's current voice buffer: the kit render (or session
  override) for pads 0–15, nil outside that range or for a pad with no sound.
  It is the app's only route to the rendered buffers; `VoicePool` stays pure
  Foundation. Pinned by
  `testVoiceBufferReturnsKitBufferForMappedPadsAndNilOutsideRange`
  (Tests/DrumPadCoreTests/PadSessionVoiceTests.swift).
- Every non-nil `PadSessionOutcome` from `AppState.feed` plays through the
  injected `PadAudio` (`audio.play(pad:gain:)`, gain already master-scaled);
  discovery feeds, unmapped notes, and velocity-0 releases record no call.
  The default backend is `SilentAudio`; `AudioPlayback` (AVAudioEngine, one
  preloaded player node per pad) is attached by `AppState.launch`, which
  degrades to silence when the engine cannot start. AVFoundation enters
  `Sources` in exactly five files: `AudioPlayback.swift` (playback),
  `MicCapture.swift` (capture), `MicPermission.swift` (the mic-permission
  seam), `AudioSessionConfig.swift` (the iOS-only session backend, guarded
  by `#if os(iOS)`), and `AudioInterruptionRecovery.swift` (the iOS-only
  interruption-recovery seam, also guarded by `#if os(iOS)`). Pinned by
  `testMappedStrikePlaysPadAtVelocityMappedGain`,
  `testUnmappedNoteAndReleaseRecordNoPlayback`, and
  `testAudioPlaybackPreloadsAndPlaysWithoutHardware`
  (Tests/DrumPadAppTests/AppStateTests.swift). `AudioPlayback`'s own skip
  and no-op rules — empty buffers (and an empty `buffers` dictionary) get
  no player node, and `replace` on an unassigned pad or with empty samples
  is a no-op that never reaches the frame-count force-unwrap — are pinned
  by the tests in
  Tests/DrumPadAppTests/AudioPlaybackTests.swift.
  (added by the coverage role 2026-12-09)
- Retrigger choke: `AudioPlayback.play(pad:gain:)` schedules with
  `AVAudioPlayerNodeBufferOptions.interrupts`, so a rapid re-hit of one pad
  chokes whatever that pad's player node was still playing and sounds at its
  strike time — it never queues behind the previous hit (the mashable-pad
  fix; standard drum-machine retrigger semantics). Each pad has its own
  player node, so strikes on different pads are independent and still sound
  together. The edge contract — repeated `play`/`replace` on one pad, with
  `replace` interleaved mid-storm, never traps and leaves the pad playable
  — is pinned by
  `testRapidRetriggerHammerOnOnePadNeverTrapsAndPadStaysPlayable`
  (Tests/DrumPadAppTests/AudioPlaybackTests.swift). Validation gap: the
  choke itself is render-bound — the test host cannot audition engine
  output, so confirmation is a real-iPad audition (rapid re-hits sound at
  strike time; re-hitting a pad mid-recording chokes the recording).
  (added by the feature role 2026-12-11)
- Output-latency read-out: `PadAudio.outputLatencyMilliseconds` defaults to
  `nil` (silent backends, fakes, previews report none); `AudioPlayback`
  reports `AVAudioSession.outputLatency` in whole milliseconds (rounded) only
  while the engine is running and the value is positive, so a stopped engine
  shows no stale number (the override is guarded `#if os(iOS)` — the session
  latency API is `API_UNAVAILABLE(macos)`; other platforms keep the nil
  default). `AppState.audioLatencyMilliseconds` is a computed
  passthrough; the grown-ups About section renders it through
  `GrownUpsSheet.latencyRow(_:)` ("Audio latency: N ms", nil for no positive
  value) and shows nothing when the value is nil. Pinned by
  `testLatencyRowOnlyForPositiveMilliseconds`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift),
  `testOutputLatencyMillisecondsIsNilBeforeStart` and
  `testSilentAudioReportsNoOutputLatency`
  (Tests/DrumPadAppTests/AudioPlaybackTests.swift), and
  `testAudioLatencyMillisecondsFlowsThroughAudioSeamVerbatim`
  (Tests/DrumPadAppTests/AppStateTests.swift). Validation gap: the positive
  path of the real `AVAudioSession.outputLatency` is hardware/render-bound —
  the test host cannot pin a nonzero session latency — so confirmation is a
  real-iPad check (running engine shows a plausible milliseconds row). The
  headless `xcodebuild` CI step (see the CI bullet) at least compiles this
  iOS-only branch on every push.
  (added by the feature role 2026-12-11)
- Record-gesture output mute: while the record-gesture mirror is armed, the
  playback output is muted — `AppState`'s `onRecordingPadChange` closure
  calls `PadAudio.setOutputMuted(pad != nil)` at the single point the mirror
  toggles, so every arm mutes and every gesture-end path (release,
  `abort()`, capture-start failure, background/interruption end) un-mutes;
  `AudioPlayback` flips its `isOutputMuted` flag and the engine's main
  mixer volume (the only place output level is set — `play` sets per-node
  gains). The commit audition (`audio.play`) runs after the un-mute, so a
  committed recording's confirmation stays audible. The protocol defaults
  keep `SilentAudio` and test fakes a no-op with `isOutputMuted == false`.
  Pinned by `testRecordGestureMutesOutputWhileArmedAndUnmutesOnRelease`,
  `testCaptureStartFailureEndsGestureWithOutputUnmuted`, and
  `testPlainStrikesNeverMuteOutput`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift) and
  `testSetOutputMutedFlipsIsOutputMutedBeforeStart`
  (Tests/DrumPadAppTests/AudioPlaybackTests.swift).
  (added by the feature role 2026-12-11)
- Interruption/route-change recovery: `AudioPlayback` exposes `isRunning`
  (read-through to `engine.isRunning`) and `restartIfStopped()` (restarts
  only when stopped — a no-op while running; the preloaded graph survives an
  interruption; THROWS when the restart fails, never swallowing it). `SystemAudioInterruptionRecovery` (iOS) observes
  `AVAudioSession.interruptionNotification` — restarting only when the
  interruption ended with `.shouldResume` — and
  `AVAudioEngineConfigurationChangeNotification`; its parsing handlers are
  platform-free so any host pins them. A BEGAN interruption additionally
  invokes the injectable `onInterruptionBegan` handler — all three recovery
  hooks are `@MainActor @Sendable` (the notification path sends them across
  isolation into a main-actor Task) — set by
  `AudioBringUp.startEngine` (reached through `AppState.startEngine`'s
  forwarder; shared by `launch` and the degraded retry) on the
  system instance (a downcast, so the protocol
  stays unchanged), with the state captured weakly to avoid a
  state↔recovery retain cycle — so an in-flight record gesture ends through
  `abortRecordGesture()` instead of committing the truncated capture; a BEGAN
  payload never restarts playback. A restart that FAILS on either notification
  path (ended interruption with `.shouldResume`, route change) reports through
  the injectable `onRestartFailure` handler — set by
  `AudioBringUp.startEngine` (reached through `AppState.startEngine`'s
  forwarder) on
  the system instance like `onInterruptionBegan` — which logs the failure and
  flips `audioDegraded` instead of letting the pads go silent with no signal.
  The counterpart `onRestartSuccess` hook (wired in the same place) clears
  `audioDegraded` when a notification-path restart succeeds, so a recovered
  restart never leaves a stale "Audio unavailable" note behind. Pinned by
  `testInterruptionBeganInvokesHandlerOnceAndRestartsNothing`,
  `testInterruptionEndWithShouldResumeDoesNotInvokeBeganHandler`,
  `testMalformedOrMissingPayloadInvokesNothing`, and
  `testFailedRestartReportsThroughOnRestartFailureHook` and
  `testSuccessfulRestartReportsThroughOnRestartSuccessHook`. The wiring half —
  `startEngine` attaching the hook to a `SystemAudioInterruptionRecovery`
  so a BEGAN interruption aborts the in-flight gesture — is pinned by
  `testStartEngineWiresInterruptionBeganHookToAbortRecordGesture`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift); the restart-failure
  wiring half — firing the hook startEngine attaches flips
  `audioDegraded` — is pinned by
  `testStartEngineWiresRestartFailureHookToDegradeAudio` in the same file. `AppState.launch` wires the recovery
  (`audioInterruptionRecovery:`, defaulted to
  `launchDefaultAudioInterruptionRecovery()`: the system observer on iOS,
  `NoAudioInterruptionRecovery` elsewhere) to the started playback exactly
  once, after `playback.start()` succeeds. Pinned by the tests in
  Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift (restart
  contract, observer parsing, macOS no-op factory, launch wiring) and, for
  the REAL `AudioPlayback` conformance (`isRunning` false before start;
  `restartIfStopped()` starts the stopped engine and is a no-op while
  running), by Tests/DrumPadAppTests/AudioPlaybackTests.swift.
  (added by the coverage role 2026-12-09)

### Audio session seam (Sources/DrumPadApp/AudioSessionConfig.swift)

- `AppState.launch` (async) configures the audio session for play-and-record
  (`AudioSessionConfiguring.configureForPlayRecord()`, default
  `launchDefaultAudioSessionConfig()`) before starting the playback engine,
  inside the same `do` block: a session failure degrades to the default
  `SilentAudio` exactly like an engine failure. On iOS the backend sets
  `.playAndRecord` + `.defaultToSpeaker` and activates the session by running
  the synchronous `setActive(true)` on a background queue via `performOffMain`
  and awaiting it — `setActive` warns and can block the main thread while
  audio hardware responds when called from it, so the main thread never
  executes it, which is the call shape the system warning describes. (The
  completion-handler `activate(options:completionHandler:)` is not used: the
  CI runner's iOS 26 SDK marks it unavailable, failing the workflow's headless
  xcodebuild step — the only step that compiles this iOS-only path; a
  source-level test pins it out.) The async seam is why `AppState.launch` is
  `async` end to end; the session-before-engine order is unchanged. Every other
  host gets the `NoAudioSessionConfig` no-op. `AppState.init` never touches the
  session (tests and previews stay silent). Manual iPad check: with the
  hardware mute switch set, striking a pad still produces sound, and a
  long-press recording plays back from its pad. `performOffMain` (any platform)
  is pinned by `AudioSessionConfigTests` (work runs off the main thread,
  result and error propagate, and the source stays clear of the runner-SDK
  unavailable activate overload); the activation path itself needs a real
  device/simulator launch to observe.
- The configuration await is bounded (`configureForPlayRecord(boundedBy:)`,
  reached from `startEngine` with `AppState.launch`'s `sessionConfigTimeout:`,
  default `AppState.defaultSessionConfigTimeout` = 10 s): the off-main
  `setActive` may never return, and an unbounded await would leave
  launch's ProgressView up forever — the app unusable until a force-quit.
  The first of (configuration result, timeout) wins through a first-resolver
  continuation that resumes exactly once; a timeout throws
  `AudioSessionConfigError.timeout` into the same logged degrade path as any
  other session failure, and the configuration task is cancelled after the
  timeout resolves (resolve-before-cancel, so a cooperative configuration's
  `CancellationError` can never win the race). A parked system completion
  leaks one suspended task per attempt — the price of not waiting on it.
  The protocol refines `Sendable` — the bounded wrapper runs the
  configuration inside a `Task`, so the existential crosses isolation
  boundaries (backends are stateless; test doubles are main-actor-guarded,
  `@unchecked Sendable`). Pinned compile-time by `testProtocolIsSendable`.
  Pinned by `testBoundedConfigureThrowsTimeoutWhenTheConfigurationHangs`,
  `testBoundedConfigurePropagatesTheConfigurationError`,
  `testTimeoutErrorDescriptionNamesTheBound` (Tests/DrumPadAppTests/AudioSessionConfigTests.swift)
  and `testLaunchBoundsAHangingSessionConfiguration`
  (Tests/DrumPadAppTests/AppStateLaunchTests.swift).
- A degraded launch is never silent: the audio bring-up cluster
  (`startEngine`, `holdAudioRetry`, `retryAudio()`,
  `restartAudioIfStopped()`, and the private failure reporters) lives in
  `AudioBringUp` (Sources/DrumPadApp/AudioBringUp.swift), reached through
  AppState's one-line forwarding methods; the `audioDegraded` mirror stays on
  AppState. `startEngine` logs one line naming the failing stage (session
  configuration or engine start) and its error, `launch`'s catch flips
  `audioDegraded` and holds a retry closure, `retryAudio()` re-runs the
  bring-up and clears the flag only on success (a failed retry stays
  degraded), and `sceneBecameActive()` retries on every foreground return
  while degraded (`RootView.degradedAudioNote` renders the status-area note).
  The same contract covers a failed engine restart mid-session:
  `restartAudioIfStopped()` and the recovery's `onRestartFailure` hook route
  the throw to `handleAudioRestartFailure` (logs stage "engine restart",
  flips `audioDegraded`), and `startEngine` holds the retry closure from
  every successful bring-up, so the next foreground return's `retryAudio()`
  has the full bring-up available; a successful restart clears the flag —
  both through `restartAudioIfStopped()` and through the recovery's
  `onRestartSuccess` hook when a notification-path restart brings the engine
  back.
  Pinned by `testLaunchConfiguresAudioSessionExactlyOnce`,
  `testLaunchWithFailingAudioSessionStillProducesUsableSilentState`,
  `testFailedLaunchMarksAudioDegradedForStatusArea`,
  `testRetryAudioClearsDegradedAfterSuccessfulRetry`,
  `testRetryAudioStaysDegradedWhenRetryFails`,
  `testRetryAudioIsNoOpWhenAudioLive`
  (Tests/DrumPadAppTests/AppStateLaunchTests.swift), and at the seam itself
  `testStartEngineSessionFailureThrowsBeforeAnyEngineStarts` (the stage
  order: a refusing configuration throws before any buffer gather or engine),
  `testRetryAudioWithNoHeldRetryIsNoOpEvenWhenDegraded` (the held-retry
  guard), `testStartEngineSuccessHandsOverStartedEngineAndRetainsRecovery`
  (the success-path callback wiring), and `testUnwiredSeamIsInertWithDefaultCallbacks`
  (Tests/DrumPadAppTests/AudioBringUpTests.swift).

### Screen-awake seam (Sources/DrumPadApp/ScreenAwake.swift)

- A successful `AppStateLaunch` calls `ScreenAwake.setKeptAwake(true)` at
  launch (default `launchDefaultScreenAwake()`: `IOScreenAwake` sets
  `UIApplication.shared.isIdleTimerDisabled` where UIKit is importable,
  `NoScreenAwake` elsewhere), and re-arms it on every `.active` scene
  transition (`sceneBecameActive()`) — iOS resets the idle timer when the
  app backgrounds, so the launch-time arm alone would leave Auto-Lock to dim
  and lock the screen after the first backgrounding; the failure path (error
  view) changes nothing on any transition. The same `.active` transition also
  restarts a stopped audio engine via `AppState.restartAudioIfStopped()` —
  iOS stops the `AVAudioEngine` on backgrounding and a switch that was not an
  interruption posts no notification for the interruption recovery to act on;
  the conditional cast on `AudioPlaybackRestarting` makes the call a safe
  no-op on the default `SilentAudio` backend, and no-op while running is the
  guard inside `AudioPlayback.restartIfStopped` (no second start path, no
  double-start). A restart that throws is reported, not swallowed:
  `restartAudioIfStopped()` logs the stage and flips `audioDegraded` (a
  successful restart clears it), so the failure is visible and retryable.
  Pinned by `testRestartAudioIfStoppedForwardsToRestartableBackend`,
  `testRestartAudioIfStoppedIsSafeNoOpOnSilentBackend`,
  `testRestartAudioIfStoppedMarksDegradedWhenRestartThrows`,
  `testSceneBecameActiveRearmsAudioEngineAfterSuccess`, and
  `testSceneBecameActiveNeverRestartsAudioAfterFailure`. Manual iPad check: with
  Auto-Lock enabled, several minutes of pad-only play leave the display on and
  struck pads still flashing, including after backgrounding the app and
  returning. Pinned by
  `testSuccessfulLaunchKeepsScreenAwakeExactlyOnce`,
  `testFailedLaunchNeverTouchesScreenAwake`,
  `testSceneBecameActiveRearmsScreenAwakeAfterSuccess`, and
  `testSceneBecameActiveNeverTouchesScreenAwakeAfterFailure`
  (Tests/DrumPadAppTests/AppStateLaunchTests.swift).

### Record-press tracker (Sources/DrumPadApp/PadPressTracker.swift)

- `RootView` tracks the active record press per pad: only the first pad's
  first drag change owns the gesture (`begin(pad:)` is false for every later
  change, on the same or another pad), and only that pad's own release ends
  it (`end(pad:)` is false for a release from any other pad, or while idle).
  A shared Bool let a second finger's release call `recordRelease()` and end
  the first finger's still-held recording early. Pinned by
  `PadPressTrackerTests`
  (Tests/DrumPadAppTests/PadPressTrackerTests.swift), including the
  two-finger case: pad 7's release leaves pad 3's press intact.

