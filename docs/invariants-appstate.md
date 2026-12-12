<!-- Per-subsystem invariants: AppState (app-target state bridge) — part of the invariants index in docs/invariants.md -->

## AppState (app-target state bridge)

- `AppState(sampleRate:kitAssignment:now:)` is a throwing MainActor bridge over
  `PadSession`: construction surfaces the session's validation errors (invalid
  kit, sample rate outside `VoicePool.minSampleRate`…`maxSampleRate`) instead
  of trapping, and `DrumPadApp`'s `AppStateLaunch` factory renders a plain
  text error view on failure. Pinned by `testInitThrowsOnOutOfRangeSampleRate`
  (Tests/DrumPadAppTests/AppStateTests.swift) and the factory's failure-capture
  tests `testLaunchCapturesOutOfRangeSampleRateAsFailure` and
  `testLaunchCapturesInvalidKitAsFailure`
  (Tests/DrumPadAppTests/AppStateLaunchTests.swift).
- `kitName` is fixed for a state's life and defaults to
  `KitAssignment.defaultKit.name` ("DrumPad Kit"): `KitAssignment` carries the
  name (validation never consults it), `AppState.init` takes a defaulted
  `kitName:` parameter, and `launch` forwards its own defaulted parameter to
  `init`. The top bar shows it, and the grown-ups sheet's About section reads
  it; the app's chrome (remap, master volume, recorded pads, restore pad
  sounds, connection help, controller activity, about) lives behind the ⚙️
  sheet in `GrownUpsSheet`, and starting a remap requires a
  ~0.6 s long-press there — a plain tap never starts or alters one; the
  "Reset remap" row (`AppState.clearRemap()`) is gated by the same long-press,
  since erasing the persisted bindings is a destructive persisted change, and
  the "Restore pad sounds" row (`AppState.restorePadSounds()`) carries the same
  gate — it persists nothing but discards the session's recordings. Pinned by
  `testKitNameDefaultsToDefaultKitNameAndForwardsArgument` (AppStateTests.swift)
  and the `name` tests in KitAssignmentTests.swift.
- `appVersion` is fixed for a state's life and defaults to
  `AppVersion.summary()` (Sources/DrumPadApp/AppVersion.swift): the bundle's
  `CFBundleShortVersionString` when
  non-empty, else `CFBundleVersion` when non-empty, else the fixed fallback
  `"Version unavailable"`. `AppState.init` takes a defaulted `appVersion:`
  parameter and `launch` forwards its own defaulted parameter to `init` —
  the same shape as `kitName`. The grown-ups sheet's About section renders
  `appState.appVersion`. Pinned by the `summary(from:)` stub-bundle tests in
  `AppVersionTests.swift` and
  `testAppVersionDefaultsToBundleSummaryAndForwardsArgument`
  (AppStateTests.swift).
- The default clock (`AppState.defaultClock`) is the monotonic system
  uptime, not the wall clock: every `now` consumer measures a duration
  (flash expiry at strike time + 0.2 s, record-gesture long-press/auto-cap),
  and a wall-clock step — NTP correction, a user time change, sleep/wake
  resync — would leave struck pads flashing until the clock catches up (or
  expire them instantly on a forward step). `init` and `launch` both default
  to the single-source closure. Pinned by
  `testDefaultClockIsMonotonicUptimeNotWallClock` (AppStateTests.swift).
