# Invariants

Pinned guarantees per subsystem, with the tests that hold each one. Update this file in the same
commit when a merge changes a guarantee.

## Error descriptions (all six DrumPadCore error enums, plus the app-layer mic error)

- Every error enum (`PadSessionVolumeError`, `KitAssignmentError`, `VoicePoolError`,
  `PadGridError`, `SynthRenderError`, `PadMapper.RemapError`) conforms to `LocalizedError` so its
  `errorDescription` names the offending value and the accepted range. Range endpoints are
  interpolated from the single-definition boundary constants (`PadSession.volumeRange`,
  `PadLayout.padRange`/`.count` — rendered inclusively as "0...15" by the `padRangeText`
  helper in PadErrors.swift, internal so throw sites outside the file render the same
  bound, and `MIDINote.range`, `VoicePool.minSampleRate`/`maxSampleRate`), so a
  message can never drift from the boundary it names. Descriptions live in
  Sources/DrumPadCore/PadErrors.swift; the enums' cases are unchanged.
- `RemapPersistence.decodeBindingData`'s `invalidBindings` reasons follow the same convention:
  the note bound interpolates `MIDINote.range` ("0...127") and the pad bound `padRangeText`
  ("0...15") — no fresh literals at the throw sites. Pinned by
  `testDecodeBindingDataRejectsOutOfPadRangeValues`, `testDecodeBindingDataRejectsNegativeNoteKeys`,
  and `testDecodeBindingDataRejectsNotesAboveMIDIRange` (Tests/DrumPadCoreTests/RemapPersistenceTests.swift).
- Pinned by: Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift (every case's exact text, plus
  one `localizedDescription`-through-`Error` check).
- The app layer's `MicCaptureError` (Sources/DrumPadApp/MicCapture.swift) follows the same
  convention: its `.unavailable` description names the cause (no microphone permission or
  hardware) and the fix (grant access in Settings); `.finalizationFailed`'s description names
  the loss (the captured file is missing, unreadable, or empty) and the retry (hold the pad
  again). Pinned by
  `testUnavailableErrorDescriptionNamesCauseAndFix` and
  `testFinalizationFailedErrorDescriptionNamesCauseAndRetry`
  (Tests/DrumPadAppTests/MicCaptureTests.swift).
- The app layer's `AudioSessionConfigError` (Sources/DrumPadApp/AudioSessionConfig.swift)
  follows it too: `.timeout(seconds:)`'s description names the bound that elapsed. Pinned by
  `testTimeoutErrorDescriptionNamesTheBound` (Tests/DrumPadAppTests/AudioSessionConfigTests.swift).

## RecordingSession (record-gesture state machine)

