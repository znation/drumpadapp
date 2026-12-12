<!-- Per-subsystem invariants: RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch (app layer) — part of the invariants index in docs/invariants.md -->

## RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch (Sources/DrumPadApp/RootView.swift, RootViewWording.swift, GrownUpsSheet.swift, GrownUpsSheetWording.swift, DrumPadApp.swift, AppStateLaunch.swift)

- The brief's child-safety contract — "a child mashing pads cannot break or
  permanently change anything" — is structural: all chrome (remap, master
  volume, recorded pads, restore pad sounds, connection help, controller
  activity, about) lives behind the ⚙️ `GrownUpsSheet`, and the
  sheet's three gated rows — start/stop remap, reset remap, and restore pad
  sounds — each require a ~0.6 s long-press (`remapLongPressSeconds`); a plain
  tap never starts, alters, or erases a binding or a recording (the restore
  row persists nothing, but discarding the session's recordings is
  destructive too). `RootView`'s grid shape comes from
  `PadLayout.columns`, not a fresh literal. The Connection section's
  read-only row is pure static wording through
  `GrownUpsSheet.controllerRow(name:)` — "Connected controller: ..." naming
  the endpoint the app sees, or "No controller connected" when nil
  (`appState.connectedControllerName` is the mirror it reads) —
  tap-free text, a pure read-out of the AppState mirror, same harmlessness
  class as reading About. The Connection section also carries the
  MIDI start-failure row: `GrownUpsSheet.midiStartFailedRow(midiStartFailed:)`
  renders the exact pinned wording directly after the controller row and
  above the Bluetooth blocker row (root cause first) only while
  `appState.midiStartFailed` is raised — the flag `MIDILink.onStartFailure`
  raises via `AppState.noteMIDIStartFailure(status:)` and clears on a successful
  foreground retry (see the MIDILink section in docs/invariants.md). Pinned by
  `testMIDIStartFailedRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift).
  The Remap row's title is likewise pure static
  wording through `GrownUpsSheet.remapRowTitle(learningPad:)`: "Start remap"
  while no pad is armed, "Stop learning" while one is. Both wordings are
  pinned by `GrownUpsSheetWordingTests.swift` (Tests/DrumPadAppTests/).
  No host-side SwiftUI test exists;
  the underlying state contracts are pinned by the AppState sections in
  docs/invariants-appstate.md (learn-mode consumption, `clearRemap`
  persistence, `restorePadSounds`, volume clamping) — the gate itself is
  verified on a device.
  VoiceOver operability: each gated row announces as a button
  (`.accessibilityAddTraits(.isButton)`) and its default accessibility
  action fires the row's own gated closure (`onLongPress`) — VoiceOver's
  double-tap needs no timed press — while rows that also carry a plain-tap
  action (the remap row) expose a second named rotor action
  `GrownUpsSheet.stopActionName` ("Stop") wired to that tap (disarming
  learning); the touch gate (long-press timing, optional tap, and the
  plain-tap-never-fires guarantee above) is unchanged. Pure view wiring,
  verified by reading `GrownUpsSheet.LongPressRow` (no host-side SwiftUI
  test exists); the action wording is pinned by
  `testStopActionNameWording` (Tests/DrumPadAppTests/
  GrownUpsSheetWordingTests.swift).
  Dismissing the grown-ups sheet also cancels an armed learn mode and an
  in-flight "Test all pads" sweep: `RootView`'s sheet carries its
  `onDismiss:` parameter wired to `appState.stopLearning()` and
  `appState.stopTestSweep()`, so closing the sheet by any path — swipe-down or
  the sheet's own dismiss — leaves `learningPad` nil: a strike after dismissal
  triggers normally, on-screen taps strike instead of re-arming, and
  `recordPress` proceeds;
  no half-configured state survives a sheet close. The completed-remap path
  is unaffected — a successful bind consumes `learningPad` inside
  `routedOutcome` before any dismissal, so `stopLearning()` on dismiss is a
  no-op then. The wiring is pure view wiring, verified by reading `RootView`
  (no host-side SwiftUI test exists); the state-level guarantee is pinned by
  `testStopLearningRestoresNormalTriggering`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift): after `stopLearning()`,
  `learningPad` reads nil and a later strike plays through the audio seam.
- The grown-ups sheet's Sounds section plays the kit back in order via a
  plain-tap "Test all pads" button (`GrownUpsSheet.testSweepRowTitle(isSweeping:)`
  titles it "Test all pads" / "Stop test"; the sweep is non-destructive, so
  it joins the plain-tap harmlessness class — no `LongPressRow` gate): the
  button calls `AppState.toggleTestSweep()`, which starts
  `AppState.runTestSweep()` — pads `PadLayout.padRange` (0–15) once each, in
  reading order, at `masterVolume` (the strike-equivalent gain: velocity 127
  → `PadMapper.gain` is 1.0) — each pad flashes as its sound plays, via
  `PadSession.flash(pad:)` (the soundless flash seam: no strike, so no
  recording suppression or trigger path), for visual feedback alongside
  the audio — no haptics — at
  `AppState.defaultTestSweepInterval` (0.3 s; tests inject a shorter
  interval through the `testSweepInterval` init parameter). A second
  `toggleTestSweep()` tap (the "Stop test" title) cancels the in-flight
  sweep instead of starting another, pinned by
  `testToggleTestSweepCancelsAnInFlightSweep`. The toggle is
  ignored while a record gesture is armed or pending — a held long-press
  below the 0.6 s threshold (`PadSession.pendingRecordPad`, delegating to
  `RecordingSession.pendingPad`) — so a
  sweep never bleeds into a child's recording — pinned by
  `testToggleTestSweepIsIgnoredWhileRecordingIsArmed` and
  `testToggleTestSweepIsIgnoredWhileLongPressIsPending`; the counterpart in the other
  direction: a record press ends an in-flight sweep through `stopTestSweep()`
  (`AppState.recordPress` calls it after the `learningPad` guard, before the
  press), pinned by `testRecordPressEndsAnInFlightSweep`;
  cancellation ends it between
  pads, and the sheet's dismissal cancels it through the `onDismiss:` wiring
  above. The `.background` scene transition ends an in-flight sweep through
  the same `stopTestSweep()` call — the `SweepStop` modifier in
  `DrumPadApp.swift` — so a suspended sweep cannot resume and play the
  remaining pads at foreground; the host-side `scenePhase` glue has no test
  path (read-verified, matching `RecordAbort`), and the handler's call is
  pinned by `testStopTestSweepEndsAnInFlightSweep`
  (Tests/DrumPadAppTests/AppStateTestSweepTests.swift). Pinned by
  `AppStateTestSweepTests.swift` (order/gain/flash/arm-guard/
  record-press-stop/cancellation/idle-stop/in-flight-stop) and `GrownUpsSheetWordingTests.swift`
  (Tests/DrumPadAppTests/).
- The main screen's top-bar status read-out is pure static wording: the
  combined status line comes from `RootView.statusText(connection:isMapped:observedCount:)`
  ("Connected"/"Disconnected" joined with " — " and "Ready" once mapped,
  "Listening for pads… N/16" during discovery where N is
  `AppState.autoMapObservedCount` and 16 is `PadLayout.padRange.count`) and
  the status dot's accessibility label from
  `RootView.connectionDotLabel(connection:)` ("Controller connected" /
  "Controller disconnected"). The degraded-launch note is likewise pure
  static wording through `RootView.degradedAudioNote(audioDegraded:)`:
  "Audio unavailable — pads are silent; retrying on the next foreground
  return" when `AppState.audioDegraded`, nil otherwise — the user's only
  signal that a broken audio stack is not a muted one. The main-screen
  Bluetooth-blocker note is likewise pure static wording through
  `RootView.bluetoothBlockerNote(connection:blocker:)`: for `.denied`, the
  exact line "Bluetooth is off for DrumPad. Turn it on in the Settings app
  (Settings → DrumPad)."; for `.poweredOff`, "Bluetooth is off on this iPad.
  Turn Bluetooth on."; nil while `connectionStatus == .connected` (a
  connected session is never second-guessed) or when no blocker is reported
  — the main-screen analogue of the sheet's blocker row, minus its
  "close and reopen this sheet" clause, so a grown-up learns why discovery
  is blocked without opening the ⚙️ sheet. Both status notes render
  independently as orange footnotes. Wording pinned across all combinations
  by
  `RootViewStatusTests.swift` (Tests/DrumPadAppTests/).
- A refused MIDI start is likewise named on the main screen:
  `RootView.midiStartFailedNote(midiStartFailed:)` renders the exact pinned
  wording "Could not start MIDI — no controller can connect; retrying on the
  next foreground return" when `AppState.midiStartFailed` is raised (raised
  by `MIDILink.onStartFailure`, cleared only by a successful
  `retryMIDILink()` on foreground return) and nothing when the flag is clear.
  The note sits in its own status-area slot beside the degraded-audio note —
  both render together when both facts hold. Wording pinned by
  `RootViewStatusTests.swift`.
- Each grid pad carries an accessibility label from
  `RootView.padAccessibilityLabel(pad:recorded:)` ("Pad 1"…"Pad 16", 1-based
  reading order matching the pad's visible number overlay; a pad holding a
  session recording reads "Pad N, recorded" — the recorded-state clause comes
  from `AppState.recordedPads`) plus the `.isButton`
  trait, so VoiceOver announces every pad by identity, role, and recording
  state; additive metadata only — strike, learn-retarget, record gestures,
  and flash are
  unchanged. Pinned by `testPadLabelMatchesVisibleNumberOverlay`
  (`RootViewStatusTests.swift`). The 1-based convention itself has a single
  definition — `PadDisplay.number(of:)` (`PadDisplay.swift`) — and no other
  `Sources/DrumPadApp/` source holds pad-display `+ 1` arithmetic outside
  comments, so a convention change lands on every surface at once: pinned by
  `PadDisplayTests.testNoPadDisplayArithmeticOutsideTheSingleDefinition`
  (source scan).
- A pad holding a session recording also carries a visible marker on the
  main-screen grid: for each index in `AppState.recordedPads`, `RootView`
  overlays a 10×10 pt `Color.white` filled circle with a 1 pt
  `Color.black.opacity(0.35)` stroke, inset 6 pt from the pad's
  trailing-top corner. Static — no animation attached, so Reduce Motion is
  unaffected — and purely additive: it overlays the unchanged `padFillColor`
  fill (colors never change when a pad is recorded) and never touches the
  centered number overlay, the recording countdown, the learn border, the
  flash fill, or any gesture. The VoiceOver label still carries the recorded
  state in parallel.
- Each grid pad also exposes a named VoiceOver rotor action whose wording
  follows the in-flight recording mirror: `RootView.padRecordActionName(recording:)`
  returns "Record" when `recordingPad == nil` and "Stop recording" while any
  recording is in flight. Activating it while idle arms the record gesture
  through `beginRecord(onPad:)` and its `RecordPromptGate` route (permission
  `.granted` presses the pad via `recordPress`; `.notDetermined` shows the
  pre-prompt whose Allow answer presses the same pad; `.denied` no-ops, and
  the existing `learningPad` guard refuses arming during remap learn);
  activating it while a recording is in flight ends the gesture through
  `recordRelease()` — the same call the touch drag's release makes — so the
  in-flight recording commits and the countdown mirror clears. The default
  double-tap (strike / learning retarget) and all touch gestures are
  unchanged; the named action is additive rotor metadata. Wording pinned by
  `testPadRecordActionNameFollowsRecordingState` (`RootViewStatusTests.swift`);
  the arm/stop contracts it calls are pinned by `AppStateRecordGestureTests` and
  `RecordPromptGateTests`.
- The struck-pad swell honors Reduce Motion: `RootView.flashSwell(reduceMotion:)`
  yields scale 1.05 / brightness 0.12 with motion allowed and 1.0 / 0.0 under
  `\.accessibilityReduceMotion`, and the 0.12 s ease-out animation is attached
  only when motion is allowed; the `padFillColor` accent flash while the pad is
  in `flashingPads` is identical in both modes (a color change is not motion).
  Pinned by `testFlashSwellHonorsReduceMotion` (`RootViewStatusTests.swift`).
- The Recordings section's read-only row (above "Restore pad sounds") lists the session's
  recorded pads via `GrownUpsSheet.recordedPadsRow(_:)`: 1-based numbers matching the grid's
  1…16 labels joined with ", " — "Recorded this session: 3, 7" for pads [2, 6] — or "No
  recordings yet — pads play their kit sounds." when none are recorded. Plain tap-free text,
  in-memory only, same harmlessness class as reading About: no gate. Recording changes no
  routing or playback behavior. Pinned by `testRecordedPadsRowWording` and
  `testRecordedPadsMirrorFollowsCommitsAndRestore`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift).
- The Recordings section's blocked-state row renders above the recorded-pads
  row only when microphone access is denied, via pure static wording through
  `GrownUpsSheet.recordingBlockedRow(permission:)`: for `.denied`, the exact
  line "Recording is off — DrumPad's microphone access is blocked. Allow
  Microphone for DrumPad in iOS Settings, then return to the app." — naming
  the only fix and deliberately promising no in-app re-prompt (iOS never
  re-prompts after a denial); `.granted` and `.notDetermined` return nil, so
  no row renders (the pre-prompt flow owns `.notDetermined`). Tap-free text,
  a live read of `appState.permissionStatus` at sheet render, no gesture —
  gesture behavior is untouched (a denied press stays refused). Pinned by
  `testRecordingBlockedRowOnlyForDeniedPermission`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift).
- The Recordings section's failed-recording row renders between the
  recorded-pads row and "Restore pad sounds" only while
  `appState.lastCaptureFailed` is true, via pure static wording through
  `GrownUpsSheet.captureFailedRow(captureFailed:)`: "The last recording
  didn't take — that pad still plays its original sound. Hold the pad again
  to try once more." when raised, nil otherwise. Plain tap-free text, a live
  read of the mirror at sheet render, no gesture — the flag's lifecycle is
  unchanged (a too-short discard never raises it, so a discard renders no
  row). Pinned by `testCaptureFailedRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift).