- `feed(note:velocity:)` registers the stand-in endpoint via
  `endpointAppeared` before routing the event, so discovery feeds return nil
  while a mapped strike returns the outcome; `tickFlashExpiry()` advances the
  grid to the injected clock. The `@Published` mirrors (`isMapped`,
  `remapLooksStale`, `flashingPads`, `connectionStatus`,
  `connectedControllerName`) refresh on both seams, assigning only
  the mirrors whose value actually changed so unchanged events (note-offs)
  never notify the view. Pinned by
  `testFreshStateReportsDisconnectedAndNotMapped`,
  `testDiscoveryFeedsReturnNilThenMapAndConnect`,
  `testSyncOnlyPublishesWhenMirroredStateChanges`, and
  `testStrikeFlashesFifthPadAndExpiryClearsIt` (AppStateTests.swift).
  `connectedControllerName` tracks endpoint appearance and disappearance —
  `midiEndpointAppeared(id:name:)` sets it, the last
  `midiEndpointDisappeared(id:)` clears it, and `feed`'s stand-in endpoint
  registers as "Simulated SMC-PAD" on a fresh state; the grown-ups sheet's
  Connection row is a pure read-out of it. Pinned by
  `testConnectedControllerNameMirrorsEndpointEvents` and the extended
  `testFreshStateReportsDisconnectedAndNotMapped` (AppStateTests.swift).
