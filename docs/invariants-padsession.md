<!-- Per-subsystem invariants: PadSession (event-routing core, record integration, endpoint lifecycle, remap persistence) — part of the invariants index in docs/invariants.md -->

## PadSession (event-routing core)

- `PadSession(sampleRate:kitAssignment:now:savedBindings:)` validates its inputs before
  constructing anything: a kit mapping with a key outside 0–15 throws
  `KitAssignmentError.padOutOfRange`, fewer than 16 entries throws
  `KitAssignmentError.incomplete(count:)`, and a sample rate that is not finite or
  outside `VoicePool.minSampleRate`…`maxSampleRate` throws
  `VoicePoolError.sampleRateOutOfRange`. A failed init never leaves a constructed
  session behind. A valid rate plus a complete 0–15 mapping behaves exactly as before.
  Pinned by: `testInvalidSampleRateThrows`, `testZeroSampleRateThrowsPoolSampleRateError`,
  `testSampleRateAbovePoolMaximumThrows`, `testKitMappingWithPadIndex16ThrowsPadOutOfRange`,
  `testKitMappingWithFifteenEntriesThrowsIncomplete` (Tests/DrumPadCoreTests/PadSessionVoiceTests.swift).

- The session only triggers a pad after the mapper is fully mapped (all 16 distinct notes seen).
  The event that completes mapping returns `nil`; only subsequent events route.
  Only struck notes (velocity > 0) count toward discovery: the note collector
  ignores velocity-0 releases, so a garbage/CC stream of releases can never
  occupy a distinct-note slot, complete the auto-map, or push an endpoint
  across PortSelector's 16-distinct-note qualification. Pinned by:
  `testZeroConfigFlow`, `testReleaseOnlyStreamDoesNotCompleteMapping`
  (Tests/DrumPadCoreTests/PadSessionStrikeTests.swift) and
  `storeIgnoresReleasesTowardQualificationCount`,
  `collectorIgnoresVelocityZeroReleases`,
  `releaseOnlyStreamCreatesEmptyCollectorThatNeverQualifies`
  (Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift).
  An all-release stream does create the endpoint's collector —
  `EndpointNoteStore.observe` creates it on the first event of any kind — but
  the collector's velocity-0 guard keeps its note set empty, so the stream can
  never complete the auto-map or cross PortSelector's 16-distinct-note
  qualification; the mapper's own velocity-0 guard
  (`testReleaseEventsDoNotCountTowardAutoMap`) is a second line of defense.

- The MIDI note-number boundary itself has one definition: `MIDINote.range`
  (0...127) and `MIDINote.isValid` in Sources/DrumPadCore/MIDINote.swift — the note-index
  analogue of `PadLayout.padRange`. Every note-range guard in the core routes through
  `MIDINote.isValid`, keeping each site's own throw/nil/ignore contract. Pinned by:
  `testRangeHoldsEveryMIDINoteNumber`, `testIsValidAcceptsBoundaryNotes`,
  `testIsValidRejectsOutOfRangeNotes`, `testEveryRangeValueIsValid`
  (Tests/DrumPadCoreTests/MIDINoteTests.swift).

- The MIDI velocity boundary itself has one definition: `MIDIVelocity.range`
  (0...127) in Sources/DrumPadCore/MIDIVelocity.swift — the velocity analogue of `MIDINote.range`.
  `PadMapper.gain(for:)`'s clamp bounds and formula top derive from it, and the app layer's
  `RootView.tapStrikeVelocity` is its upper bound — no fresh literals at either site. Pinned by:
  `testRangeHoldsEveryMIDIVelocity`, `testGainClampBoundsComeFromTheRange`
  (Tests/DrumPadCoreTests/MIDIVelocityTests.swift).