- The Remap section's shortfall read-out renders above "Start remap" only
  while the session is unmapped, via pure static wording through
  `GrownUpsSheet.remapShortfallRow(isMapped:observedCount:)`: "Detected N of
  PadLayout.padRange.count pads — strike every pad on the controller, or hold
  "Start remap" to bind pads manually." — pointing a grown-up at manual
  remap when auto-map has not seen every pad, and returning nil once mapped.
  Plain tap-free text: no gesture, nothing persisted, and it reads the
  existing `isMapped` / `autoMapObservedCount` AppState mirrors (no new
  AppState surface). Pinned by `testRemapShortfallRowOnlyWhileUnmapped`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift).
- The Remap section's stale-remap read-out renders directly above "Reset
  remap" only while `appState.remapLooksStale` is true (the session's
  derived flag mirrored in `sync()`), via pure static wording through
  `GrownUpsSheet.staleRemapRow(remapLooksStale:)`: "Strikes aren't sounding —
  the remap may not match the controller's current preset or bank. Hold
  \"Reset remap\" to rebuild it, then strike every pad once." — naming the
  recovery for the one silent-grid case the app can see (a manual remap that
  outlived a controller preset/bank switch); nil otherwise. Plain tap-free
  text: no gesture, nothing persisted. Pinned by
  `testStaleRemapRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift) and, for the
  mirror, `testAppStateMirrorsStaleRemapFlag`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift).
- The Remap section's corrupt-launch read-out renders above the shortfall
  row only for the whole session after `appState.remapBindingsRejectedAtLaunch`
  (the launch-time mirror of `PadSession.remapBindingsRejectedAtLaunch`, a
  `let` fixed at init), via pure static wording through
  `GrownUpsSheet.corruptRemapRow(rejectedAtLaunch:)`: "Your saved remap was
  corrupted and cleared — the pads are back on auto-map. Hold \"Start remap\"
  to bind pads manually." — naming the loss (manual bindings cleared after
  the saved bytes failed `RemapPersistence.decodeBindingData` validation) and
  the recovery; nil on a clean or never-remapped launch. A launch-time
  read-out of a fact that stays true: a later rebind does not un-corrupt the
  launch. Plain tap-free text: no gesture, nothing persisted.
  Pinned by `testCorruptRemapRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift) and, for the flag,
  `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift).
- The Connection section's Bluetooth blocker row renders below the
  controller row only while `appState.connectionStatus != .connected` and a
  definitive blocker exists, via pure static wording through
  `GrownUpsSheet.bluetoothBlockerRow(_:)`: for `.denied`, the exact line
  "Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings →
  DrumPad), then close and reopen this sheet."; for `.poweredOff`, "Bluetooth
  is off on this iPad. Turn Bluetooth on, then close and reopen this sheet.";
  nil otherwise — a connected session is never second-guessed, and
  `.notDetermined`/`.unknown` central states render no row (the seam reports
  nil, so a host that never reports a definitive negative degrades to today's
  behavior). The blocker comes from `AppState.bluetoothBlocker`, a live read
  of the injected `BluetoothStatusProvider` seam
  (Sources/DrumPadApp/BluetoothStatus.swift): `AllowedBluetoothStatusProvider`
  (the tests/previews default) always reports nil; `SystemBluetoothStatusProvider`
  maps `CBManager.authorization` `.denied`/`.restricted` → `.denied` and a
  lazily-created `CBCentralManager`'s `.poweredOff`/`.unsupported` state →
  `.poweredOff`. The same blocker also drives a main-screen status-area note
  via `RootView.bluetoothBlockerNote(connection:blocker:)` (pinned in the
  RootView section above), so the reason discovery is blocked is visible
  without opening the sheet. Plain tap-free text, same harmlessness class as the
  mic-denied row; CoreBluetooth adds no required-reason API, so no privacy
  manifest change. Pinned by `testBluetoothBlockerRowOnlyForDenialOrPowerOff`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift) and, for the
  pass-through, `testBluetoothBlockerPassesThroughProvider` /
  `testDefaultBluetoothProviderReportsNoBlocker`
  (Tests/DrumPadAppTests/AppStateBluetoothTests.swift).
- Dual-transport echo guard: the SMC-PAD exposes Bluetooth and USB-C
  endpoints at once, so one physical strike arrives over both. A note-on
  (velocity > 0, valid note) whose note number's last accepted note-on came
  from a **different** endpoint id strictly later than that note-on within
  `DualTransportEchoGuard.windowSeconds` (0.05 s, pinned constant, injected-clock
  timing; the strictly-later condition keeps same-instant cross-endpoint
  events — fake-clock fixtures and genuine simultaneous sources — routable)
  is dropped before routing
  or learn-mode handling — no playback, no flash, no bind — but still lands
  in `midiLog` and the diagnostics mirror with `pad: nil`, keeping the
  every-decoded-event-mirrored guarantee. Every accepted note-on records
  `(endpoint.id, now())` per note in the guard's own per-note map
  (`DualTransportEchoGuard`, bounded ≤128
  entries); velocity-0 releases and the `feed`-based single "simulated"
  endpoint never consult the guard. Single-transport sessions are unchanged:
  the different-endpoint condition never holds. Pinned by
  Tests/DrumPadAppTests/AppStateEchoGuardTests.swift (echo dropped and logged
  with nil pad, same-endpoint re-hit still triggers, beyond-window
different-endpoint strike triggers and becomes the new record, velocity-0
  releases ignore the guard, learn-mode echo cannot trigger, feed behavior
  unchanged).
- The "Controller activity" section is a read-only, grown-ups-only monitor of
  every decoded MIDI event: `AppState.routeStrike` appends one
  `MIDIActivityEntry` (endpoint name, note, velocity, and the pad the event
  routed to — nil for discovery feeds, unmapped notes, velocity-0 releases,
  and learn-mode-consumed strikes) to an in-memory `MIDIActivityLog` capped
  at `capacity = 32`, newest-first, evicting the oldest; `sync()` mirrors it
  into `@Published midiActivity`, and `clearMIDIActivity()` empties it (its
  "Clear" row is a plain tap — the log persists nothing and vanishes on
  relaunch). Recording changes no routing or playback outcome. Each row renders
  through `GrownUpsSheet.activityRow(_:)`: "Note N · vel V · pad P" with the
  pad **1-based** — matching the grid's 1…16 labels and the Recordings row, so
  a grown-up reads the monitor against the grid — or "· unmapped" when the
  event routed to no pad. Pinned by
  Tests/DrumPadAppTests/MIDIActivityLogTests.swift (recorded fields and pad,
  nil-pad discovery/unmapped/release/learn-consumed entries, cap eviction,
  clear, unchanged routing outcomes, and the monitor row wording pinned by
  `testActivityRowWordingUsesOneBasedPadNumbers` — "Note 60 · vel 100
  · pad 6" for a pad-5 entry (1-based, matching the grid labels), "Note 24 ·
  vel 127 · unmapped" for a nil pad), including the updated
  `testSyncOnlyPublishesWhenMirroredStateChanges` in AppStateTests.swift,
  which now expects exactly one notification per event — the activity-log
  mirror.
- Every decoded MIDI event, every endpoint appearance/removal, and every
  refused MIDI startup (`AppState.noteMIDIStartFailure(status:)`, carrying
  the refused call's OSStatus) mirrors to os_log (subsystem
  `com.drumpad.DrumPadApp`, category `MIDI`; events `.debug`, endpoint
  changes `.info`, refused startups `.error`) through the injected
  `MIDIDiagnostics` seam (`Sources/DrumPadApp/MIDIDiagnostics.swift`,
  `SilentMIDIDiagnostics` default, `OSLogMIDIDiagnostics` from `launch`),
  while the sheet's Controller activity monitor stays capped, newest-first,
  and in-memory. Pinned by
  Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift (event mirror fields,
  endpoint lifecycle calls, event-after-disappearance, refused-startup
  status mirror with the start-failed flag, default silence, and
  the `OSLogMIDIDiagnostics` backend completing every seam call). The
  backend's log output itself is not observable to unit tests; the pin is
  that its availability-guarded bodies run without trapping.
- `DrumPadApp.swift` + `AppStateLaunch.swift` are launch wiring: `AppStateLaunch` builds the state once
  through the async `AppState.launch` (the audio-session activation awaits the
  system), captures a construction failure as a renderable error value (never
  traps) — `result` is nil while the launch is in flight, which the window
  renders as a brief `ProgressView` — and on success attaches audio, MIDILink,
  ScreenAwake, and a 0.1 s ticker that drives
  `tickFlashExpiry()`/`tickRecordGesture()`. `settled()` suspends until the
  launch settles so tests can await it. The failure capture is pinned by
  `testLaunchCapturesOutOfRangeSampleRateAsFailure` and
  `testLaunchCapturesInvalidKitAsFailure` (Tests/DrumPadAppTests/AppStateLaunchTests.swift);
  the ticker by `testLaunchDrivesFlashExpiryWithoutManualTick`.
- A record gesture never outlives the foreground: `DrumPadApp`'s
  `RecordAbort` modifier, attached once with `phase: .background` and once
  with `phase: .active`, calls `AppState.abortRecordGesture()` on its
  phase — when the scene goes to
  `.background`, and again when the scene returns to `.active` — the
  `.background` transition can be missed (the app suspended or was
  reinstalled while a capture was armed), so the `.active` transition is the
  last moment the app controls before the child is back and ends any
  in-flight gesture there, unconditionally. `abortRecordGesture()` forwards
  to `RecordingGesture.abort()`
  — an armed capture is disarmed and stopped with its buffer discarded (never
  committed as an override, and the backend's capture-file defer deletes it),
  a pending long-press candidate is cleared, the `recordingPad` mirror and
  `recordingSecondsRemaining` clear, and the session is left idle (a later
  tick does not resurrect the countdown, and a fresh long-press arms
  normally). Only `.background` and `.active` abort; `.inactive` changes
  nothing, so a control-center pull must not kill a recording, and the
  common `.active` transition with no gesture in flight is the pinned idle
  no-op. When the abort discards a real armed capture it also announces
  `recordAborted` through the accessibility seam (see the VoiceOver
  announcement seam bullet); idle and pending-candidate aborts stay
  silent. The scenePhase glue
  itself stays untested host-side, like the other SwiftUI chrome; its
  guarantee is pinned at the `abortRecordGesture()` level by
  `testAbortDiscardsArmedCaptureWithoutCommitting`,
  `testAbortClearsPendingCandidateWithoutPoisoningTheSession`,
  `testAbortOnIdleSessionIsANoOp`, and
  `testForegroundReentryAbortAfterAbortedGestureIsSafeAndFreshGestureCommits`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift). An audio interruption
  (Siri, a call, an alarm) ends the gesture through the same path: the
  began-interruption handler `AppState.launch` sets on the system recovery
  (weak state capture) calls `abortRecordGesture()`, pinned at the gesture
  level by
  `testInterruptionAbortDiscardsArmedCaptureAndFreshGestureCommits` and, for
  the wiring itself, by `testStartEngineWiresInterruptionBeganHookToAbortRecordGesture`.
- A controller disconnect that drops the session to `.disconnected` ends an
  in-flight record gesture through the same discard path: the pad's release
  note never arrives on the severed Bluetooth link, so the 8 s auto-cap would
  otherwise commit whatever the mic captured in the last seconds as the pad's
  new sound. `AppState.midiEndpointDisappeared(id:)` spawns
  `abortRecordGesture()` (as an awaitable task) exactly when the session's
  `connectionStatus == .disconnected` and `recordingPad != nil`; a loss with
  another endpoint remaining (status stays `.connected`) and a disconnect
  with no gesture armed change nothing. Pinned by
  `testDisconnectAbortDiscardsArmedCaptureAndFreshGestureCommits`,
  `testDisconnectWithNoGestureArmsChangesNothing`, and
  `testEndpointLossWithAnotherEndpointKeepsArmedGestureRunning`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift).
- The user-facing privacy and hardware promises are pure statics on the
  views so a quiet copy edit cannot weaken them: `RootView.micPromptTitle`
  and `RootView.micPromptMessage` (the mic pre-prompt alert, which must keep
  "Nothing is saved or shared."), `HowToConnectView.helpTitle` and its three
  step lines (pair "from inside DrumPad — never pair it in iOS Settings" —
  the Settings recovery step, and the USB-C "works with no setup" fallback; the
  GrownUpsSheet help button and the main screen's while-disconnected connect-help
  button both read `HowToConnectView.helpTitle`; the button's visibility rule —
  offered exactly while disconnected, absent once connected — is the pure static
  `RootView.showsConnectionHelp(connection:)`), and
  `GrownUpsSheet.emptyActivityRow` / `GrownUpsSheet.memoryOnlyLine` (the
  in-memory read-out — recordings "vanish when the app restarts"). The
  "Allow"/"Don't Allow" buttons stay inline (system chrome, not a promise).
  Pinned by `PrivacyPromiseWordingTests.swift`
  (Tests/DrumPadAppTests/) and, for the visibility rule,
  `RootViewStatusTests.testConnectionHelpShowsOnlyWhileDisconnected`.
- The shipping manifests (`DrumPad/Info.plist`, `DrumPad/PrivacyInfo.xcprivacy`)
  are read at test time: the promises — "Data Not Collected", the tiny named
  permission surface (microphone for recording, Bluetooth for BLE MIDI pad
  discovery — the user approved widening "Microphone is the only permission"
  on 2026-12-11, QUESTIONS.md), all-orientations support, and the
  export-compliance declaration (`ITSAppUsesNonExemptEncryption` = false: no
  encryption anywhere in the app) — are pinned so drift fails `swift test`
  instead of surfacing at App Store review.
  Pinned by `ShippingManifestTests` (Tests/DrumPadAppTests).
- The required-reason promise is enforced over the sources, not just the manifest:
  every required-reason API marker used under `Sources/DrumPadApp` and
  `Sources/DrumPadCore` (UserDefaults, `systemUptime`, file-timestamp keys,
  disk-space keys) must have its category declared in `PrivacyInfo.xcprivacy`.
  The scan logic is a pure violation helper, so synthetic drift is unit-tested
  without editing sources. Pinned by
  `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest` and
  the two `*MarkerReportsViolation` helper tests.
- The architecture tree in PLAN.md §6 is pinned to the `Sources/` listing:
  every `.swift` file under `Sources/DrumPadCore` and `Sources/DrumPadApp`
  appears in the tree block, and every `.swift` filename the tree lists exists
  on disk — a file added, renamed, or removed without updating the tree fails
  `swift test`, naming the missing and extra filenames. The comparison is a
  pure drift helper over synthetic tree text, so drift cases are unit-tested
  without editing PLAN.md or `Sources/`. Pinned by `PlanTreeSyncTests`
  (Tests/DrumPadAppTests).
- The import surface of `Sources/` (both targets) is pinned to a fixed
  allowlist — the Apple system frameworks and in-repo `DrumPadCore` quoted in
  `docs/licenses.md` §3: no module outside the allowlist is imported anywhere
  under `Sources/`, and every allowlisted module is still imported. Pinned by
  `SourceImportManifestTests` (Tests/DrumPadAppTests).
- Both production targets (`DrumPadCore`, `DrumPadApp`) compile the declared
  check — plain `swift build` — with `-strict-concurrency=complete` pinned in
  `Package.swift`, and build warning-free under it: `KitAssignment` is
  `Sendable` (clearing the `defaultKit` static-let warning), and
  `MIDILinkBackend.makeLive()` replaces the `live` static constant with a
  per-call factory (the closure members are not `Sendable`, and a factory has
  no shared state to protect). Pinned by `PackageSettingsTests`
  (Tests/DrumPadAppTests), the compile-time `KitAssignment` Sendable pin in
  `KitAssignmentTests` (Tests/DrumPadCoreTests), and the build itself.
- Both test targets build with Swift-6 strict concurrency
  (`-strict-concurrency=complete`, pinned in `Package.swift`'s per-target
  `swiftSettings`), so test-side concurrency drift — nonisolated calls into
  `@MainActor` code, optional interpolation, global mutable state — fails the
  build instead of hiding behind a plain build. Pinned by
  `StrictConcurrencyManifestTests` (Tests/DrumPadAppTests).
- CI runs the declared check, then the suite, then the headless Xcode
  project build — `swift build`, `swift test`, then the
  `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad` build documented in
  docs/ios-app.md (with `CODE_SIGNING_ALLOWED=NO`), in that order — on a macOS
  runner (`.github/workflows/ci.yml`) on every push to `main` and every pull
  request, so a red build, failing test, or broken Xcode project shows up on
  GitHub instead of only locally. Pinned by `CIWorkflowTests`
  (Tests/DrumPadAppTests).
- The Xcode project's shipping-critical wiring is pinned as text: the app
  target consumes the pinned `DrumPad/Info.plist` (`INFOPLIST_FILE` +
  `GENERATE_INFOPLIST_FILE = NO`), stays iPad-only
  (`TARGETED_DEVICE_FAMILY = 2`), keeps the iPadOS 17.0 deployment floor
  (which the sources' unguarded iOS-17 APIs rely on), consumes
  `Sources/DrumPadApp` through a `PBXFileSystemSynchronizedRootGroup`, and the
  shared scheme CI builds names the `DrumPad` target — so an Xcode-side edit
  that drifts any of these fails `swift test` instead of silently changing
  what ships. Signing choices (`PRODUCT_BUNDLE_IDENTIFIER`,
  `DEVELOPMENT_TEAM`, version keys) are deliberately not pinned. Pinned by
  `XcodeProjectWiringTests` (Tests/DrumPadAppTests).
- The zero-baggage shipping guarantees are pinned as text: `Package.swift`
  declares no external package dependency (the brief's "No third-party audio
  SDKs" line), and no audio-extension file (wav/aif/aiff/mp3/m4a/flac/ogg/aac)
  appears under `Sources/`, `DrumPad/`, or `Tools/` — kit sounds are
  synthesized at runtime, never stored. Both comparisons are pure helpers,
  unit-tested over synthetic input. An accepted dependency or sound must first
  be recorded in `docs/licenses.md` (§4, §1). Pinned by
  `LicenseBaggageTests` (Tests/DrumPadAppTests).