- `midiData(endpointID:endpointName:bytes:)` registers the endpoint via
  `endpointAppeared`, decodes the raw bytes with the per-endpoint
  `MIDIPacketParser` the state owns (one parser per endpoint id: the byte
  stream is per-endpoint and CoreMIDI interleaves sources, so one endpoint's
  partial message is never completed by another endpoint's bytes), and routes
  each completed event through the session for that endpoint;
  `midiEndpointAppeared(id:name:)` / `midiEndpointDisappeared(id:)` forward to
  the session's endpoint-lifecycle methods — disappearance also drops that
  endpoint's parser state, so a reconnect's bytes cannot complete a stale
  partial message, and when the disappearance drops the session to
  `.disconnected` with a record gesture armed it ends the gesture through
  `abortRecordGesture()` (returned as an awaitable task; the status check
  keeps a multi-endpoint loss inert). All three refresh the `@Published`
  mirrors. `midiData` plays each mapped strike through the injected `PadAudio`
  seam exactly like `feed` does (discovery feeds stay silent). Pinned by
  `testMidiDataMapsNotesInOrderAndFlashesFirstMappedStrike`,
  `testMidiEndpointDisconnectionPanicsGridThenReconnectFlipsStatus`,
  `testMidiDataRegistersEndpointSoStatusFlipsToConnected`,
  `testMidiDataPlaysMappedStrikesThroughAudio`,
  `testInterleavedEndpointsKeepSeparateParserState`, and
  `testEndpointDisappearanceDropsItsParserState` (AppStateTests.swift).
- Direct pad strike (`PadSession.strike(pad:velocity:)`, exposed as
  `AppState.strike(pad:velocity:)`): the on-screen tap seam. Bypasses the
  hardware pipeline — no note observed, no mapper gate, nothing in the note
  store or activity log — so GUI taps sound and flash with or without a
  controller, including before auto-map completes. On-screen taps strike at
  `RootView.tapStrikeVelocity` (127), the hardware's fixed velocity, so a tap
  plays at gain 1.0 — the same level as a physical strike. Suppressed for the pad
  being recorded, like `handle`. Pinned by
  `testStrikePlaysWithoutMappingAndSuppressesRecordingPad`
  (PadSessionStrikeTests.swift) for the core seam, and by `AppStateStrikeTests`
  (AppStateStrikeTests.swift) for the app-layer wrapper: a tap plays at full
  gain, flashes, and fires haptics before auto-map completes, leaves the activity log and
  connection state untouched, and a nil outcome (out-of-range pad, release) plays nothing.
- Haptics seam: a mapped strike fires the injected `PadHaptics.trigger()`
  exactly when audio plays, on both `feed` and `midiData`; discovery feeds,
  unmapped notes, and note-offs never fire it. `init`'s `haptics:` parameter
  defaults to `SilentHaptics` (existing constructions behave as before), and
  `launch` installs `launchDefaultHaptics()`, which degrades to
  `SilentHaptics` where CoreHaptics cannot be imported or the hardware
  reports no support — every CoreHaptics reference lives inside
  `#if canImport(CoreHaptics)` in `PadHaptics.swift`, the repo's only file
  importing it. Engine-state flags live in the lock-guarded
  `HapticsEngineFlags` box so CoreHaptics' handler threads and `trigger()`
  never race. `RootView` renders flashing pads with a brief scale-up and
  brightness lift. Pinned by
  `testMappedStrikeThroughFeedFiresHapticsOnce`,
  `testUnmappedNoteAndNoteOffFireNoHaptics`,
  `testMidiDataFiresHapticsOnlyForMappedStrikes`, and
  `testDefaultHapticsKeepsExistingBehaviorUnchanged` (AppStateTests.swift).
- VoiceOver announcement seam: the eleven grown-up state transitions announce
  through the injected `AccessibilityAnnouncer` exactly once on a real change
  — `startLearning` (valid pad only), `stopLearning` (only when armed), the
  remap learn bind: `routedOutcome` announces `learnBound` ("Pad N remapped")
  only inside its `do` block after both `session.remap` and
  `remapStore.save` succeed, so velocity-0 releases, invalid notes, and
  refused binds (the `catch` path) announce nothing, and `routeStrike`'s
  dual-transport echo guard runs before learn-mode handling, so an echo copy
  never announces — the
  record gesture's arm and commit (via `RecordingGesture`'s
  `onRecordingPadChange`/`onOverrideCommit`), the record gesture's capture
  failure (`onCaptureFailure` now carries the failed pad, and `AppState`
  announces `recordingFailed` — "Recording Pad N failed — that pad still
  plays its original sound" — exactly once per real failure: start-throw,
  stop-throw, and pool-rejection; too-short discards stay silent), the record abort:
  `abortRecordGesture()` announces `recordAborted` ("Recording Pad N
  stopped — not saved") once per real armed discard — silent on idle
  aborts, on pending-candidate aborts (the `recordingPad` mirror is nil
  below the arm threshold), and on too-short discards, which never take
  this path, `runTestSweep` (start at entry — a Task cancelled before its
  first line is a complete no-op and announces nothing, so a sweep a strike
  or a replacing toggle beat to the draw never speaks —,
  end in the existing `defer`, so completion, cancellation after start, and
  backgrounding each announce the end exactly once), `clearRemap`,
  `restorePadSounds`
  (announces `recordingsRestored` exactly once when the reset reverts at
  least one recording; a no-recordings restore and any repeat restore
  announce nothing), the auto-map completion flip: `sync()`'s mapped-mirror
  guard announces `mappingComplete` ("All 16 pads mapped") only on a
  false→true flip — once per real completion, silent on launch (`init`
  assigns the mirrors directly, bypassing `sync()`) and no-op syncs, and
  never on the true→false direction — `clearRemap` announces its own reset,
  and because `session.clearRemap()` re-derives the auto-map from the
  retained note store inside the action, `isMapped` never observably drops
  there — and the MIDI connection
  flip: `sync()`'s status-mirror guard announces `controllerConnected` (named
  with `session.connectedControllerName`) or `controllerDisconnected` exactly
  once per real connected ↔ disconnected flip, so launch (`init` assigns the
  mirrors directly, bypassing `sync()`) and no-op syncs — feeds and
  re-appeared already-registered endpoints — stay silent. Guard-refused and
  no-op paths announce nothing, and `init`'s `announcer:` parameter defaults
  to `SilentAnnouncer` so a default-constructed `AppState` never speaks;
  `launch` installs `SystemAnnouncer`, whose `UIAccessibility` post lives
  inside `#if canImport(UIKit)` in `AccessibilityAnnouncer.swift`, the repo's
  only file referencing `UIAccessibility`. Wording is the pure static
  `AccessibilityAnnouncement` constants (1-based pad names matching
  `RootView.padAccessibilityLabel`). Pinned by `AppStateAnnounceTests`
  (including `testConnectionFlipsAnnounceOnceEachAndRepeatsAreSilent`,
  `testDefaultAnnouncerConnectionSequenceIsSilent`, and
  `testMappingCompletionAnnouncesOnceOnRealFlip`) and the learn-bind cases
  `testLearnBindAnnouncesOnceAndDisarmsSilently`,
  `testLearnVelocityZeroReleaseAnnouncesNothing`, and
  `testLearnBindEchoAnnouncesOnlyOnce`,
  `testRecordArmAndCommitAnnouncePads`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift), the capture-failure
  announcement cases `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`, and
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift), and the abort-announcement cases
  `testAbortAnnouncesDiscardedPad`,
  `testPendingCandidateAbortAnnouncesNothing`,
  `testIdleAbortAnnouncesNothing`,
  `testDisconnectAbortAnnouncesDisconnectedAndAbortedPad`, and
  `testDisconnectWithNoGestureAnnouncesOnlyDisconnected`
  (AppStateRecordGestureTests.swift), and the restore-announcement cases
  `testRestorePadSoundsAnnouncesWhenRecordingsRevert` and
  `testRestorePadSoundsWithoutRecordingsAnnouncesNothing`
  (AppStateRecordStateTests.swift).