- The session only ever holds pad indices 0–15. `padDown` ignores (returns `nil` for) any press
  outside 0–15 without changing state — no candidate starts, and an ongoing recording is not
  stopped — matching `VoicePool`'s pad-range contract (`VoicePoolError.padOutOfRange`).
  Pinned by: `testPadDownWithOutOfRangePadIsIgnored`, `testPadDownWithNegativePadIsIgnored`,
  `testInvalidPadDuringRecordingDoesNotStopIt` (Tests/DrumPadCoreTests/RecordingSessionTests.swift);
  also through `PadSession.record(pad:at:)`'s delegating wrapper by
  `testRecordAndRecordTickWithInvalidPadReturnNil` (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `commit(_:forPad:to:)` ends the recording (state returns to `.idle`) regardless of the commit
  outcome — including when the pool rejects the pad (out-of-range, positive or negative) or the
  buffer. A rejected commit leaves no residue: the next long-press arms cleanly.
  Pinned by: `testCommitPropagatesOutOfRangeError`, `testCommitWithNegativePadThrowsAndLeavesIdle`,
  `testCommitWhileRecordingEndsAndOverrides`, `testCommitWithEmptyBufferThrowsButEndsRecording`,
  `testCommitPropagatesBufferTooLongError` (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

- A release always ends the gesture: `padUp(at:)` never leaves a candidate armed or a recording
  running. With a pending candidate it clears it and returns `.cancelled` regardless of held
  duration (a later `tick` can never arm a released pad); during `.recording` it stops —
  `.stopped(pad:, reason: .tooShort)` when less than `minimumRecordingDuration` (0.5 s) have
  elapsed since arming, `.stopped(pad:, reason: .manual)` otherwise. A second-finger `padDown`
  during `.recording` applies the same floor. The `tick` auto-cap path is never `.tooShort`
  (8 s ≥ any floor). No later auto-cap fires for an ended recording.
  Pinned by: `testReleaseAfterThresholdCancelsCandidate`, `testReleaseDuringRecordingStopsItManually`,
  `testShortTapNeverStartsRecording`, `testPadUpWithNoCandidateReturnsNil`,
  `testPadUpBelowMinimumDurationStopsTooShort`, `testSecondPressBelowMinimumDurationStopsTooShort`,
  `testPadUpExactlyAtMinimumDurationStopsManually`, and `testAutoCapIsNeverTooShort`
  (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

- `recordingRemaining(now:)` is the auto-cap countdown read-out: nil unless the state is
  `.recording` with `recordingStartTime` set (the same drifted-state guard `tick(now:)` uses);
  otherwise `max(0, autoCapSeconds - (now - recordingStartTime))`, clamped at 0 so a `now` past the
  cap never goes negative. Pure read-out — no state change. `PadSession` exposes it publicly as
  `recordingRemainingSeconds(now:)`. Pinned by: `testRecordingRemainingNilWhenIdleAndWhenCandidatePending`,
  `testRecordingRemainingCountsDownFromTheAutoCap`, `testRecordingRemainingNilAfterManualStop`
  (Tests/DrumPadCoreTests/RecordingSessionTests.swift) and `testRecordingRemainingSecondsPublicSurface`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

## VoicePool (16-voice playback pool)

- `VoicePool.init` never builds a half-populated pool: it throws `VoicePoolError.padOutOfRange`
  for any `kitAssignment` key outside 0–15 (before rendering any buffer), rather than silently
  skipping the key and leaving that pad permanently voiceless. An empty assignment is accepted:
  every pad simply has no kit voice.
  Pinned by: `testInitThrowsForOutOfRangePadKey`, `testInitThrowsForNegativePadKey`,
  `testInitAcceptsEmptyAssignment` (Tests/DrumPadCoreTests/VoicePoolTests.swift).

- The override buffer cap is `Int(8.0 * sampleRate)` — the 8-second product
  truncated to whole samples, not rounded: a buffer of exactly that many samples
  is accepted and one sample more is rejected with `.bufferTooLong(samples:cap:)`
  carrying the truncated cap. Pinned at 48000 Hz (exact product) by
  `testSetOverrideThrowsBufferTooLong` / `testSetOverrideAcceptsExactlyEightSeconds`,
  and at a rate with a fractional product (44100.1 Hz → 352800.8 → cap 352800)
  by `testBufferCapTruncatesFractionalEightSecondProduct`
  (Tests/DrumPadCoreTests/VoicePoolTests.swift).

- `setOverride` rejects any buffer holding a non-finite sample (NaN or ±inf)
  with `.nonFiniteSample(index:)` naming the first offending index, leaving the
  pad's previous voice untouched — peak-normalization cannot clean such a
  buffer (Swift's `max` ignores NaN, so an all-NaN buffer reads as "peak 0" and
  would be stored as-is), and a corrupt recording must not become a silently
  noisy pad. Finite extremes (`Float.greatestFiniteMagnitude`) are accepted and
  normalized. Pinned by `testSetOverrideThrowsForAllNaNBuffer`,
  `testSetOverrideThrowsForNaNAmongFiniteSamples`,
  `testSetOverrideThrowsForInfiniteSamples`,
  `testSetOverrideAcceptsFiniteBufferWithExtremes`
  (Tests/DrumPadCoreTests/VoicePoolTests.swift) and by
  `testVoicePoolErrorDescriptions` (Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift).

- `setOverride` rejects a near-silent buffer — one whose peak is below
  `VoicePool.quietPeakThreshold` (0.01, ≈ −40 dBFS) — with
  `.quietRecording(peak:)`, leaving the pad's previous voice untouched: a
  room-tone capture must never be normalized to full scale, which would blast
  its amplified noise floor out of the pad. This subsumes the old store-as-is
  branch for all-zero buffers (peak 0 < threshold): a silent buffer never
  becomes an override. The boundary is strict — a peak exactly at the
  threshold is accepted. Pinned by
  `testSetOverrideThrowsQuietRecordingBelowThreshold`,
  `testSetOverrideAcceptsBufferAtThreshold`,
  `testSetOverrideWithAllZeroBufferStoresItAsIs`,
  `testSetOverrideNormalizesDenormalPeakWithoutOverflow`
  (Tests/DrumPadCoreTests/VoicePoolTests.swift) and by
  `testVoicePoolErrorDescriptions` (Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift).

- `setOverride` normalization scales in the `Double` domain (`scale = 1.0 /
  Double(peak)`, each sample `Float(Double(sample) * scale)`), so the scale
  can never overflow to `.infinity` and store ±inf/NaN samples — every
  accepted override's samples are finite and within ±1.0 (the quiet-rejection
  guard sits before the scaling, so denormal peaks never reach it; the
  Double-domain scaling stays correct regardless).

## GridSessionState (flash state)

- A flash records an expiry (`time + GridSessionState.defaultFlashDurationSeconds`, default 0.2 s)
  and the pad stays flashing until an explicit `unflash(pad:)` or an `advance(to:)`/expiry at that
  instant (inclusive). `flash(pad:at:)` on an already-flashing pad restarts its timer.
  `expiredPads(now:)` is a pure query — it never mutates state — and `advance(to:)` unflashes
  exactly the pads `expiredPads` returns and drops their expiry records.
  Pinned by: `testFlashAtTimeExpiresAfterDefaultDurationInclusive`,
  `testReflashRestartsTimer`, `testExpiredPadsIsPureAscendingQuery`,
  `testParameterlessFlashAndUnflashStillWorkWithExpiry`,
  `testAdvanceClearsManyExpiriesAndKeepsUnexpiredPads` (Tests/DrumPadCoreTests/GridSessionStateTests.swift).
- `flash(pad:at:)` traps on a pad index outside 0..<16 — the same range every
  other pad-index API enforces — while `unflash(pad:)` stays a lenient no-op
  for any index. Pinned by `testFlashAcceptsBoundaryPadIndices` (GridSessionStateTests)
  and `testFlashOutOfRangeTrapsInSubprocess` (GridSessionStateTrapProbe: a
  subprocess compiles the package sources with the bad-index call and
  requires the precondition failure and no successful return).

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
  `testKitMappingWithFifteenEntriesThrowsIncomplete` (Tests/DrumPadCoreTests/PadSessionTests.swift).

- The session only triggers a pad after the mapper is fully mapped (all 16 distinct notes seen).
  The event that completes mapping returns `nil`; only subsequent events route.
  Only struck notes (velocity > 0) count toward discovery: the note collector
  ignores velocity-0 releases, so a garbage/CC stream of releases can never
  occupy a distinct-note slot, complete the auto-map, or push an endpoint
  across PortSelector's 16-distinct-note qualification. Pinned by:
  `testZeroConfigFlow`, `testReleaseOnlyStreamDoesNotCompleteMapping`
  (Tests/DrumPadCoreTests/PadSessionTests.swift) and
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
  `testDiscoveryIgnoresOutOfRangeStrikesTowardMapping` (Tests/DrumPadCoreTests/PadSessionTests.swift), and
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
  (Tests/DrumPadCoreTests/PadSessionTests.swift), and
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
  `testReappearedEndpointReArmsTriggeringWithoutRediscovery`,
  `testDisappearedEndpointStopsTriggeringUntilItReappears`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- Velocity-0 releases are dropped before port selection runs: a release never
  routes, even from an endpoint that is not currently selected and even for a
  note that is not a pad note in the selection's note set — ordinary note-ups
  do no selection work and can never trigger a pad.
  Pinned by: `testReleaseOfMappedNoteFromNonSelectedEndpointReturnsNil`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `VoicePool.voice(forPad:)` accepts every index in 0–15: pad 15 (the range's last valid index)
  returns its override or kit voice, and 16 returns nil — the missing-voice and out-of-range
  guards are pinned on both sides of the boundary.
  Pinned by: `testVoiceForBoundaryPad15WithOverride`, `testVoiceForUnassignedPadReturnsNil`,
  `testVoiceForOutOfRangePadReturnsNil` (Tests/DrumPadCoreTests/VoicePoolTests.swift).

- `VoicePool.hasOverride(pad:)` returns false for indices outside 0–15 and true only when a
  session override is set; `clearOverrides()` resets all.
  Pinned by: `testHasOverrideAccessor` (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `PadSession.isFlashing(pad:)` returns true only while that pad's flash has not expired;
  an index outside 0–15 is never flashing — the query is false before, during, and after any
  flash, because the grid only ever holds real pads.
  Pinned by: `testIsFlashingWithOutOfRangePadIsAlwaysFalse`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).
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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `commitRecording(_:forPad:)` ends the gesture regardless of the pad it names, and the override
  lands on the pad the commit named — not the pad that was recording. A commit naming a different
  pad leaves the recording pad on its kit voice and gives the named pad its override.
  Pinned by: `testCommitForDifferentPadEndsGestureAndOverridesNamedPad`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `applyRecordingOverride(_:forPad:)` installs the override through the pool's validation WITHOUT
  touching gesture state, and `recordingPad` reports the pad currently recording (nil otherwise).
  The app layer commits a finished gesture's buffer through `applyRecordingOverride`, so a late
  commit — whose release awaited the mic's finalization while the user armed a NEW recording on
  another pad — cannot end the newer recording, and the `recordingPad` mirror is republished after
  the await instead of being left stale. A REJECTED commit (quiet, over-length, or non-finite)
  raises `AppState.lastCaptureFailed` — the grown-ups sheet's pinned capture-failed row then
  reports the lost recording — while a later successful commit clears the stale flag. Pinned by:
  `testLateCommitAfterNewRecordStartDoesNotEndTheNewRecording`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift),
  `testQuietCaptureBufferEndsGestureWithoutCommitAndReports`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`,
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift), and at the core by
  `testRecordingPadReportsTheArmedPadAndNilWhenIdle`,
  `testApplyRecordingOverrideDuringRecordingInstallsOverrideWithoutEndingGesture`,
  `testApplyRecordingOverrideWithInvalidBufferThrowsAndKeepsGestureAlive`, and
  `testApplyRecordingOverrideWithOutOfRangePadThrowsAndChangesNothing`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `resetOverrides()` clears all voice-pool overrides, restoring every pad to its kit default.
  Recording state, mapping, master volume, and flash state are untouched. A reset on a session
  with no overrides is a no-op: subsequent strikes return identical outcomes.
  Pinned by: `testResetOverridesRestoresKitDefault`, `testResetOverridesOnCleanSessionIsNoOp`,
  `testResetOverridesLeavesUnrelatedStateIntact`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `recordedPads()` returns the pads holding a voice-pool override, ascending — the read-only
  answer to "which pads did this session record?" (an override swaps the buffer, not the
  `KitSound`, so colors never reveal it). Empty on a fresh session and after `resetOverrides()`;
  nothing is persisted. `AppState` mirrors it into `@Published recordedPads` via `sync()`, whose
  mirror the record gesture's `onOverrideCommit` callback refreshes so the grown-ups-sheet row
  updates at commit time, not at the next strike. Pinned by:
  `testRecordedPadsListsOverridePadsAscending`
  (Tests/DrumPadCoreTests/PadSessionTests.swift) and
  `testRecordedPadsMirrorFollowsCommitsAndRestore`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift).

- A successful commit (manual release, auto-cap, or late commit) auditions the committed pad
  once by calling `PadAudio.play(pad:gain:)` with the session master volume after `replace`
  swaps the buffer, so the record gesture ends with audible confirmation.  The audition is
  silent in tests and previews (`SilentAudio.play` is a no-op).  Pinned by:
  `testCommitAuditionsTheRecordedSoundOnceAtMasterVolume`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift).

## PadSession endpoint lifecycle

- A fresh session reports `connectionStatus == .disconnected`; the first
  `endpointAppeared` returns `true` (status flipped to `.connected`), a second
  endpoint returns `false`, and `endpointDisappeared(id:)` returns `false` while
  one endpoint remains and `true` for the last removal (status `.disconnected` again).
  Pinned by: `testConnectionStatusFlipsOnEndpointLifecycle`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `endpointDisappeared(id:)` with an unknown id returns `false`, changes nothing,
  and a following strike still routes normally. Pinned by:
  `testUnknownEndpointDisappearanceIsNoOp` (Tests/DrumPadCoreTests/PadSessionTests.swift).

- The flip to disconnected panics the grid: when the last registered endpoint
  disappears, `endpointDisappeared(id:)` returns `true` and every flash is
  cleared at once (`flashingPads` empty, expiries dropped) without waiting for
  `advance(to:)`. Removing a non-last endpoint leaves the flashes untouched,
  and a reconnect does not re-flash — the next strike flashes only its own pad.
  Pinned by: `testDisconnectPanicsGridImmediately`,
  `testNonLastEndpointDisappearanceDoesNotPanic`,
  `testReconnectDoesNotReFlashAfterPanic`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- Discovery history survives a transient disconnect: after an endpoint
  disappears and re-appears, strikes of previously discovered notes still return
  outcomes whose pad/gain/note/`voiceIsOverride` match the same strike on a
  session that never disconnected. Pinned by:
  `testDiscoveryHistorySurvivesTransientDisconnect`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- A vanished endpoint stops participating: `endpointDisappeared(id:)` marks
  the endpoint's collector dormant — kept in the note store, so its notes
  leave the port selection and repeated disconnect/reconnect cycles do not
  grow the store;
  the mapper's auto-map is untouched, so the endpoint's own reappearance and
  strikes resume normally. Pinned by:
  `testEndpointDisappearanceDropsItsCollectorFromSelection`,
  `testRepeatedEndpointCyclesKeepSelectionBounded`
  (Tests/DrumPadCoreTests/PadSessionTests.swift) and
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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- After merged-fallback discovery (notes split across two endpoints, 16 distinct
  in union, neither qualifying alone), a strike of a discovery note routes
  before any lifecycle event; a non-last endpoint's disappearance does not
  disturb routing (the note store keeps its history and the other endpoint
  stays selected), and the last endpoint's disappearance panics the grid
  (flashes cleared) and switches its triggering off — a strike from it returns
  nil until the endpoint reappears and its stored notes re-arm the gate. Pinned by:
  `testDisappearedEndpointStopsTriggeringUntilItReappears`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

## PadSession remap persistence

- `remap(note:toPad:)` delegates to `PadMapper.remap`, propagating `RemapError` unchanged.
  `savedBindings()` returns the exact JSON bytes of the manual bindings for UserDefaults storage.
  `restoreSavedBindings(from:)` delegates to `PadMapper.restore(from:)`, returning false on
  malformed data. Pinned by: `testRemapRoutesStruckNoteToNewPad`,
  `testRemapRejectionsDoNotChangeBindings`, `testSavedBindingsRoundTripsEmptyWhenNeverRemapped`,
  `testRestoreSavedBindingsAppliesPersistedBindingsAndRejectsGarbage`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

- A fresh session built with `savedBindings: Data` routes strikes according to the persisted
  bindings after auto-map completes. Garbage data behaves like `nil` (no remap applied) and is
  flagged via `PadSession.remapBindingsRejectedAtLaunch`; the app layer clears the corrupt bytes
  from the store at init (`AppState.remapBindingsRejectedAtLaunch` mirrors the flag). Pinned by:
  `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift),
  `testRelaunchRestoresRemapFromSavedBindings`,
  `testGarbageSavedBindingsBehavesLikeNil` (Tests/DrumPadCoreTests/PadSessionTests.swift).

- `clearRemap()` resets the mapper to its freshly-constructed state (no bindings, no observed
  notes, `isMapped` false) and immediately re-feeds the collected note stream, so auto-map
  re-completes on the spot when the note store already holds ≥16 distinct notes — no new
  discovery needed. `savedBindings()` afterwards decodes to an empty dictionary, so a relaunch
  built from those bytes comes up on pure auto-map. Pinned by:
  `testClearRemapErasesBindingsAndRelaunchComesUpOnAutoMap`,
  `testClearRemapReCompletesAutoMapImmediatelyFromCollectedNotes`
  (Tests/DrumPadCoreTests/PadSessionTests.swift).

## PadMapper (note → pad mapping)

- A manual binding only ever holds a MIDI note (0–127) and a pad index 0–15. `remap(note:toPad:)`
  throws `RemapError.noteOutOfRange` / `RemapError.padOutOfRange` for anything outside those ranges,
  leaving existing bindings untouched. The note guard is what keeps a manual binding loadable:
  `RemapPersistence.decodeBindingData` rejects any persisted binding whose note is outside 0–127,
  so an accepted out-of-range note would make the whole saved mapping unloadable on relaunch.
  Pinned by: `testRemapThrowsForNoteOutsideMIDIRange`, `testRemapThrowsForOutOfRangePad`,
  `testRemapAcceptsMIDIRangeEndpoints`, `testRejectedRemapLeavesExistingBindingInPlace`
  (Tests/DrumPadCoreTests/PadMapperTests.swift).

- `bindings()` snapshots only manual bindings (auto-mapped bindings re-derive from the note stream
  every launch and are never persisted). `restore(bindings:)` re-applies each pair through the same
  displacement path as `remap(note:toPad:)`, skipping notes outside 0–127 or pads outside 0–15
  without throwing — persisted data can be garbage, and restore keeps the valid pairs. `restore(from:)`
  decodes via `RemapPersistence.decodeBindingData` and returns false, leaving the mapper untouched,
  on malformed or out-of-range data.
  Pinned by: `testBindingsEmptyWhenNothingRemapped`, `testBindingsSnapshotOnlyManualRemaps`,
  `testRestoreAppliesDisplacementLikeLiveRemap`, `testBindingsRoundTripThroughRestore`,
  `testRestoreFromEncodedDataSucceeds`, `testRestoreFromGarbageDataFailsUntouched`,
  `testRestoreSkipsOutOfRangePairsWithoutThrowing`,
  `testRestoreSkipsNegativeNoteAndPadPairsWithoutThrowing`, `testRestoredBindingsSurviveLaterAutoMap`
  (Tests/DrumPadCoreTests/PadMapperTests.swift).

- `observedNoteCount` reports how many distinct notes discovery has collected (0–16): 0 on a fresh
  mapper, one per distinct in-range strike, unchanged by repeats, out-of-range notes, and releases,
  capped at `padCount` (events after mapping are ignored) and reset with the rest of the mapper state
  by `clearManualBindings()`. `PadSession.autoMapObservedCount` re-exports it publicly (the mapper
  itself stays hidden), and `AppState` mirrors it through `sync()`'s changed-value guard.
  Pinned by: `testObservedNoteCountTracksDistinctNotesAndCapsAtPadCount`
  (Tests/DrumPadCoreTests/PadMapperTests.swift), `testAutoMapObservedCountTracksDiscoveryStrikes`
  (Tests/DrumPadCoreTests/PadSessionTests.swift), `testAutoMapObservedCountMirrorsDiscoveryProgress`
  and `testClearRemapWithEmptyNoteStoreStaysUnmapped`
  (Tests/DrumPadAppTests/).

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
  gate — it persists nothing but discards the session's recordings.
  Pinned by
  `testKitNameDefaultsToDefaultKitNameAndForwardsArgument`
  (AppStateTests.swift) and the `name` tests in KitAssignmentTests.swift.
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
  `remapLooksStale`,
  `flashingPads`, `connectionStatus`, `connectedControllerName`) refresh on both seams, assigning only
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
  (PadSessionTests.swift) for the core seam, and by `AppStateStrikeTests`
  (AppStateStrikeTests.swift) for the app-layer wrapper: a tap plays at full
  gain, flashes, and fires haptics before auto-map completes, leaves the activity log and
  connection state untouched, and a nil outcome (out-of-range pad, release)
  plays nothing.
