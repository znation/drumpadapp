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
  `.playAndRecord` + `.defaultToSpeaker` and activates the session through the
  system's asynchronous activate API on iOS 27+ (awaited with a continuation —
  the synchronous `setActive` warns and can block the main thread while audio
  hardware responds); below iOS 27 there is no asynchronous API, so the
  synchronous `setActive(true)` runs on a background queue via `performOffMain`
  and is awaited — the main thread never executes it, which is the call shape
  the system warning describes. The async seam is why `AppState.launch` is
  `async` end to end; the session-before-engine order is unchanged. Every other
  host gets the `NoAudioSessionConfig` no-op. `AppState.init` never touches the
  session (tests and previews stay silent). Manual iPad check: with the
  hardware mute switch set, striking a pad still produces sound, and a
  long-press recording plays back from its pad. `performOffMain` (any platform)
  is pinned by `AudioSessionConfigTests` (work runs off the main thread,
  result and error propagate); the iOS-27-and-below activation paths themselves
  need a real device/simulator launch to observe.
- The configuration await is bounded (`configureForPlayRecord(boundedBy:)`,
  reached from `startEngine` with `AppState.launch`'s `sessionConfigTimeout:`,
  default `AppState.defaultSessionConfigTimeout` = 10 s): the system's
  activation completion may never fire, and an unbounded await would leave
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