- `AppState.masterVolume` is a `@Published` mirror of `PadSession.masterVolume`
  (now `public private(set)`), refreshed by `init` and every `sync()`;
  `AppState.setMasterVolume(_:)` clamps into `0.0...1.0` (NaN to 0.0) so the UI
  can never hand the core setter a rejected value; restore-at-init mirrors it —
  non-finite stored volume restores the 1.0 default, finite values clamp
  (`testOutOfRangeStoredVolumeClampsAndDefaultApplies`). `GrownUpsSheet`, opened
  from `RootView`'s ⚙️ button, shows the volume slider behind the grown-ups gate,
  and pads carry their reading-order number (1–16, top-left first) as an overlay.
  Pinned by `testMasterVolumeStartsAtDefault`,
  `testSetMasterVolumeHalvesStrikeGainExactly`,
  `testSetMasterVolumeClampsOutOfRangeWithoutThrowing`, and
  `testVolumeZeroStillFlashesPadsAndPlaysSilence` (AppStateTests.swift).
- `AppState.kitSound(forPad:)` returns the kit sound the session was built
  with for a pad, or `nil` outside `PadLayout.padRange` (matching
  `KitAssignment.sound(forPad:)`); the map is stored at init and never
  mutated, so the grid's colors are stable for the session's life. A recorded
  override swaps the pad's buffer, not its `KitSound`, so colors never change
  when a pad is recorded; the recorded-state marker is purely additive —
  `RootView` draws a 10×10 pt `Color.white` filled circle with a 1 pt
  `Color.black.opacity(0.35)` stroke, inset 6 pt from the trailing-top corner,
  on each pad whose index is in `AppState.recordedPads`, over the unchanged
  fill. `RootView` fills each non-flashing, non-recording
  pad with `KitPalette.hue(for:)` (even 1/16 step over `KitSound.allCases`);
  flashing keeps `Color.accentColor`, recording keeps solid red with the countdown read-out
  (`ceil` of `recordingSecondsRemaining`, white bold) centered on the pad while it records — a pure
  read-out, the view adds no timing logic. The view-side precedence — recording
  wins over a still-active strike flash, then flashing, then kit hue, then the
  gray fallback — is the pure static `RootView.padFillRole(recording:flashing:
  hasKitSound:)`, which `padFillColor(_:)` only maps to colors. Pinned by
  `testKitSoundForPadFollowsDefaultKit`,
  `testKitSoundForPadNilOutsidePadRange`,
  `testKitSoundForPadReflectsCustomKitAssignment` (AppStateTests.swift),
  `testPadFillRoleRecordingWinsOverFlashing`,
  `testPadFillRoleFlashingWithoutRecording`, and
  `testPadFillRoleKitColorVersusNoKitFallback` (RootViewStatusTests.swift), and
  the hue contract in `KitPaletteTests.swift` (Tests/DrumPadCoreTests).