- Haptics seam: a mapped strike fires the injected `PadHaptics.trigger()`
  exactly when audio plays, on both `feed` and `midiData`; discovery feeds,
  unmapped notes, and note-offs never fire it. `init`'s `haptics:` parameter
  defaults to `SilentHaptics` (existing constructions behave as before), and
  `launch` installs `launchDefaultHaptics()`, which degrades to
  `SilentHaptics` where CoreHaptics cannot be imported or the hardware
  reports no support — every CoreHaptics reference lives inside
  `#if canImport(CoreHaptics)` in `PadHaptics.swift`, the repo's only file
  importing it. `RootView` renders flashing pads with a brief scale-up and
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
  `testRecordArmAndCommitAnnouncePads`, and the capture-failure
  announcement cases `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`, and
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`, and the abort-announcement cases
  `testAbortAnnouncesDiscardedPad`,
  `testPendingCandidateAbortAnnouncesNothing`,
  `testIdleAbortAnnouncesNothing`,
  `testDisconnectAbortAnnouncesDisconnectedAndAbortedPad`, and
  `testDisconnectWithNoGestureAnnouncesOnlyDisconnected`
  (AppStateRecordTests.swift), and the restore-announcement cases
  `testRestorePadSoundsAnnouncesWhenRecordingsRevert` and
  `testRestorePadSoundsWithoutRecordingsAnnouncesNothing`
  (AppStateRecordTests.swift).
- `AppState.masterVolume` is a `@Published` mirror of `PadSession.masterVolume`
  (now `public private(set)`), refreshed by `init` and every `sync()`;
  `AppState.setMasterVolume(_:)` clamps the incoming value into `0.0...1.0`
  (NaN to 0.0) before forwarding to the throwing core setter, so the UI can
  never hand the session a rejected value. `GrownUpsSheet`, opened from
  `RootView`'s ⚙️ button, shows the volume slider behind the grown-ups gate,
  and pads carry their reading-order number (1–16, top-left first) as an
  overlay.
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
  read-out, the view adds no timing logic. Pinned by
  `testKitSoundForPadFollowsDefaultKit`,
  `testKitSoundForPadNilOutsidePadRange`,
  `testKitSoundForPadReflectsCustomKitAssignment` (AppStateTests.swift) and
  the hue contract in `KitPaletteTests.swift`
  (Tests/DrumPadCoreTests).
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
  samples. Every read-back failure (missing, corrupt, empty, or
  unconvertible file) THROWS `MicCaptureError.finalizationFailed` — never
  returns nil — because the gesture discards a nil `stop()` result silently
  ("nothing recorded"): a lost capture must be reported, and a throw from
  `stop()` raises `AppState.lastCaptureFailed` (nothing wrong-speed is ever
  committed either way; pinned by
  `testSamplesConvertFromAForeignRateToTheTargetRate`,
  `testConversionFailureThrowsAndDeletesFile`, and
  `testCorruptCaptureFileThrowsAndDeletesFile` in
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
  `testReleaseAfterMinimumDurationCommits` (Tests/DrumPadAppTests/AppStateRecordTests.swift).
  Pinned by `testArmThenReleaseCommitsNormalizedOverrideAndSwapsAudio`,
  `testReleaseBeforeThresholdCancelsWithoutCapture`,
  `testAutoCapStopsAndCommitsWithoutRelease`,
  `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testNilCaptureResultKeepsKitSound`,
  `testRecordReleaseSuspendsDuringFinalizationWithoutHoldingTheCaller`,
  `testSilentAudioNeedsNoReplaceImplementation`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`, and
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit` (a captured buffer the
  pool rejects — over the 8 s cap or non-finite — ends the gesture with the
  mirror cleared, no audio swap, and the pad keeping its kit sound)
  (Tests/DrumPadAppTests/AppStateRecordTests.swift). The gesture logic itself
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift).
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
  `testPermissionStatusMirrorsTheInjectedProvider`,
  `testAVMicCaptureStopWithoutStartReturnsNil`,
  `testUnavailableMicCaptureStartThrowsAndStopReturnsNil`,
  `testDefaultMicBackendEndsGestureWithoutCommit`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift),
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
  `testRecordPressWhileLearningIsRefused`,
  `testLearnModeSurvivesRefusedGestureThenBindsNormally`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift), and
  `testUserDefaultsRemapStoreRoundTrip`, and `testNoRemapStorePersistsNothing`
  (Tests/DrumPadAppTests/AppStateRemapTests.swift).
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
  (Tests/DrumPadCoreTests/PadSessionTests.swift).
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift) and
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
  invokes the injectable `onInterruptionBegan` handler — set by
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift); the restart-failure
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
  Pinned by
  `testRestartAudioIfStoppedForwardsToRestartableBackend`,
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

## MIDIPacketParser (pure byte-stream decoding)

- Running-status note-on (0x9n) messages decode to `PadEvent`s with their
  wire velocity; velocity-0 note-ons pass through as velocity-0 releases.
  Note-off (0x8n) always decodes to velocity 0, even when the controller
  sends a nonzero release velocity. Pinned by
  `testRunningStatusNoteOnChannelZero`, `testVelocityZeroNoteOnPassesThroughAsRelease`,
  `testNoteOffDecodesAsVelocityZero`, and `testNoteOffWithNonzeroSecondByteIsStillRelease`
  (Tests/DrumPadCoreTests/MIDIPacketParserTests.swift).
- Partial messages buffer across `append(_:)` calls and emit exactly once,
  on completion; empty and status-only appends emit nothing. Pinned by
  `testMessageSplitAcrossAppendsEmitsOnce` and
  `testEmptyAndStatusOnlyAppendsYieldNothing` (MIDIPacketParserTests.swift).
- Any other status byte resets the running status and produces no events;
  sysex (0xF0…0xF7) is swallowed whole, so a note after a sysex block still
  decodes. Pinned by `testOtherStatusByteResetsRunningStatus` and
  `testSysexBetweenNotesYieldsOnlyTheNoteEvent` (MIDIPacketParserTests.swift).
- A sysex left open by a truncated stream is discarded on the first byte
  that is neither a terminator (0xF7) nor system real-time (0xF8…0xFE) —
  impossible inside a valid sysex, whose data bytes are 7-bit — and the
  stream resyncs on that byte, so one glitch never leaves the parser
  swallowing everything. Pinned by `testTruncatedSysexResyncsOnTheNextStatusByte`,
  `testTruncatedSysexAcrossAppendsResyncs`, and
  `testRealTimeBytesStaySwallowedInsideSysex` (MIDIPacketParserTests.swift).
- System real-time bytes (0xF8…0xFE, e.g. timing clock) are ignored wherever
  they appear: they never reset running status and never drop a partial note
  message. Pinned by `testSystemRealTimeBytesAreIgnoredMidMessage`
  (MIDIPacketParserTests.swift).
- MIDI 1.0 structure: note and velocity are both 7-bit (0–127), and the
  parser guarantees this structurally — every byte with the high bit set
  (128–255) is handled as a status byte and can never be buffered as note
  or velocity data, so a `PadEvent` can never carry an out-of-range field.
  A high-bit byte arriving mid-note-message is handled as a status byte:
  the partial message is discarded (running status cleared) and no
  `PadEvent` is emitted. Pinned by
  `testHighBitByteAsVelocityDiscardsPartialAndEmitsNothing`,
  `testHighBitByteInNoteSlotEmitsNothing` (MIDIPacketParserTests.swift).

## MIDILink (CoreMIDI glue, byte extraction pinned)

- `MIDILink` (Sources/DrumPadApp/MIDILink.swift) is the only app source file
  that imports CoreMIDI (its test, `MIDILinkTests.swift`, imports CoreMIDI too,
  building real packet lists against the actual struct layout). It connects every MIDI source to one input port and
  forwards raw packet bytes to `AppState.midiData`; the client notification
  callback rescans on topology changes, reporting endpoint
  appearance/removal through `AppState`.
- `MIDILink.deliver` must concatenate the data bytes of every packet in a
  `MIDIPacketList` (in packet order, skipping zero-length packets) and hand
  the result to `AppState.midiData` on the main actor; an empty byte stream
  reaches no seam. CoreMIDI packets are **variable-length**: each occupies its
  header plus `length` data bytes, and the next begins at `&data[length]`
  rounded up to 4 bytes (the `MIDIPacketNext` rule) — they are *not* a
  fixed-stride array, so `deliver` walks them pointer-by-pointer, never by
  `index * stride`. Pinned by `MIDILinkTests` (single-packet extraction,
  packed-message order, a genuine two-packet variable-length walk split by a
  sysex terminator, empty-list silence) against lists built with CoreMIDI's
  own `MIDIPacketListInit`/`MIDIPacketListAdd`. A non-nil `SourceIdentity`
  routes its `id`/`name` to the seam (the id registers the endpoint, so
  removing that id flips the status back to disconnected); a nil identity
  falls back to "unknown"/"MIDI source". Pinned by `MIDILinkTests`
  (identity routing; nil-identity default name).
- The walk trusts nothing the list declares: `deliver` delegates to
  `MIDILink.rawBytes(packetList:packetListBytes:)`, which bounds-checks the
  declared packet count and every packet's length and data span against the
  allocation size before reading, and returns `[]` — dropping the whole list
  like an empty stream — when ANY declared packet (header field or data
  span) would be read outside it. A corrupt `numPackets` or oversized
  `length` in the buffer the read callback was handed is therefore never
  walked out of bounds (undefined behavior: a crash or heap garbage) and
  never splices junk bytes into the stream. CoreMIDI discloses no size for
  the read callback's buffer, so the bound `deliver` passes is the
  guaranteed allocation floor — one full `MIDIPacketList`, its first packet
  slot. CoreMIDI packs variable-length packets contiguously from that slot,
  so a perfectly valid list (a sysex dump, a run of small packets) can
  declare geometry past the floor; past it a truncated list and a
  legitimate large list are indistinguishable without the buffer's real
  size, so a list declaring geometry past the floor drops whole — the trade
  this guarantee makes against undefined behavior. The header bound is
  `MemoryLayout<MIDIPacket>.offset(of: \.data)` — the fields actually read —
  NOT `MemoryLayout<MIDIPacket>.stride`: a variable-length packet occupies
  only its header plus `length` data bytes, so a stride-sized check would
  reject every packet after the first and drop the whole list (this exact
  off-by-stride bug hung `testDeliverWalksVariableLengthPacketsInOrder`'s
  discovery await until it was caught). Pinned by `MIDILinkTests`
  (a packet length overrunning the allocation drops the list; the repaired
  list still extracts its bytes; a CoreMIDI-built two-packet list whose
  declared geometry crosses the allocation floor drops whole, valid or not;
  a declared packet count the allocation cannot hold drops the whole list;
  an allocation smaller than the header drops before any read).
- `MIDILink.start()` runs its CoreMIDI lifecycle through the injectable
  `MIDILinkBackend` seam (`makeLive()` wraps the real `MIDIClientCreate` /
  `MIDIInputPortCreate` / `MIDIClientDispose`). A refused **port** creation
  after a successful client creation must dispose that client — its
  notification callback holds an unretained pointer to the link, so a leaked
  client would keep firing `rescan()` on every Bluetooth topology change —
  and must reset the client ref so a later `start()` can rebuild the link
  instead of being blocked by a half-built one. A refused **client**
  creation disposes nothing (no client exists) and requests no port. Pinned
  by `MIDILinkStartTests` (port-failure disposes + retry rebuilds;
  client-failure disposes nothing, no port requested).
- A refused `MIDILink.start()` is reported, not swallowed: `start()` fires
  `onStartFailure` with the refused call's `OSStatus` on both failure paths
  (before returning; the client ref stays 0, so the link stays inert and
  retryable). `AppState` raises `midiStartFailed` from that hook
  (`noteMIDIStartFailure()`, idempotent), the grown-ups sheet names it
  (`GrownUpsSheet.midiStartFailedRow`, rendered above the Bluetooth blocker
  row while the flag is raised), the main screen mirrors the cause with its
  own wording (`RootView.midiStartFailedNote`, see the RootView status-area
  section below), and every `.active` scene transition retries
  the link (`sceneBecameActive()` → `retryMIDILink()`, which clears the flag
  only when the retry finds `MIDILink.isLive` true). Pinned by
  `testClientCreationFailureFiresTheStartFailureHookWithTheClientStatus`,
  `testPortCreationFailureFiresTheStartFailureHookWithThePortStatus`,
  `testIsLiveIsFalseAfterAFailedStartAndTrueAfterASuccessfulOne`
  (Tests/DrumPadAppTests/MIDILinkStartTests.swift),
  `testSceneBecameActiveRetriesAMIDILinkThatFailedToStart`,
  `testSceneBecameActiveRunsTheLaunchWiredMIDIRetryClosure`
  (Tests/DrumPadAppTests/AppStateLaunchTests.swift), and
  `testMIDIStartFailedRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift). The hook is wired
  onto the link before the launch-time `start()` in `AppStateLaunch`, so a
  launch-time refusal reaches the flag too; the launch-wired retry closure
  (`start()` + `isLive` over the real link) is run by
  `testSceneBecameActiveRunsTheLaunchWiredMIDIRetryClosure`, whose outcome
  adapts to the host's CoreMIDI availability.
