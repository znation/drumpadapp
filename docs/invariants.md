# Invariants

Pinned guarantees per subsystem, with the tests that hold each one. Update the matching file in
the same commit when a merge changes a guarantee. This file is the index of the invariants
corpus: the four oversized subsystem clusters live in their own sibling files — linked below —
and every other section stays inline here. `Tests/DrumPadAppTests/InvariantsIndexTests.swift`
pins the split: every `docs/invariants*.md` file is accounted for in the Index, every `## `
section title lives in exactly one file across the set, and every file stays under 700 lines.

## Index

- Error descriptions (all six DrumPadCore error enums, plus the app-layer mic error)
- RecordingSession (record-gesture state machine)
- VoicePool (16-voice playback pool)
- GridSessionState (flash state)
- [PadSession (event-routing core)](invariants-padsession.md)
- [PadSession record integration](invariants-padsession.md)
- [PadSession endpoint lifecycle](invariants-padsession.md)
- [PadSession remap persistence](invariants-padsession.md)
- PadMapper (note → pad mapping)
- [AppState (app-target state bridge)](invariants-appstate.md)
- [App service seams (Sources/DrumPadApp/AudioPlayback.swift, AudioSessionConfig.swift, ScreenAwake.swift, PadPressTracker.swift)](invariants-appseams.md)
- MIDIPacketParser (pure byte-stream decoding)
- MIDILink (CoreMIDI glue, byte extraction pinned)
- Synthesis (Sources/DrumPadCore/SynthKit.swift, SynthKitDrums.swift, SynthKitFun.swift, SynthPrimitives.swift, SynthSampleRate.swift)
- SplitMix64 (Sources/DrumPadCore/SplitMix64.swift)
- PadLayout (Sources/DrumPadCore/PadLayout.swift)
- ConnectionTracker + MIDIService (Sources/DrumPadCore/ConnectionTracker.swift, MIDIService.swift)
- DiscoveryState + PortSelection (Sources/DrumPadCore/DiscoveryState.swift, PortSelection.swift)
- KitAssignment + KitPalette (Sources/DrumPadCore/KitAssignment.swift, KitPalette.swift)
- RemapPersistence (Sources/DrumPadCore/RemapPersistence.swift)
- RecordingGesture (Sources/DrumPadApp/RecordingGesture.swift)
- [RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch (Sources/DrumPadApp/RootView.swift, RootViewWording.swift, GrownUpsSheet.swift, GrownUpsSheetWording.swift, DrumPadApp.swift, AppStateLaunch.swift)](invariants-app-layer.md)
- App persistence seams (Sources/DrumPadApp/RemapStore.swift, VolumeStore.swift, HapticsStore.swift)
- Coverage index (every source file)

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
  `testRecordAndRecordTickWithInvalidPadReturnNil` (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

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
  (Tests/DrumPadCoreTests/PadSessionRecordTests.swift).

## VoicePool (16-voice playback pool)

- `VoicePool.init` never builds a half-populated pool: it throws `VoicePoolError.padOutOfRange`
  for any `kitAssignment` key outside 0–15 (before rendering any buffer), rather than silently
  skipping the key and leaving that pad permanently voiceless. An empty assignment is accepted:
  every pad simply has no kit voice.
  Pinned by: `testInitThrowsForOutOfRangePadKey`, `testInitThrowsForNegativePadKey`,
  `testInitAcceptsEmptyAssignment` (Tests/DrumPadCoreTests/VoicePoolTests.swift).

- The override buffer cap is `Int(8.0 * sampleRate)` — `VoicePool.maxDurationSeconds`
  derives from `RecordingSession.autoCapSeconds`, the single definition of the
  8-second product limit (PLAN.md §8), so the gesture's auto-cap and the buffer
  cap cannot drift — truncated to whole samples, not rounded: a buffer of exactly
  that many samples is accepted and one sample more is rejected with
  `.bufferTooLong(samples:cap:)` carrying the truncated cap. Pinned at 48000 Hz
  (exact product) by `testSetOverrideThrowsBufferTooLong` /
  `testSetOverrideAcceptsExactlyEightSeconds`, and at a rate with a fractional
  product (44100.1 Hz → 352800.8 → cap 352800) by
  `testBufferCapTruncatesFractionalEightSecondProduct`
  (Tests/DrumPadCoreTests/VoicePoolTests.swift); the shared definition is pinned
  by `testMaxDurationSecondsDerivesFromAutoCap`
  (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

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
  (Tests/DrumPadCoreTests/PadSessionStrikeTests.swift), `testAutoMapObservedCountMirrorsDiscoveryProgress`
  and `testClearRemapWithEmptyNoteStoreStaysUnmapped`
  (Tests/DrumPadAppTests/).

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
- The two C callbacks `start()` installs decode their refCons through the one
  shared `link(from:)` helper: the notify callback hops to the main actor and
  runs `rescan()` (CoreMIDI's only topology-change signal — the Bluetooth
  reconnect path), the read callback decodes the connection's
  `SourceIdentity` refCon and delivers the packet list under that identity,
  and a null refCon is a no-op in both (the guard is the only thing between
  CoreMIDI and a decode of a null pointer). Pinned by `MIDILinkTests` (the
  installed procs fired through the backend seam: notify triggers one more
  enumeration; read delivers under the decoded identity's name and maps;
  null refCons schedule nothing).
- A refused `MIDILink.start()` is reported, not swallowed: `start()` fires
  `onStartFailure` with the refused call's `OSStatus` on both failure paths
  (before returning; the client ref stays 0, so the link stays inert and
  retryable). `AppState` raises `midiStartFailed` from that hook
  (`noteMIDIStartFailure(status:)`, idempotent), the grown-ups sheet names it
  (`GrownUpsSheet.midiStartFailedRow`, rendered above the Bluetooth blocker
  row while the flag is raised), the main screen mirrors the cause with its
  own wording (`RootView.midiStartFailedNote`, see the RootView section in
  docs/invariants-app-layer.md), and every `.active` scene transition retries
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
  endpoint lifecycle section in docs/invariants-padsession.md.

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
  tree. Pinned by `AssetGeneratorMirrorTests` (Tests/DrumPadAppTests). The
  checked-in asset files themselves are pinned by `AssetFreshnessTests`
  (Tests/DrumPadAppTests): each generator runs from a temp copy (output
  anchors to its own `#filePath`, so the repo is never written) and every
  generated file must match its checked-in counterpart — `Contents.json`
  byte-for-byte, PNGs by decoded pixels — so any rendering-code drift fails
  `swift test` with the regeneration command in the failure text.

- The third plain script under `Tools/`, `Tools/m0_capture_report.swift`,
  parses a raw M0 capture log (the four line formats pinned in
  `Sources/DrumPadApp/MIDIDiagnostics.swift`) into the §5 result data of
  `docs/m0-capture.md`. Pinned by `M0CaptureReportTests`
  (Tests/DrumPadAppTests/M0CaptureReportTests.swift) and co-pinned by
  `M0LogFormatAgreementTests`
  (Tests/DrumPadAppTests/M0LogFormatAgreementTests.swift), which fails when
  the logger, its capture-filter declaration, the runbook table, and the tool scan substrings drift apart.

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
  read-back failure — missing, corrupt, empty, truncated mid-data, or unconvertible capture
  file, never returning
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
  `testReleaseBeforeThresholdCancelsWithoutCapture`, and
  `testAutoCapStopsAndCommitsWithoutRelease`
  (Tests/DrumPadAppTests/AppStateRecordGestureTests.swift); by
  `testCaptureStartFailureEndsGestureWithoutCommit`,
  `testOversizedCaptureBufferEndsGestureWithoutCommit`,
  `testNonFiniteCaptureBufferEndsGestureWithoutCommit`,
  `testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
  `testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`,
  `testRejectedLateCommitRepublishesTheNewerPadAndKeepsTheFlag`, and
  `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure`
  (Tests/DrumPadAppTests/AppStateRecordCaptureTests.swift) and at the session by
  `testLongPressThresholdBoundary`, `testAutoCapStopsRecording`
  (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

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

## Coverage index (every source file)

Every file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` is named
somewhere above: Error descriptions (PadErrors.swift), RecordingSession
(RecordingSession.swift), VoicePool (VoicePool.swift), GridSessionState
(GridSessionState.swift), PadSession (PadSession.swift), PadMapper
(PadMapper.swift), AppState (AppState.swift — the stored state, init,
launch, sync(), and audio forwarders — plus the AppState+Routing.swift
routing extension, the AppState+Recording.swift record-gesture extension,
and the AppState+GrownUps.swift grown-ups-controls extension; including
the AudioPlayback.swift
audio seam, the AudioBringUp.swift
bring-up seam, the AudioInterruptionRecovery.swift interruption-recovery seam,
the AudioSessionConfig.swift session seam, the MicCapture.swift
capture seam, the MicPermission.swift permission seam, the BluetoothStatus.swift Bluetooth
seam, the PadHaptics.swift haptics seam, the
DualTransportEchoGuard.swift dual-transport echo-dedup seam,
the MIDIDiagnostics.swift diagnostics seam, and the
VolumeStore.swift/RemapStore.swift/HapticsStore.swift persistence seams), MIDIPacketParser
(MIDIPacketParser.swift), MIDIVelocity (MIDIVelocity.swift), MIDILink (MIDILink.swift), ScreenAwake
(ScreenAwake.swift), SynthKit/SynthKitDrums/SynthKitFun/SynthPrimitives/
SynthSampleRate, SplitMix64, PadLayout, ConnectionTracker, MIDIService,
DiscoveryState, PortSelection, KitAssignment, KitPalette, RemapPersistence,
RecordingGesture, RootView, GrownUpsSheet, MIDIActivityLog
(MIDIActivityLog.swift), DrumPadApp (their own sections
above). The remaining app-module files are named here: KitSound
(KitSound.swift), MIDINote (MIDINote.swift),
AccessibilityAnnouncer (AccessibilityAnnouncer.swift),
AppStateLaunch (AppStateLaunch.swift), AppVersion
(AppVersion.swift), GrownUpsSheetWording
(GrownUpsSheetWording.swift), PadPressTracker
(PadPressTracker.swift), RecordPromptGate
(RecordPromptGate.swift), RootViewWording
(RootViewWording.swift), and PadDisplay (PadDisplay.swift).
CoverageIndexTests pins this list: a source
file the section does not name fails the test.