- Record lifecycle (`recordPress(pad:)`, `recordRelease()`,
  `tickRecordGesture()`): drives `PadSession`'s record gesture against the
  injected `MicCapture` seam, with `recordingPad` as the `@Published` mirror
  set when the gesture arms (0.6 s via tick) and cleared when it stops.
  `recordPress(pad:)` ends an in-flight "Test all pads" sweep through
  `stopTestSweep()` before pressing — pinned by
  `testRecordPressEndsAnInFlightSweep` (Tests/DrumPadAppTests/). So does any
  strike: `feed(note:velocity:)` and `strike(pad:velocity:)` each call
  `stopTestSweep()` at the top (a no-op when idle), and so does the real
  CoreMIDI seam `midiData(endpointID:endpointName:bytes:)` for every decoded
  event (`feed` is only the simulated stand-in), so live play always ends
  the diagnostic sweep; the ending strike still plays and flashes its own pad
  through the normal `playStrike` path, and the sweep's existing `defer`
  announces `testSweepEnded` (pinned in AppStateAnnounceTests) — pinned by
  `testHardwareStrikeEndsAnInFlightSweep`,
  `testCoreMIDIStrikeEndsAnInFlightSweep`, and
  `testOnScreenTapEndsAnInFlightSweep` (Tests/DrumPadAppTests/). Garbage
  bytes — a stray status byte or a partial message that decode to no event —
  never end the sweep (the `stopTestSweep()` call sits inside the decode loop,
  so only decoded events cancel it), pinned by
  `testGarbageMIDIBytesNeverEndAnInFlightSweep` (Tests/DrumPadAppTests/).
  Starting a
  sweep likewise replaces the held Task instead of orphaning it:
  `toggleTestSweep()` cancels any Task it holds before creating the new one,
  so a toggle that lands before the first sweep Task's body runs (two
  toggles with no actor yield between) can never run two sweeps at once or
  lose a handle to `stopTestSweep()`, and the cancelled Task's cancelled-
  before-start guard makes it a complete no-op — pinned by
  `testToggleBeforeFirstSweepTaskStartsReplacesItWithoutOrphaningIt`
  (Tests/DrumPadAppTests/). The other
  direction: `toggleTestSweep()` also refuses a pending candidate
  (`PadSession.pendingRecordPad`, a held long-press below the 0.6 s
  threshold), so a sweep never starts under a press that is about to arm —
  pinned by `testToggleTestSweepIsIgnoredWhileLongPressIsPending`.
  `recordingSecondsRemaining` is the pad's countdown read-out: refreshed inside
  `tickRecordGesture()` from `PadSession.recordingRemainingSeconds(now:)`, assigned only when it
  differs so idle ticks do not republish, and nil whenever no recording runs (the countdown clears
  on the stop/auto-cap tick). Pinned by
  `testCountdownMirrorTracksRemainingSecondsAndStopsRepublishingWhenIdle`.
  The
  three methods — and `MicCapture.stop()` itself — are `async`: a backend's
  finalization wait suspends instead of blocking the caller, because in the
  app every call runs on the main actor (gesture release, the flash/record
  ticker) and a blocking wait would freeze the grid and the ticker for the
  stall's duration. `MicCapture` is `@MainActor` so conformances are
  main-actor-isolated too (a fake's flags are race-free by isolation); its
  pure file read `AVMicCapture.samples(from:)` stays `nonisolated`. The
  read-back is converted to the session rate before the max-duration cap:
  `AVAudioRecorder`'s `AVSampleRateKey` is a request, not a guarantee (a
  Bluetooth headset can force the input route to 8/16 kHz), so
  `AVMicCapture.samples(from:targetSampleRate:)` resamples through
  `AVAudioConverter`'s streaming API and the cap counts session-rate
  samples. Every read-back failure (missing, corrupt, empty, truncated
  mid-data — a read that stops before the file's declared `framePosition`
  end — or unconvertible file) THROWS
  `MicCaptureError.finalizationFailed` — never
  returns nil — because the gesture discards a nil `stop()` result silently
  ("nothing recorded"): a lost capture must be reported, and a throw from
  `stop()` raises `AppState.lastCaptureFailed` (nothing wrong-speed is ever
  committed either way; pinned by
  `testSamplesConvertFromAForeignRateToTheTargetRate`,
  `testConversionFailureThrowsAndDeletesFile`,
  `testCorruptCaptureFileThrowsAndDeletesFile`, and
  `testTruncatedCaptureFileThrowsAndDeletesFile` in
  Tests/DrumPadAppTests/MicCaptureTests.swift). `AVMicCapture.stop()` polls for the finalized file with
  `Task.sleep` under a monotonic (system-uptime) 2 s bound — never
  `Thread.sleep`, never the wall clock — and generates the capture file URL
  per `start()`, so an overlapping stop can never read a file a newer
  recording is writing. A capture commit happens only when the mic actually started
  (`captureArmed`): a failed `mic.start()` ends the gesture immediately
  without commit, and a nil or throwing `stop()` never commits, so the pad
  keeps its kit sound — and because `AVMicCapture.stop()` throws rather than
  returning nil on a read-back failure, a lost real capture is REPORTED
  through `onCaptureFailure` instead of vanishing through the silent nil
  branch. A successful commit (peak-normalized by
  `VoicePool.setOverride`) swaps the pad's loaded buffer through
  `PadAudio.replace(pad:samples:)` — a default no-op via protocol extension
  (`SilentAudio` conforms without implementing it); `AudioPlayback`
  rebuilds the pad's PCM buffer with the same conversion as `init`, so a
  committed override plays immediately (PLAN.md §8). Arm-at-threshold,
  pre-threshold cancel, and the 8 s auto-cap are `RecordingSession`'s
  contract. A manual stop less than `minimumRecordingDuration` (0.5 s from
  arming) arrives as `.stopped(pad:, reason: .tooShort)`: the gesture stops
  `captureArmed`, finalizes the capture with `mic.stop()` (which deletes the
  capture file, as an abort's does), and DISCARDS it — no `applyRecordingOverride`,
  no `onOverrideCommit`, no `onCaptureFailure` (a discard is intended, not a
  lost recording), and the Recorded-pads mirror never sees the micro-recording.
  The auto-cap path is never `.tooShort`. Pinned by
  `testTooShortReleaseDiscardsCaptureWithoutCommit` and
  `testReleaseAfterMinimumDurationCommits` (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift).
  Pinned by `testArmThenReleaseCommitsNormalizedOverrideAndSwapsAudio`,
  `testReleaseBeforeThresholdCancelsWithoutCapture`, and
  `testAutoCapStopsAndCommitsWithoutRelease`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift);
  `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testNilCaptureResultKeepsKitSound`,
  `testRecordReleaseSuspendsDuringFinalizationWithoutHoldingTheCaller`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`, and
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit` (a captured buffer the
  pool rejects — over the 8 s cap or non-finite — ends the gesture with the
  mirror cleared, no audio swap, and the pad keeping its kit sound)
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift); and
  `testSilentAudioNeedsNoReplaceImplementation`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift). The gesture logic itself
  lives in `Sources/DrumPadApp/RecordingGesture.swift`; `AppState`'s record
  methods forward to it, and the `recordingPad`/override-commit wiring
  callbacks keep the published mirror and audio swap on `AppState`.