- `MIDILink.rescan()`'s enumeration/eviction logic is pinned host-side through
  the same seam: an incomplete enumeration — a transient property-read failure
  or a nil `source(index)` read for a listed index — skips the eviction pass,
  so a flaky read never disconnects a live controller; a complete enumeration
  that omits a connected source evicts it (disconnect, `midiEndpointDisappeared`,
  identity refCon released — no leak per reconnect cycle); and a refused
  `connectSource` releases the +1-retained identity it was handed, stores no
  connection, reports no appearance, and is retried on the next pass. Pinned by
  `testTransientPropertyReadFailureDoesNotEvictLiveConnection`,
  `testCompleteEnumerationEvictsVanishedSourceAndReleasesIdentity`,
  `testNilSourceEnumerationSkipsTheGapAndBlocksEviction`, and
  `testRefusedSourceConnectReleasesIdentityAndRetriesNextPass`
  (Tests/DrumPadAppTests/MIDILinkStartTests.swift).
- The real CoreMIDI notification-callback wiring (the OS topology-change
  notification that triggers `rescan()`) is verified only on a device.
- `MIDILinkBackend.makeLive()`'s real closures are exercised directly against
  the host's CoreMIDI (no fake backend, no sources required): `source(index)`
  reports `nil` for any out-of-range index (including one-past-the-end),
  `stringProperty` reports `nil` — never `""` — when a property read of a
  nonexistent endpoint fails, and returns the property's string when a read
  succeeds (pinned against the client `createClient` makes, whose name
  property holds the creation name), `connectSource`/`disconnectSource` report a
  non-zero `OSStatus` for nonexistent refs (0 means connected/done), and
  `releaseSourceIdentity` drops exactly the +1 retain it was handed (observed
  via the object's retain count — debug-build ARC lifetimes make weak-ref
  dealloc checks unreliable on this toolchain) and no-ops on a `nil` refCon.
  Pinned by `MIDILinkLiveBackendTests` (Tests/DrumPadAppTests/).