- Notes outside the MIDI note range 0–127 are rejected at the core's event boundary:
  `NoteCollector.observe` never records them (they can never become a mapping, and
  recording them would only inflate the distinct-note count that qualifies an endpoint
  for port selection), `PadMapper.observe` never collects them toward the 16 auto-map
  slots, and `MIDIFilter.isPadNote` never lets them trigger even if one
  somehow reached a mapped-note set.
  Pinned by: `collectorIgnoresNotesOutsideMIDIRange`,
  `storeIgnoresOutOfRangeNotesTowardQualification`
  (Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift),
  `testObservationsOutsideMIDIRangeAreIgnoredForMapping`,
  `testBoundaryNotesZeroAnd127AreValidStrikes` (Tests/DrumPadCoreTests/PadMapperTests.swift),
  `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue`,
  `testDiscoveryIgnoresOutOfRangeStrikesTowardMapping` (Tests/DrumPadCoreTests/PadSessionStrikeTests.swift), and
  `testIsPadNoteRejectsNotesOutsideMIDIRange` (Tests/DrumPadCoreTests/PortSelectionTests.swift).

- Events from non-selected endpoints never trigger. Qualification is the pad-range
  rule (PLAN.md §7: "prefer the port that emits pad notes"): a connection qualifies
  iff its note set holds ≥16 distinct notes inside the pad-note range derived from
  the connections — anchored at the lowest note that starts a fully populated
  16-note window (16 consecutive notes) in the first connection (first-seen order)
  holding one, spanning that note through note+15. The anchor is a populated
  window's start, not the set's absolute minimum: a stray note below the preset
  must not shift the window off the pads the controller emits. A mixed
  pad-plus-extra set still qualifies (the in-range count, not an all-notes-in-range
  test); a connection whose notes all lie outside the range never qualifies. In
  merged-fallback mode (no connection holds 16 consecutive notes, or none holds 16
  inside the derived range), events from all endpoints route. Each post-map strike
  gates against the freshly computed selection's note set (no cached gate), so the
  gate always reflects the current selection. All qualifiers are kept —
  keep-all-qualifiers is unchanged: sole-qualifier eviction never existed in
  DrumPadCore, and the expectation to evict an older qualified endpoint was
  retired by the user's 2026-12-09 answer in QUESTIONS.md — keeping all
  qualifiers is the contract, not a gap.
  Pinned by: `testMultiPortOnlySelectedTrigger`, `testMergedFallbackMultiPort`,
  `testEndpointCrossingQualificationAfterMappingJoinsGate`,
  `testEndpointWithOutOfRangeNotesNeverQualifies`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift), and
  `testSelectPrefersPadRangePortOverOutOfRangeJunkPort`,
  `testMixedPadPlusExtraSetStillQualifiesAndJunkPortIsExcluded`,
  `testScatteredAnchorThatDoesNotFillRangeFallsBackToAll`,
  `testPadNoteRangeIgnoresStrayNoteBelowThePadSet`,
  `testStrayLowNoteDoesNotCostThePadPortItsPreference`
  (Tests/DrumPadCoreTests/PortSelectionTests.swift).

- The strike gate is built from live endpoints' notes only: when an endpoint's
  disappearance is reported (`PadSession.endpointDisappeared(id:)`), its
  collector goes dormant — excluded from the gate while still accumulating
  notes — so its strikes return nil until `endpointAppeared(_:)` re-arms it,
  and its stored notes never make a vanished controller's pads sound. A
  reappearance re-arms without re-discovery: the mapping never drops and the
  endpoint's stored notes rejoin the gate. Dormant collectors are kept in the
  store (bounded by distinct endpoint ids ever observed) so the re-arm needs
  no re-discovery; `EndpointNoteStore.connections()` still returns the full
  history for mapper feeding.
  Pinned by: `testStrikeFromDisappearedEndpointReturnsNil`,
  `testReappearedEndpointReArmsTriggeringWithoutRediscovery`
  (Tests/DrumPadCoreTests/PadSessionStrikeTests.swift), and
  `testDisappearedEndpointStopsTriggeringUntilItReappears`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

- Velocity-0 releases are dropped before port selection runs: a release never
  routes, even from an endpoint that is not currently selected and even for a
  note that is not a pad note in the selection's note set — ordinary note-ups
  do no selection work and can never trigger a pad.
  Pinned by: `testReleaseOfMappedNoteFromNonSelectedEndpointReturnsNil`
  (Tests/DrumPadCoreTests/PadSessionFlashTests.swift).