- `restorePadSounds()` is the grown-ups "restore pad sounds": it discards
  this session's recorded overrides via `PadSession.resetOverrides()`
  (nothing persisted — there is nothing to persist) and refreshes the mirrors.
  Remap bindings, master volume, and flash state are untouched; the reset is
  observable per strike through `PadSessionOutcome.voiceIsOverride`. Pinned by
  `testRestorePadSoundsRevertsStrikeToKitDefaultPath` (the restored strike
  renders at the pre-recording gain with `voiceIsOverride == false`),
  `testRestorePadSoundsWithoutRecordingsChangesNothing`, and
  `testRestorePadSoundsPreservesRemapVolumeAndFlash`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift).
- Mic permission seam: `AppState.recordPress(pad:)` no-ops unless the injected
  `MicPermissionProvider` reports `.granted`, so a denied or undetermined access
  state never arms the gesture or starts capture. `launch` attaches the real
  `AVMicCapture` backend (mono LinearPCM at the session rate via
  `AVAudioRecorder`, a unique temp file per capture, `stop` awaiting
  finalization under the monotonic 2 s bound and truncating to
  `VoicePool.maxDurationSeconds`) and `SystemMicPermissionProvider`
  (`AVAudioApplication` on iOS 17 / macOS 14, granted on older hosts);
  `AppState.requestMicPermission(completion:)` forwards the pre-prompt's system
  request, and `RootView` shows the explanation alert only on the first
  `.notDetermined` press. The pre-prompt's deferred press is routed through
  `RecordPromptGate` (Sources/DrumPadApp/RecordPromptGate.swift): a press
  whose originating drag ends before the alert is answered is discarded, so
  answering the alert can never arm a recording on a pad the child is no
  longer touching (the orphaned-press fix; a granted press with a still-live
  drag presses for real as before). Pad-grid drag presses are tracked per pad
  by `PadPressTracker` (Sources/DrumPadApp/PadPressTracker.swift): only the
  pad that actually pressed may end the gesture, so a second touch lifting
  off a different pad never fires `recordRelease()` for the held pad (the
  cross-pad fix; a shared "pressing" flag let any pad's release end another
  pad's recording). `MicCapture.samples(from:)` reads a recorded file
  back to mono `[Float]`, deletes the file, and returns nil for a missing or
  empty capture; it must return every frame the file holds — `AVAudioFile`'
  `read(into:)` short-reads the final partial packet, so the read loops over
  ≤4096-frame chunks (pinned by
  `testSamplesReadsAllTrailingFramesPastOneReadPacket`). `AVMicCapture.sweepStaleCaptureFiles(in:)` deletes every
  `drumpad-capture-*` leftover in a directory (never files without the
  prefix, tolerating a missing directory), and `AppState.launch` runs it over
  the temp directory before attaching the mic: a previous session's crash or
  force-quit mid-recording orphaned its capture file (its `stop()` never ran,
  so `samples(from:)`'s defer — the only deletion path — never executed), and
  recorded mic audio must never survive a relaunch (the brief's "nothing the
  user records is ever persisted"). Pinned by
  `testDeniedPermissionBlocksRecordPressEntirely`,
  `testNotDeterminedPressStartsNothingUntilPrePromptGrant`,
  `testNotDeterminedWithDeniedRequestStaysBlocked`,
  `testGrantedProviderRunsThePartOneLifecycleUnchanged`,
  `testPermissionStatusMirrorsTheInjectedProvider`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift),
  `testAVMicCaptureStopWithoutStartReturnsNil`,
  `testUnavailableMicCaptureStartThrowsAndStopReturnsNil`,
  `testDefaultMicBackendEndsGestureWithoutCommit`
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift),
  `testDragEndingBeforeTheAnswerDiscardsTheDeferredPress`,
  `testAnswerWithLiveDragPressesThePendingPad`, and
  `testPromptShowsOnlyOnce`
  (Tests/DrumPadAppTests/RecordPromptGateTests.swift),
  `testFirstPressWinsLaterPressesAreIgnored`,
  `testReleaseFromAnotherPadDoesNotEndTheGesture`,
  `testReleaseWhileIdleIsIgnored`, and
  `testAfterReleaseAnotherPadCanPress`
  (Tests/DrumPadAppTests/PadPressTrackerTests.swift),
  `testSamplesRoundTripMatchesWrittenSequenceAndDeletesFile`,
  `testSamplesReturnsNilForMissingFile`,
  `testSamplesReturnsNilForEmptyCapture`,
  `testSweepDeletesOrphanedCaptureFilesAndKeepsForeignFiles`,
  `testSweepToleratesMissingDirectory`, and
  `testTruncationCapMatchesVoicePoolConstant`
  (Tests/DrumPadAppTests/MicCaptureTests.swift), plus
  `testLaunchSweepsOrphanedCaptureFilesFromTempDirectory` for the launch-time
  call itself (Tests/DrumPadAppTests/AppStateLaunchTests.swift).
- Remap "learn" mode (`startLearning(pad:)`, `stopLearning()`,
  `learningPad`): while `learningPad` is set, a strike with velocity > 0 and
  a note in the MIDI range binds to that pad (`PadSession.remap`) instead of
  triggering — the strike is consumed (nil outcome, no playback, no flash),
  the session's `savedBindings()` bytes go to the `RemapStore` seam, and the
  mode clears. A velocity-0 release, an out-of-range note, or a remap throw
  leaves the mode armed and plays nothing; `startLearning` ignores pads
  outside `PadLayout.padRange`. The record gesture is refused while the mode
  is armed: `recordPress(pad:)` returns early when `learningPad != nil`, so a
  long-press never starts capture, never consumes the record-gesture slot, and
  leaves learn mode untouched. Persistence is an injectable seam like
  `PadAudio`/`MicCapture`: `RemapStore` (`load`/`save`), the real
  `UserDefaultsRemapStore` (suite `"drumpadapp"`, key `"remapBindings"`),
  and `NoRemapStore` (nil load, no-op save) as the tests/previews default.
  `AppState.init` passes `remapStore.load()` as `PadSession.init`'s
  `savedBindings:`, so a relaunch reconstructs the remapped session (malformed
  bytes are skipped by the core restore path); `launch` uses the real store.
  Pinned by `testLearnStrikeBindsNoteToPadPersistsAndConsumesStrike`,
  `testReleaseAndOutOfRangeNoteDoNotBind`, `testRelaunchRestoresSavedBindings`,
  `testStopLearningRestoresNormalTriggering`,
  `testStartLearningIgnoresOutOfRangePad`,
  `testRefusedBindStaysArmedPlaysNothingAndAnnouncesNothing`,
  `testUserDefaultsRemapStoreRoundTrip`, and `testNoRemapStorePersistsNothing`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift); the refused-gesture cases
  `testRecordPressWhileLearningIsRefused` and
  `testLearnModeSurvivesRefusedGestureThenBindsNormally` are in
  Tests/DrumPadAppTests/AppStateRecordGestureTests.swift.
- `AppState.clearRemap()` erases the manual bindings: it calls
  `PadSession.clearRemap()` (auto-map re-derived from the collected note stream), persists the
  now-empty bindings through the same `RemapStore.save` path learn-mode uses, and refreshes the
  published mirrors. With an empty note store the app stays unmapped ("Listening for pads…")
  until 16 distinct notes are observed again. Resetting the remap also cancels an armed learn mode: `clearRemap()` clears
  `learningPad` (the same disarm seam `stopLearning()` uses), so a reset-while-learning leaves
  the app striking normally rather than stranded in learn mode. Pinned by
  `testClearRemapPersistsEmptyBindingsAndRestoresAutoMap`,
  `testClearRemapWithEmptyNoteStoreStaysUnmapped`,
  `testClearRemapDisarmsArmedLearnMode`,
  `testStrikeAfterResetWhileLearningTriggersMappedSound`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift).