## Synthesis (Sources/DrumPadCore/SynthKit.swift, SynthKitDrums.swift, SynthKitFun.swift, SynthPrimitives.swift, SynthSampleRate.swift)

- `SynthKit.render(_:sampleRate:)` is deterministic and validating: the same
  sound at the same rate renders byte-identical buffers (noise layers are seeded
  SplitMix64 streams), every buffer is finite and within -1...1, and the buffer
  length matches the sound's documented duration at that rate. A sample rate
  that is not finite or lies outside `VoicePool.minSampleRate`…`maxSampleRate`
  throws `SynthRenderError.sampleRateOutOfRange` before any `Int(duration *
  rate)` conversion (which would trap), at both the `SynthKit.render` entry and
  every direct render function. Pinned by `testRenderDeterminism`,
  `testRenderAllFinite`, `testRenderWithinRange`, `testRenderSampleCount`,
  `testKitSoundDurations` (Tests/DrumPadCoreTests/SynthKitTests.swift) and
  `testRenderThrowsForNonFiniteSampleRate`,
  `testRenderThrowsForOutOfRangeSampleRate`,
  `testDirectRenderFunctionsThrowForHostileRate`,
  `testRenderAcceptsRangeEndpoints` (Tests/DrumPadCoreTests/SynthSampleRateTests.swift).