- Bank-switch recovery is evidence-based: a trigger failure on a note that
  passed the gate (the mapper holds no binding) accumulates that note as
  evidence for the endpoint; 16 distinct unmapped in-range notes from one
  endpoint (`PadMapper.padCount`) re-map the session from those notes —
  ascending to pads 0–15 — with no relaunch and no grown-up action, while the
  triggering strike stays silent. Fewer than 16 never change a mapped session
  (stray notes and a second controller's discovery cannot wipe a working map),
  and a session holding manual bindings never re-maps:
  a grown-up's remap survives a bank switch and recovers via "Reset remap".
  `isMapped` never goes false during evidence accumulation or after the
  re-map, so the status line stays "Ready".
  Pinned by: `testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch`,
  `testStrayUnmappedStrikesFromTwoEndpointsNeverRemap`,
  `testManualBindingsBlockBankSwitchRemap`
  (Tests/DrumPadCoreTests/PadSessionRemapTests.swift).

- Stale-remap read-out: while the mapper holds manual bindings, failed
  strikes accumulate per-endpoint `staleRemapEvidence` instead of
  bank-switch evidence; once one endpoint's set holds
  `PadMapper.padCount` (16) distinct notes, `remapLooksStale` reads true —
  derived state, never a latch, and the manual bindings are never touched
  (the no-re-map guarantee above stands). A successful trigger of a bound
  note clears that endpoint's stale evidence (10 + sound + 6 distinct stays
  false), and `clearRemap()` clears it wholesale. Pinned by:
  `testSixteenUnmappedStrikesRaiseStaleFlagKeepingManualBindings`,
  `testFifteenUnmappedStrikesLeaveStaleFlagDown`,
  `testSuccessfulTriggerClearsStaleEvidence`,
  `testClearRemapClearsStaleFlag`
  (Tests/DrumPadCoreTests/PadSessionRemapTests.swift).