- Every rendered buffer ends with a fade-out whose final sample is exactly 0
  (the last ~5 ms ramp linearly to silence, so renders do not click). Pinned by
  `testRenderFadeOutEndsAtExactlyZero` (SynthKitTests.swift) and the
  `applyFadeOut`/`finish` tests in Tests/DrumPadCoreTests/SynthPrimitivesTests.swift.

- The shared primitives are the documented shapes: `renderNoise` is a seeded
  exponentially-decaying noise burst (same seed, same output; different seeds
  diverge), `renderTone` a decaying sine, `renderSweep` linear frequency
  interpolation from start to end over `sweepDuration` then holding end
  frequency, each with its exact sample count. Pinned by
  `testRenderNoiseProducesDeterministicOutput`, `testRenderNoiseDifferentSeedsDiverge`,
  `testRenderToneSampleCount`, `testRenderToneDecays`,
  `testRenderSweepInterpolatesThenHoldsAtEndFreq`,
  `testRenderSweepNeverReachesEndFreqWhenSweepCoversWholeDuration`,
  `testRenderSweepSampleCount` (SynthPrimitivesTests.swift).

- Per-sound character (kick's 120→50 Hz sweep with click transient, snare's
  180 Hz tone plus noise, clap's three bursts separated by silence, tom/laser/
  bubble-pop/animal-blip sweep directions, tone-dominant freqs for xylophone,
  rim, toy piano, marimba, hat/shaker/thunder noise envelopes) is pinned
  per sound in SynthKitTests.swift (e.g. `testKickDominantFrequency`,
  `testSnareHas180HzToneAndNoise`, `testClapHasThreeBurstsSeparatedBySilence`,
  `testXylophoneDominantFrequency`, `testThunderIsLongLowRumblingNoise`) and by
  `testKitSoundCount` / `testKitSoundNamesDistinct` over `KitSound.allCases`
  (KitSound.swift).

## SplitMix64 (Sources/DrumPadCore/SplitMix64.swift)

- The seeded PRNG is deterministic: the same seed always yields the same
  stream, matching the reference SplitMix64 sequence for seeds 0 and 1;
  different seeds diverge. `nextDouble` lies in [0, 1) and `nextSigned` in
  [-1, 1), matching reference values. Pinned by
  `testNextMatchesReferenceSequenceForSeedZero`,
  `testNextMatchesReferenceSequenceForSeedOne`, `testDifferentSeedsDiverge`,
  `testNextDoubleInRange`, `testNextDoubleMatchesReferenceValues`,
  `testNextSignedInRange`, `testNextSignedMatchesReferenceValues`,
  `testSameSeedReproducesSameSequence`
  (Tests/DrumPadCoreTests/SplitMix64Tests.swift).

## PadLayout (Sources/DrumPadCore/PadLayout.swift)

- `PadLayout.padRange` (0..<16) is the single definition every pad-index guard
  derives from; `isValid` is the shared predicate. `slot(forPad:)` returns the
  reading-order row/column (index / columns, index % columns) and throws
  `PadGridError.indexOutOfRange` outside 0–15; `padIndex(row:column:)` is its
  inverse and returns nil outside the grid; `readingOrder` lists 0–15 in
  reading order. Pinned by `testSlotForPad0`, `testSlotForPad5`,
  `testSlotForPad15`, `testSlotForPad16Throws`, `testSlotForPadMinus1Throws`,
  `testIsValidAcceptsBoundaryPadIndices`, `testIsValidRejectsOutOfRangeIndices`,
  `testPadRangeMatchesReadingOrderCount`, `testPadIndexRow2Column3`,
  `testPadIndexRow4Column0ReturnsNil`, `testPadIndexRow0Column4ReturnsNil`,
  `testReadingOrder`, `testPadIndexNegativeRowReturnsNil`
  (Tests/DrumPadCoreTests/PadLayoutTests.swift).

## ConnectionTracker + MIDIService (Sources/DrumPadCore/ConnectionTracker.swift, MIDIService.swift)

- `ConnectionTracker` derives the connection dot's status: `connected` exactly
  when at least one endpoint is registered; only the first endpoint
  (disconnected→connected) and the last removal (connected→disconnected)
  report a status change (`true`), an unknown-id removal or a non-last removal
  reports `false`. Reconnecting after a full disconnect works. Pinned by
  `freshTrackerIsDisconnected`, `firstEndpointConnectsAndSecondDoesNotChangeStatus`,
  `statusChangesOnlyWhenTheLastEndpointLeaves`,
  `removingAnUnknownIdNeverChangesStatus`, `reconnectAfterDisconnectWorks`,
  `reappearingEndpointUpdatesInPlaceWithoutStatusChange`
  (Tests/DrumPadCoreTests/ConnectionTrackerTests.swift).

- `ConnectionTracker.connectedControllerName` names the controller for the
  grown-ups sheet's Connection row: `nil` when no endpoint is registered,
  otherwise the first-registered endpoint's `name` (first-seen order, so a
  second endpoint never displaces it), and a reappearance updates it in place
  with the registry's in-place info refresh, without a status change.
  `PadSession.connectedControllerName` exposes the same value publicly.
  Pinned by `freshTrackerReportsNoControllerName`,
  `firstEndpointNameIsReportedUntilTheLastEndpointLeaves`,
  `reappearingEndpointRefreshesControllerNameWithoutStatusChange`, and
  `padSessionExposesConnectedControllerName`
  (Tests/DrumPadCoreTests/ConnectionTrackerTests.swift).

- `EndpointRegistry` (MIDIService.swift) keeps endpoints in first-seen order:
  a new id appends, a reappearance updates the info in place without
  reordering, and removing an unknown id is a no-op. `MIDIEndpointInfo`
  renders the CoreMIDI object id as a String so the type is CoreMIDI-free and
  unit-testable anywhere. Pinned directly — isolated from
  `PortSelector`'s qualification logic — by
  `testEndpointAppearedAppendsInFirstSeenOrder`,
  `testEndpointAppearedUpdatesExistingInPlace`,
  `testEndpointDisappearedRemovesEndpoint`, and
  `testEndpointDisappearedUnknownIdIsNoOp`
  (Tests/DrumPadCoreTests/MIDIServiceTests.swift).

## DiscoveryState + PortSelection (Sources/DrumPadCore/DiscoveryState.swift, PortSelection.swift)

- `NoteCollector` records distinct struck notes ascending, deduplicated, with
  no cap (qualification at 16 is PortSelector's rule, not the collector's):
  velocity-0 releases and notes outside MIDI range 0–127 are ignored, so they
  never occupy a distinct-note slot. Pinned by
  `collectorSortsNotesAscendingNotArrivalOrder`, `collectorDeduplicatesRepeatedNotes`,
  `collectorIgnoresVelocityZeroReleases`, `collectorIgnoresNotesOutsideMIDIRange`,
  `collectorIsUnboundedBeyondPadCount`,
  `storeIgnoresReleasesTowardQualificationCount`,
  `storeIgnoresOutOfRangeNotesTowardQualification`
  (Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift). The store-level
  endpoint-lifecycle guarantees (first-seen order, reappearance in place,
  dormancy, boundedness) are pinned by the same file; see the PadSession
  endpoint lifecycle section above.

- `PortSelector.padNoteRange(from:)` anchors the pad-note range at the FIRST
  connection (first-seen order) holding ≥16 distinct notes with a fully
  populated 16-consecutive-note window, returning nil when no connection holds
  such a window; `select(from:)` keeps the connections with ≥16 distinct
  in-range notes in first-seen order, falls back to ALL connections when none
  qualify, and returns empty for empty input; it counts distinct notes, not
  duplicates. `MIDIFilter.isPadNote` accepts only a velocity > 0, in-range
  (0–127), mapped note. Pinned by `testPadNoteRangeAnchorsAtFirstConnectionWith16DistinctNotes`,
  `testPadNoteRangeSkipsShorterConnectionAndUsesFirstQualifier`,
  `testPadNoteRangeIsNilWhenNoConnectionHolds16DistinctNotes`,
  `testPadNoteRangeCountsDistinctNotesNotDuplicates`,
  `testPadNoteRangeIgnoresStrayNoteBelowThePadSet`,
  `testSelectPrefersPadRangePortOverOutOfRangeJunkPort`,
  `testMixedPadPlusExtraSetStillQualifiesAndJunkPortIsExcluded`,
  `testStrayLowNoteDoesNotCostThePadPortItsPreference`,
  `testScatteredAnchorThatDoesNotFillRangeFallsBackToAll`,
  `testSelectPrefersQualifyingConnectionsInFirstSeenOrder`,
  `testSelectFallsBackToAllWhenNoneQualify`, `testSelectWithEmptyInputReturnsEmpty`,
  `testSelectQualifiesOnDistinctNotesNotDuplicates`, `testIsPadNoteRejectsVelocityZero`,
  `testIsPadNoteRejectsUnmappedNote`, `testIsPadNoteAcceptsMappedNoteWithVelocity`,
  `testIsPadNoteAcceptsMappedNoteWithLowVelocity`, `testIsPadNoteRejectsNotesOutsideMIDIRange`
  (Tests/DrumPadCoreTests/PortSelectionTests.swift).

## KitAssignment + KitPalette (Sources/DrumPadCore/KitAssignment.swift, KitPalette.swift)

- `KitAssignment.defaultKit` maps pads 0–15 in `KitSound.allCases` order
  (pad 0 kick, pad 15 animal blip) and carries the name "DrumPad Kit"; init
  validates the mapping (rejects empty, 15-entry, negative, or ≥16 keys)
  regardless of name. `sound(forPad:)` returns nil outside `PadLayout.padRange`.
  `remapped(note:toPad:)` overrides a single pad without mutating the original
  and returns nil for out-of-range keys. Pinned by `testDefaultKitPad0IsKick`,
  `testDefaultKitPad15IsAnimalBlip`, `testDefaultKitAllPadsMatchAllCases`,
  `testDefaultKitNameIsDrumPadKit`, `testInitRejectsMappingWith15Entries`,
  `testInitRejectsMappingWithKey16`, `testInitRejectsMappingWithNegativeKey`,
  `testSoundForPadReturnsNilForNegativeIndex`, `testSoundForPadReturnsNilForIndex16`,
  `testRemappedOverridesSinglePad`, `testRemappedDoesNotMutateOriginal`,
  `testRemappedReturnsNilForOutOfRangeKey` (Tests/DrumPadCoreTests/KitAssignmentTests.swift).

- `KitPalette.hue(for:)` maps each `KitSound` to a distinct hue inside
  0..<1, successive sounds advancing by an even 1/16 step modulo one, stable
  across calls. Pinned by `testHueIsInsideUnitIntervalForAllSounds`,
  `testHuesArePairwiseDistinct`, `testSuccessiveSoundsAdvanceByEvenStepModuloOne`,
  `testHueIsStableAcrossCalls` (Tests/DrumPadCoreTests/KitPaletteTests.swift).

- The asset generators' hand mirrors (`Tools/make_app_icon.swift`,
  `Tools/make_launch_screen.swift` — plain scripts that cannot import
  DrumPadCore) are pinned: each script's `let padCount` / `let saturation` /
  `let brightness` declarations must equal `KitSound.allCases.count`,
  `KitPalette.saturation`, `KitPalette.brightness`, and each must still carry
  the hue-formula line `Double(index) / Double(padCount)`. Drift fails
  `swift test` instead of shipping stale colors. Each script also anchors its
  output directory to the script's own location (`URL(fileURLWithPath:
  #filePath)` → repo root) rather than the working directory, so
  `swift Tools/<script>` works from any cwd and cannot create a stray asset
  tree. Pinned by `AssetGeneratorMirrorTests` (Tests/DrumPadAppTests).

## RemapPersistence (Sources/DrumPadCore/RemapPersistence.swift)

- `RemapPersistence.encode`/`decode` round-trip the bindings dictionary, and
  `decodeBindingData` is the load gate: malformed data, a wrong JSON shape,
  out-of-pad-range values, negative note keys, and notes above the MIDI range
  are rejected (nil or throw) rather than loaded as a corrupt mapping. Pinned
  by `testEncodeDecodeRoundTrip`, `testDecodeMalformedDataReturnsNil`,
  `testEncodeDecodeEmptyBindingsRoundTrip`, `testDecodeWrongJSONShapeReturnsNil`,
  `testDecodeBindingDataRoundTripValid`,
  `testDecodeBindingDataCorruptedFileThrowsInsteadOfSilentlyResetting`,
  `testDecodeBindingDataRejectsOutOfPadRangeValues`,
  `testDecodeBindingDataRejectsNegativeNoteKeys`,
  `testDecodeBindingDataRejectsNotesAboveMIDIRange`
  (Tests/DrumPadCoreTests/RemapPersistenceTests.swift).

## RecordingGesture (Sources/DrumPadApp/RecordingGesture.swift)