- `VoicePool.voice(forPad:)` accepts every index in 0–15: pad 15 (the range's last valid index)
  returns its override or kit voice, and 16 returns nil — the missing-voice and out-of-range
  guards are pinned on both sides of the boundary.
  Pinned by: `testVoiceForBoundaryPad15WithOverride`, `testVoiceForUnassignedPadReturnsNil`,
  `testVoiceForOutOfRangePadReturnsNil` (Tests/DrumPadCoreTests/VoicePoolTests.swift).

- `VoicePool.hasOverride(pad:)` returns false for indices outside 0–15 and true only when a
  session override is set; `clearOverrides()` resets all.
  Pinned by: `testHasOverrideAccessor` (Tests/DrumPadCoreTests/PadSessionVoiceTests.swift).

- `PadSession.isFlashing(pad:)` returns true only while that pad's flash has not expired;
  an index outside 0–15 is never flashing — the query is false before, during, and after any
  flash, because the grid only ever holds real pads.
  Pinned by: `testIsFlashingWithOutOfRangePadIsAlwaysFalse`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- `masterVolume` starts at `1.0` and multiplies every strike's outcome gain exactly once, at the
  session outcome; `setMasterVolume` accepts only `PadSession.volumeRange` (`0.0...1.0` — the
  single definition the app's slider and clamps derive from; NaN included as out of range) and
  throws `PadSessionVolumeError.outOfRange` without changing the current value. A strike at volume
  0 still flashes its pad and returns an outcome with `gain == 0.0`; unmapped-note events and
  velocity-0 releases return nil and never touch the volume.
  Pinned by: `testMasterVolumeDefaultsToOneAndChangesNothing`, `testSetMasterVolumeScalesStrikeGain`,
  `testMasterVolumeZeroStillFlashesAndReturnsOutcome`,
  `testSetMasterVolumeOutOfRangeThrowsAndKeepsPreviousValue`,
  `testVolumeRangeIsTheSingleVolumeBoundaryDefinition`,
  `testMasterVolumeSurvivesUnmappedNoteAndRelease`
  (Tests/DrumPadCoreTests/PadSessionVolumeTests.swift).
- At the app level, master-volume persistence is an injectable seam like `RemapStore`:
  `VolumeStore` (`load`/`save`), the real `UserDefaultsVolumeStore` (suite `"drumpadapp"`,
  key `"masterVolume"`, storing the `Double` directly), and `NoVolumeStore` (nil load,
  no-op save) as the tests/previews default. `AppState.init` loads a stored value, clamps it
  into `0.0...1.0` (NaN restores the `1.0` default), and applies it before the published
  mirror is first set; `setMasterVolume` persists the clamped value once per call. With no
  stored value (or `NoVolumeStore`) the app comes up at `1.0`; a stored `0.0` (deliberate
  mute) restores as `0.0` — `load()` returns nil only when nothing was ever stored.
  `launch` uses the real store. `UserDefaultsVolumeStore.load` reads with `object(forKey:)` and an
  `NSNumber` cast, never `double(forKey:)`: the latter answers `0.0` for a missing key (and for a
  stored non-number), which would read as a deliberate mute — a fresh install or corrupt storage
  would come up silent instead of degrading to the `1.0` default. The `NSNumber` cast also
  accepts a whole number stored as `Int`.
  Pinned by `testStoredVolumeRestoresAndScalesStrikeGain`, `testSetMasterVolumePersistsAndRelaunchRestores`,
  `testSetMasterVolumePersistsTheClampedValue`, `testOutOfRangeStoredVolumeClampsAndDefaultApplies`, `testStoredZeroMuteSurvivesRelaunch`,
  `testNoVolumeStorePersistsNothing`, `testUserDefaultsBackendDistinguishesMissingFromZero`,
  `testRealStoreLoadsNilForMissingKey`, `testRealStoreRoundTripsValues`,
  `testRealStoreLoadsNilForCorruptValue`, `testRealStoreLoadsWholeNumberStoredAsInt`, and
  `testAppStateWithRealEmptyStoreStartsAudible`
  (Tests/DrumPadAppTests/AppStateVolumeTests.swift).
- At the app level, haptics is gated by a persisted grown-up preference: `AppState.hapticsEnabled`
  initializes from `HapticsStore.load() ?? true` (a fresh install and stored garbage both come up
  haptics on — haptics-on-trigger is the brief's core experience), `setHapticsEnabled` assigns the
  flag and persists the choice, and `playStrike` fires `haptics.trigger()` only while the flag is
  on — inside the nil-outcome guard, so silent strikes stay silent either way. Strike audio is
  never gated. The grown-ups sheet's Sounds section carries a plain-tap `Toggle` (no long-press
  gate, the same harmlessness class as the test-sweep button) bound through `setHapticsEnabled`;
  its label is pinned as `GrownUpsSheet.hapticsToggleTitle`. The test sweep is unaffected: it
  plays sound directly through `audio.play` and never routes through `playStrike`.
  Pinned by `testStrikeFiresHapticsWhenEnabled`, `testStrikeStillPlaysButStaysSilentWhenDisabled`,
  `testNilOutcomeStaysSilentEvenWithHapticsEnabled`, `testNilLoadLeavesHapticsEnabled`,
  `testStoreReturningFalseStartsHapticsDisabled`, `testSetHapticsEnabledPersistsThroughTheStore`,
  `testPreferenceRoundTripsAcrossStates`, `testUserDefaultsBackendNilForMissingAndGarbageAndRoundTrips`
  (Tests/DrumPadAppTests/AppStateHapticsTests.swift), `testHapticsToggleTitleIsPinned`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift), and the unchanged
  `testStrikePlaysFlashesAndFiresHapticsWithoutDiscovery`
  (Tests/DrumPadAppTests/AppStateStrikeTests.swift).

## PadSession record integration

- While `RecordingSession.state == .recording(pad:)`, strikes of the recording pad are
  suppressed: `handle` returns nil (no flash, no voice outcome). Strikes of other pads route
  normally. After `commitRecording`, the pad plays its override (`voiceIsOverride == true`);
  after an auto-cap stop or a failed commit, the pad still plays its kit voice.
  Pinned by: `testRecordGestureArmsAndSuppressesRecordingPadStrikes`,
  `testCommitRecordingMakesPadPlayOverride`, `testAutoCapStopsRecordingAndPadPlaysKitVoice`,
  `testCommitRecordingWithInvalidBufferThrowsAndKeepsKitVoice`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- `commitRecording(_:forPad:)` ends the gesture regardless of the pad it names, and the override
  lands on the pad the commit named — not the pad that was recording. A commit naming a different
  pad leaves the recording pad on its kit voice and gives the named pad its override.
  Pinned by: `testCommitForDifferentPadEndsGestureAndOverridesNamedPad`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- `applyRecordingOverride(_:forPad:)` installs the override through the pool's validation WITHOUT
  touching gesture state, and `recordingPad` reports the pad currently recording (nil otherwise).
  The app layer commits a finished gesture's buffer through `applyRecordingOverride`, so a late
  commit — whose release awaited the mic's finalization while the user armed a NEW recording on
  another pad — cannot end the newer recording, and the `recordingPad` mirror is republished after
  the await instead of being left stale. A REJECTED commit (quiet, over-length, or non-finite)
  raises `AppState.lastCaptureFailed` — the grown-ups sheet's pinned capture-failed row then
  reports the lost recording — while a later successful commit clears the stale flag. Pinned by:
  `testLateCommitAfterNewRecordStartDoesNotEndTheNewRecording`
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift),
  `testQuietCaptureBufferEndsGestureWithoutCommitAndReports`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`,
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift), and at the core by
  `testRecordingPadReportsTheArmedPadAndNilWhenIdle`,
  `testApplyRecordingOverrideDuringRecordingInstallsOverrideWithoutEndingGesture`,
  `testApplyRecordingOverrideWithInvalidBufferThrowsAndKeepsGestureAlive`, and
  `testApplyRecordingOverrideWithOutOfRangePadThrowsAndChangesNothing`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- `resetOverrides()` clears all voice-pool overrides, restoring every pad to its kit default.
  Recording state, mapping, master volume, and flash state are untouched. A reset on a session
  with no overrides is a no-op: subsequent strikes return identical outcomes.
  Pinned by: `testResetOverridesRestoresKitDefault`, `testResetOverridesOnCleanSessionIsNoOp`,
  `testResetOverridesLeavesUnrelatedStateIntact`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- `recordedPads()` returns the pads holding a voice-pool override, ascending — the read-only
  answer to "which pads did this session record?" (an override swaps the buffer, not the
  `KitSound`, so colors never reveal it). Empty on a fresh session and after `resetOverrides()`;
  nothing is persisted. `AppState` mirrors it into `@Published recordedPads` via `sync()`, whose
  mirror the record gesture's `onOverrideCommit` callback refreshes so the grown-ups-sheet row
  updates at commit time, not at the next strike. Pinned by:
  `testRecordedPadsListsOverridePadsAscending`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift) and
  `testRecordedPadsMirrorFollowsCommitsAndRestore`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift).

- A successful commit (manual release, auto-cap, or late commit) auditions the committed pad
  once by calling `PadAudio.play(pad:gain:)` with the session master volume after `replace`
  swaps the buffer, so the record gesture ends with audible confirmation.  The audition is
  silent in tests and previews (`SilentAudio.play` is a no-op).  Pinned by:
  `testCommitAuditionsTheRecordedSoundOnceAtMasterVolume`
  (Tests/DrumPadAppTests/AppStateRecordStateTests.swift).

## PadSession endpoint lifecycle

- A fresh session reports `connectionStatus == .disconnected`; the first
  `endpointAppeared` returns `true` (status flipped to `.connected`), a second
  endpoint returns `false`, and `endpointDisappeared(id:)` returns `false` while
  one endpoint remains and `true` for the last removal (status `.disconnected` again).
  Pinned by: `testConnectionStatusFlipsOnEndpointLifecycle`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

- `endpointDisappeared(id:)` with an unknown id returns `false`, changes nothing,
  and a following strike still routes normally. Pinned by:
  `testUnknownEndpointDisappearanceIsNoOp` (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

- The flip to disconnected panics the grid: when the last registered endpoint
  disappears, `endpointDisappeared(id:)` returns `true` and every flash is
  cleared at once (`flashingPads` empty, expiries dropped) without waiting for
  `advance(to:)`. Removing a non-last endpoint leaves the flashes untouched,
  and a reconnect does not re-flash — the next strike flashes only its own pad.
  Pinned by: `testDisconnectPanicsGridImmediately`,
  `testNonLastEndpointDisappearanceDoesNotPanic`,
  `testReconnectDoesNotReFlashAfterPanic`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

- Discovery history survives a transient disconnect: after an endpoint
  disappears and re-appears, strikes of previously discovered notes still return
  outcomes whose pad/gain/note/`voiceIsOverride` match the same strike on a
  session that never disconnected. Pinned by:
  `testDiscoveryHistorySurvivesTransientDisconnect`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

- A vanished endpoint stops participating: `endpointDisappeared(id:)` marks
  the endpoint's collector dormant — kept in the note store, so its notes
  leave the port selection and repeated disconnect/reconnect cycles do not
  grow the store;
  the mapper's auto-map is untouched, so the endpoint's own reappearance and
  strikes resume normally. Pinned by:
  `testEndpointDisappearanceDropsItsCollectorFromSelection`,
  `testRepeatedEndpointCyclesKeepSelectionBounded`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift) and
  `removeDropsCollectorSoItsNotesLeaveSelection`,
  `removeOfUnknownIdIsNoOp`,
  `repeatedRemoveAfterReappearanceKeepsCollectorCountBounded`
  (Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift).

- `release(at:)` ends the in-flight record gesture: `.cancelled` for a pending
  long-press candidate (a later tick must not arm it), `.stopped(pad:, reason:
  .manual)` mid-recording at least `minimumRecordingDuration` (0.5 s) after
  arming, `.stopped(pad:, reason: .tooShort)` for an accidental micro-recording
  released too soon, and nil with no gesture; `isRecording` is false
  afterwards. Pinned by: `testReleaseCancelsPendingCandidateAndStopsRecording`
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

- After merged-fallback discovery (notes split across two endpoints, 16 distinct
  in union, neither qualifying alone), a strike of a discovery note routes
  before any lifecycle event; a non-last endpoint's disappearance does not
  disturb routing (the note store keeps its history and the other endpoint
  stays selected), and the last endpoint's disappearance panics the grid
  (flashes cleared) and switches its triggering off — a strike from it returns
  nil until the endpoint reappears and its stored notes re-arm the gate. Pinned by:
  `testDisappearedEndpointStopsTriggeringUntilItReappears`
  (Tests/DrumPadCoreTests/PadSessionEndpointTests.swift).

## PadSession remap persistence

- `remap(note:toPad:)` delegates to `PadMapper.remap`, propagating `RemapError` unchanged.
  `savedBindings()` returns the exact JSON bytes of the manual bindings for UserDefaults storage.
  `restoreSavedBindings(from:)` delegates to `PadMapper.restore(from:)`, returning false on
  malformed data. Pinned by: `testRemapRoutesStruckNoteToNewPad`,
  `testRemapRejectionsDoNotChangeBindings`, `testSavedBindingsRoundTripsEmptyWhenNeverRemapped`,
  `testRestoreSavedBindingsAppliesPersistedBindingsAndRejectsGarbage`
  (Tests/DrumPadCoreTests/PadSessionRemapTests.swift).

- A fresh session built with `savedBindings: Data` routes strikes according to the persisted
  bindings after auto-map completes. Garbage data behaves like `nil` (no remap applied) and is
  flagged via `PadSession.remapBindingsRejectedAtLaunch`; the app layer clears the corrupt bytes
  from the store at init (`AppState.remapBindingsRejectedAtLaunch` mirrors the flag). Pinned by:
  `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift),
  `testRelaunchRestoresRemapFromSavedBindings`,
  `testGarbageSavedBindingsBehavesLikeNil` (Tests/DrumPadCoreTests/PadSessionRemapTests.swift).

- `clearRemap()` resets the mapper to its freshly-constructed state (no bindings, no observed
  notes, `isMapped` false) and immediately re-feeds the collected note stream, so auto-map
  re-completes on the spot when the note store already holds ≥16 distinct notes — no new
  discovery needed. `savedBindings()` afterwards decodes to an empty dictionary, so a relaunch
  built from those bytes comes up on pure auto-map. Pinned by:
  `testClearRemapErasesBindingsAndRelaunchComesUpOnAutoMap`,
  `testClearRemapReCompletesAutoMapImmediatelyFromCollectedNotes`
  (Tests/DrumPadCoreTests/PadSessionRemapTests.swift).