- The app-layer gesture owns the mic-capture and permission seams and routes
  the `RecordAction` stream from `RecordingSession`: a fresh press is a
  pending long-press, the 0.6 s threshold (`RecordingSession.longPressThreshold`)
  arms the recording, a release before the threshold cancels without capture,
  the 8 s auto-cap (`RecordingSession.autoCapSeconds`) stops and commits
  without release, and a committed buffer swaps in as the pad's audio override
  through the `onOverrideCommit` callback while `onRecordingPadChange`
  republishes the mirror. A failed `mic.start()` ends the gesture with no
  commit (the pad keeps its kit sound) but is REPORTED, not swallowed: the
  capture never began, yet the child held the pad and spoke for a recording
  that cannot exist, so the gesture raises `AppState.lastCaptureFailed` via
  the same `onCaptureFailure` callback the thrown-`stop()` and pool-rejected
  paths use — the callback carries the failed pad, and `AppState` announces
  `recordingFailed` ("Recording Pad N failed — that pad still plays its
  original sound") through the VoiceOver seam — cleared when a new gesture
  arms or a later recording commits, and surfaced as the failed-recording row
  (pinned by
  `testCaptureStartFailureEndsGestureWithoutCommit` below). A THROWN `mic.stop()` (finalization
  failed — not "nothing recorded"; the real `AVMicCapture` backend throws this for every
  read-back failure — missing, corrupt, empty, or unconvertible capture file, never returning
  nil, which the gesture would discard silently) also ends the gesture with no commit but
  is reported: `AppState.lastCaptureFailed` is set via the gesture's
  `onCaptureFailure` callback, cleared when a new gesture arms or a later
  recording commits, and surfaces as the GrownUpsSheet Recordings-section
  failed-recording row (`GrownUpsSheet.captureFailedRow(captureFailed:)`,
  pinned below). A capture buffer the pool REJECTS (corrupt, non-finite, or
  over-length samples — a glitchy mic backend's output) is reported the same
  way: the gesture routes the `applyRecordingOverride` throw to
  `onCaptureFailure` instead of swallowing it, so the loss is never silent.
  A throw landing while a newer gesture is armed
  republishes that newer pad and keeps the flag until the newer outcome;
  a background abort's discarded capture never flags (nothing was lost).
  Pinned by
  `testArmThenReleaseCommitsNormalizedOverrideAndSwapsAudio`,
  `testReleaseBeforeThresholdCancelsWithoutCapture`,
  `testAutoCapStopsAndCommitsWithoutRelease`,
  `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`,
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`,
  `testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
  `testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`,
  `testRejectedLateCommitRepublishesTheNewerPadAndKeepsTheFlag`,
  `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure`
  (Tests/DrumPadAppTests/AppStateRecordTests.swift) and at the session by
  `testLongPressThresholdBoundary`, `testAutoCapStopsRecording`
  (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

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
  raises via `AppState.noteMIDIStartFailure()` and clears on a successful
  foreground retry (see the MIDILink section above). Pinned by
  `testMIDIStartFailedRowOnlyWhenFlagRaised`
  (Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift).
  The Remap row's title is likewise pure static
  wording through `GrownUpsSheet.remapRowTitle(learningPad:)`: "Start remap"
  while no pad is armed, "Stop learning" while one is. Both wordings are
  pinned by `GrownUpsSheetWordingTests.swift` (Tests/DrumPadAppTests/).
  No host-side SwiftUI test exists;
  the underlying state contracts are pinned by the AppState sections above
  (learn-mode consumption, `clearRemap` persistence, `restorePadSounds`,
  volume clamping) —
  the gate itself is verified on a device.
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
  (`RootViewStatusTests.swift`).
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
  the arm/stop contracts it calls are pinned by `AppStateRecordTests` and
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift).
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
- Every decoded MIDI event and every endpoint appearance/removal mirrors to
  os_log (subsystem `com.drumpad.DrumPadApp`, category `MIDI`) through the
  injected `MIDIDiagnostics` seam (`Sources/DrumPadApp/MIDIDiagnostics.swift`,
  `SilentMIDIDiagnostics` default, `OSLogMIDIDiagnostics` from `launch`),
  while the sheet's Controller activity monitor stays capped, newest-first,
  and in-memory. Pinned by
  Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift (event mirror fields,
  endpoint lifecycle calls, event-after-disappearance, default silence, and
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift). An audio interruption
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
  (Tests/DrumPadAppTests/AppStateRecordTests.swift).
- The user-facing privacy and hardware promises are pure statics on the
  views so a quiet copy edit cannot weaken them: `RootView.micPromptTitle`
  and `RootView.micPromptMessage` (the mic pre-prompt alert, which must keep
  "Nothing is saved or shared."), `HowToConnectView.helpTitle` and its three
  step lines (pair "from inside DrumPad — never pair it in iOS Settings" —
  the Settings recovery step, and the USB-C "works with no setup" fallback; the
  GrownUpsSheet help button reads `HowToConnectView.helpTitle`), and
  `GrownUpsSheet.emptyActivityRow` / `GrownUpsSheet.memoryOnlyLine` (the
  in-memory read-out — recordings "vanish when the app restarts"). The
  "Allow"/"Don't Allow" buttons stay inline (system chrome, not a promise).
  Pinned by `PrivacyPromiseWordingTests.swift`
  (Tests/DrumPadAppTests/).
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

## App persistence seams (Sources/DrumPadApp/RemapStore.swift, VolumeStore.swift, HapticsStore.swift)

- `RemapStore.swift`, `VolumeStore.swift`, and `HapticsStore.swift` are protocol seams like
  `PadAudio`/`MicCapture`: `UserDefaultsRemapStore` (suite `"drumpadapp"`,
  key `"remapBindings"`), `UserDefaultsVolumeStore` (suite `"drumpadapp"`,
  key `"masterVolume"`), and `UserDefaultsHapticsStore` (suite `"drumpadapp"`,
  key `"hapticsEnabled"`) are the real backends; `NoRemapStore`/`NoVolumeStore`/`NoHapticsStore`
  are the tests/previews defaults (nil load, no-op save). Their round-trip,
  missing-vs-zero, and clamping contracts are pinned under the AppState
  remap-persistence, master-volume, and haptics-gate bullets above
  (Tests/DrumPadAppTests/AppStateRemapTests.swift, AppStateVolumeTests.swift, AppStateHapticsTests.swift).

## Coverage index (every source file, 2026-12-09 sweep)

Every file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` is named
somewhere above: Error descriptions (PadErrors.swift), RecordingSession
(RecordingSession.swift), VoicePool (VoicePool.swift), GridSessionState
(GridSessionState.swift), PadSession (PadSession.swift), PadMapper
(PadMapper.swift), AppState (AppState.swift — including the AudioPlayback.swift
audio seam, the AudioBringUp.swift
bring-up seam, the AudioInterruptionRecovery.swift interruption-recovery seam,
the AudioSessionConfig.swift session seam, the MicCapture.swift
capture seam, the MicPermission.swift permission seam, the BluetoothStatus.swift Bluetooth
seam, the PadHaptics.swift haptics seam, the
DualTransportEchoGuard.swift dual-transport echo-dedup seam,
the MIDIDiagnostics.swift diagnostics seam, and the
VolumeStore.swift/RemapStore.swift/HapticsStore.swift persistence seams), MIDIPacketParser
(MIDIPacketParser.swift), MIDILink (MIDILink.swift), ScreenAwake
(ScreenAwake.swift), SynthKit/SynthKitDrums/SynthKitFun/SynthPrimitives/
SynthSampleRate, SplitMix64, PadLayout, ConnectionTracker, MIDIService,
DiscoveryState, PortSelection, KitAssignment, KitPalette, RemapPersistence,
RecordingGesture, RootView, GrownUpsSheet, MIDIActivityLog
(MIDIActivityLog.swift), DrumPadApp (their own sections
above).
