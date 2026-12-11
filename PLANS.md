# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### An audio interruption ends an in-flight record gesture (planned 2026-12-11 by the plan role)

**Goal.** An iOS audio interruption (Siri, a call, an alarm) takes the microphone and
stops `AVAudioRecorder`, but nothing tells the record gesture: the pad keeps its red
pulse and the countdown keeps ticking (`tickRecordGesture()` runs from the launch
ticker), and on release the gesture commits whatever truncated/empty buffer the dead
recorder left — or flags a capture failure the child never caused. The shipped
`BackgroundRecordAbort` / `ForegroundRecordAbort` modifiers (`Sources/DrumPadApp/DrumPadApp.swift`)
end a gesture on scene-phase changes only; an interruption that leaves the app in the
foreground (Siri over the grid, a call on another device) slips past both. The
interruption seam already exists and parses the notification platform-free
(`SystemAudioInterruptionRecovery.handleInterruption(userInfo:)`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift`), but it acts only on an ENDED
interruption carrying `.shouldResume` (playback restart); a BEGAN interruption does
nothing to the gesture. The brief's privacy promise covers this: a recording the child
did not mean to keep running must not survive an event the system took from them.

**Approach.** Teach the existing recovery seam about record gestures — no new observer,
no new notification plumbing:

1. `Sources/DrumPadApp/AudioInterruptionRecovery.swift` — extend
   `SystemAudioInterruptionRecovery`: add a `typeBegan = 1` constant next to
   `typeEnded`, and give the class an injectable began-handler
   (`var onInterruptionBegan: (@MainActor () async -> Void)?`, default nil). In
   `handleInterruption(userInfo:)`, a payload whose type is BEGAN invokes the handler
   (via a `Task`, matching the ticker's main-actor hop) and still performs no playback
   restart; the ended/`.shouldResume` restart path and the malformed/missing-payload
   no-ops are unchanged. `NoAudioInterruptionRecovery` stays a no-op (no handler exists
   to fire), and the `AudioInterruptionRecovering` protocol grows only the optional
   handler hook if the launch wiring needs it — prefer keeping the protocol unchanged
   and having `AppState.launch` configure the concrete `SystemAudioInterruptionRecovery`
   when it builds the default factory result, so tests and macOS hosts keep the no-op.
2. `Sources/DrumPadApp/AppState.swift` — in `launch`, after
   `audioInterruptionRecovery.startObserving(on: playback)`, set the handler on the
   system recovery instance (when it is one — a downcast, so tests, previews, and
   macOS hosts keep the no-op and the protocol stays unchanged) to call
   `await state.abortRecordGesture()`, capturing the state **weakly** (`[weak state]`):
   the recovery object is retained by `state.audioInterruptionRecovery`, so a strong
   capture would close a state↔recovery retain cycle. The handler routes to the
   already-pinned abort path: the armed capture is disarmed and stopped with its
   buffer discarded (never committed), the pending candidate clears, `recordingPad` and
   `recordingSecondsRemaining` clear, and the session is left idle. An interruption with
   no gesture in flight is the pinned idle no-op. Do NOT route through
   `session.release()`/`.stopped` (that branch commits `mic.stop()`'s buffer — the
   abort-vs-release distinction is a pinned invariant).
3. `Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift` — pin the parsing and
   the handler: a BEGAN payload (`"AVAudioSessionInterruptionType": 1`) invokes the
   handler exactly once and restarts nothing; an ENDED-with-`.shouldResume` payload
   restarts and does NOT invoke the handler; a missing/malformed payload invokes
   nothing; the default (nil) handler makes a BEGAN payload a no-op. Handler invocation
   is observable host-side (the parsing is platform-free, like the existing restart
   tests); the `Task` hop is pinned by awaiting the handler's continuation in the test.
4. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — pin the end-to-end guarantee at
   the gesture level using the existing `makeKit`/`longPress` helpers: after an armed
   recording on pad 3 (`mic.startCalls == 1`), invoking the same abort the interruption
   handler calls (`await state.abortRecordGesture()`) discards the capture exactly like
   the shipped background abort — `recordingPad`/`recordingSecondsRemaining` nil,
   `mic.stopCalls == 1`, `audio.replaceCalls` empty — and a fresh long-press arms and
   commits normally afterwards. (The launch-wiring half stays host-untested like the
   scenePhase glue, pinned instead by the recovery-handler tests above.)
5. `docs/invariants.md` — extend the "A record gesture never outlives the foreground"
   bullet (and the interruption/recovery bullet in the Audio seam section) to pin that
   a BEGAN audio interruption ends any in-flight gesture through the same
   `abortRecordGesture()` path, naming the new tests.

**Files touched.** `Sources/DrumPadApp/AudioInterruptionRecovery.swift`,
`Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.
`Package.swift` untouched; `MicCapture.swift` untouched (the pending mic-resampling
plan owns that file — this plan must not edit it).

**Acceptance criteria.**

1. Given a BEGAN interruption payload, `handleInterruption` invokes the injected
   handler exactly once and calls `restartIfStopped()` zero times; given an
   ENDED-with-`.shouldResume` payload it restarts exactly once and invokes the handler
   zero times; given nil/malformed payloads it does neither (pinned in
   `AudioInterruptionRecoveryTests`).
2. Given a discovered session with an armed recording on pad 3, the abort the
   interruption handler performs leaves `recordingPad` and `recordingSecondsRemaining`
   nil, stops the mic exactly once, commits no override (`audio.replaceCalls` empty),
   and a fresh long-press on another pad afterwards arms and commits normally
   (pinned in `AppStateRecordTests`).
3. An interruption with no gesture in flight changes nothing observable: no mic stop,
   no mirror change, no audio call (the existing `testAbortOnIdleSessionIsANoOp`
   covers the abort half; the nil-handler BEGAN test covers the seam half).
4. Every existing record-lifecycle and interruption-recovery test passes unchanged
   (the ended/`.shouldResume` restart path and the release-commit path are untouched).
5. `docs/invariants.md`'s extended bullets name the pinning tests, and `swift build`
   passes.

### A committed recording plays at the right speed whatever rate the mic route wrote (planned 2026-12-10 by the plan role)

**Goal.** PLAN.md §8: capture is "mono, 48 kHz" and the recording "plays immediately from that pad." Today `AVMicCapture.stop()` (Sources/DrumPadApp/MicCapture.swift) reads the capture file back at the **file's** sample rate (`AVMicCapture.samples(from:)` builds the read format from `file.fileFormat.sampleRate`) but truncates with `Int(VoicePool.maxDurationSeconds * sampleRate)` — the **session** rate — and commits the samples as-is. `AVAudioRecorder`'s `AVSampleRateKey` is a request, not a guarantee: under `.playAndRecord` (Sources/DrumPadApp/AudioSessionConfig.swift) a connected Bluetooth headset can force the input route to 8/16 kHz, so the file's rate can differ from the session's 48 kHz. Then the 8 s cap counts samples at the wrong rate, and `AudioPlayback` (which schedules the committed buffer in the session-rate format) plays the recording stretched — a 16 kHz capture sounds three times too fast and roughly 19 semitones too high. Convert the read-back samples to the session rate before the cap, so the committed buffer is always session-rate samples.

**Approach.** Factor the existing chunked read loop in `AVMicCapture.samples(from:)` (the ≤4096-frame-chunk read already on main, pinned by `testSamplesReadsAllTrailingFramesPastOneReadPacket`) into a private static helper that reads a whole file into `[Float]` at the file's own rate; `samples(from:)` keeps its exact contract by calling it. Add one new pure static path `samples(from fileURL: URL, targetSampleRate: Double) -> [Float]?` that reads through the same helper, and when `file.fileFormat.sampleRate != targetSampleRate` converts through `AVAudioConverter` (standard framework, no new dependency — the same AVFoundation the file already imports) to a mono float32 format at `targetSampleRate`. The conversion MUST use the streaming API `convert(toBuffer:fromBlock:error:)` — feeding the whole input in one from-block call with an output buffer pre-sized to `inputFrames × targetRate / fileRate` frames plus slack, and collecting until the converter reports done — because the single-shot `convert(to:from:)` variant throws -50 paramErr on this host (measured 2026-12-11); an implementation that reaches for it fails on the pinning test. Then the existing max-duration truncation applies **after** conversion, so the cap `Int(VoicePool.maxDurationSeconds * targetSampleRate)` counts session-rate samples. `stop()` calls the new path with `self.sampleRate` in place of the current `samples(from:)` + inline truncation. Both paths keep the defer-delete of the temp file and the nil-for-unreadable contract; conversion failure returns nil, and the gesture's commit path already treats nil as "no capture" and discards, so a failed conversion degrades to no recording, never to a wrong-speed one.

**Files touched.** Sources/DrumPadApp/MicCapture.swift, Tests/DrumPadAppTests/MicCaptureTests.swift, docs/invariants.md (the `AVMicCapture` backend bullet in the AppState section: the read-back is converted to the session rate before the cap, naming the pinning test).

**Acceptance criteria.**

1. A capture file written at 16,000 Hz holding 16,000 frames of the constant 0.5, read through the new path with `targetSampleRate: 48_000`, returns 48,000 samples (±1 for converter rounding) and every sample in the converted buffer's interior — indices 1024..<count−1024 — is ≈0.5 within 1e-3. A constant signal survives resampling as the same constant, the count scales by the rate ratio, and the full count proves the chunked read carries every trailing frame through the conversion (a short read would land near 46,080). The 1024-sample-per-end exclusion is measured, not cosmetic: a probe on this host (2026-12-11; 16 kHz→48 kHz constant 0.5) shows `AVAudioConverter` edge transients deviate by up to 0.334 across roughly the first and last 27 samples of any conversion — every probed rate pair behaves the same — while the interior past a 1024-per-end skip is faithful to 1e-5 or better, so a whole-buffer constant check is unachievable through this API by any implementation. Pinned as a new test in MicCaptureTests (e.g. `testSamplesConvertFromAForeignRateToTheTargetRate`).
2. A file written at the target rate round-trips unchanged: the existing `testSamplesRoundTripMatchesWrittenSequenceAndDeletesFile` keeps passing against `samples(from:)` unmodified (the helper refactor preserves its contract), and the file is still deleted by the call.
3. The cap counts session-rate samples: a 44,100 Hz file with 400,000 frames (≈9.07 s) read with `targetSampleRate: 48_000` and the 8 s max duration returns exactly `Int(8.0 * 48_000)` = 384,000 samples — truncation happens after conversion, in session-rate units. The existing `testTruncationCapMatchesVoicePoolConstant` arithmetic stays valid.
4. A conversion that cannot proceed (e.g. target rate 0 or a format the converter rejects) returns nil and still deletes the temp file — the gesture sees "no capture" and discards, so nothing wrong-speed is ever committed.
5. `swift build` and `swift test` pass; the AppState section's mic-seam bullet in docs/invariants.md states the conversion guarantee and names the pinning test.

### A preset/bank switch mid-session re-arms auto-map instead of silencing the grid (planned 2026-12-11 by the plan role)

**Goal.** The SMC-PAD's note numbers vary by preset/bank (PLAN.md §4: 1–16 in one
preset, 101–116 in another; §13 rates this a High risk), and the brief demands the
mapping be number-agnostic with zero-config auto-map. Today a mid-session bank switch
kills the grid until relaunch: `PadMapper.observe` ignores every note once
`isMapped` is true (`Sources/DrumPadCore/PadMapper.swift`), and `PadSession.handle`
step 2 drops any strike whose note is not in the mapped set (`MIDIFilter.isPadNote`
over the selected connections' notes, `Sources/DrumPadCore/PadSession.swift`) — the
child strikes pads, nothing sounds, and the status line still says "Ready". Grep finds
no re-arm/rediscoverty path anywhere in `Sources/` or the archives: every finished
plan maps presets at first launch, none recovers a switch.

**Approach.** Core-only — no app-layer change. The existing status-line mirror
(`AppState.isMapped`/`autoMapObservedCount` in `sync()`, `RootView.statusText`) already
flips back to "Listening for pads… n/16" whenever the session is unmapped, so recovery
is visible for free once the session re-enters discovery.

1. `Sources/DrumPadCore/PadMapper.swift` — add a re-arm seam: a `hasManualBindings:
   Bool` computed property (`!manuallyRemappedNotes.isEmpty`) and a
   `rearmForRediscoverty()` that clears `padForNote`, `noteForPad`, `observedNotes`,
   and sets `isMapped = false` (it must only ever run when there are no manual
   bindings — document that precondition; the caller gates on `hasManualBindings`).
2. `Sources/DrumPadCore/DiscoveryState.swift` — add `EndpointNoteStore.clearNotes(id:
   String)` clearing one collector's `notes` set while keeping the collector, its
   endpoint info, and its live marking (the reappearance-keeps-collector guarantee is
   untouched; only the stale bank's notes go).
3. `Sources/DrumPadCore/PadSession.swift` — in `handle`, on the path where the event
   was a strike (`velocity > 0`) with a valid in-range note that `MIDIFilter.isPadNote`
   rejects, while the mapper was mapped when the call started and
   `!mapper.hasManualBindings`: re-arm — call `store.clearNotes(id:)` for the event's
   endpoint, `mapper.rearmForRediscoverty()`, then `store.observe(event, from: endpoint)`
   again so the triggering strike occupies the first discovery slot — and return nil
   (discovery semantics: nothing triggers until mapping re-completes). Any other
   rejected note (release, out-of-range, or a session holding manual bindings) keeps
   today's silent drop. A grown-up who remapped keeps their bindings through a bank
   switch and must use the sheet's "Reset remap" to recover — deliberately, because
   silently discarding a saved grown-ups configuration is worse than a silent grid an
   adult can fix. `feedMapperUntilMapped()` then re-collects the new bank's notes as
   they are struck; the old notes are gone from the store, so the re-map cannot mix
   banks. A bank switch during an in-flight record gesture does not touch recording
   state — the gesture commits normally.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/DiscoveryState.swift`, `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (a new bullet in
the PadSession section: a bank switch re-arms discovery only for manual-binding-free
sessions, naming the pinning tests). `Package.swift` untouched; no app-layer file is
edited (the status line follows from the existing mirror).

**Acceptance criteria.**

1. **A bank switch recovers the grid.** A session auto-mapped on notes 1…16: a strike
   of note 20 (velocity 127) returns nil, `isMapped` flips to false, and
   `autoMapObservedCount` reads 1 (the triggering strike occupies the first slot).
   Strikes of the old notes (e.g. 5) now return nil. Strikes of 101…115 (15 more
   distinct notes) complete the re-map on the 16th distinct note; then strike 101
   routes to pad 1 and strike 115 to pad 15 (ascending order over [20, 101…115]:
   20→pad 0), and `isMapped` reads true again. Pinned as a new
   `PadSessionTests` test (e.g. `testBankSwitchStrikeReArmsDiscoveryAndReMapCompletes`).
2. **Manual bindings survive a bank switch.** After `remap(note: 3, toPad: 7)`, a
   strike of unmapped note 20 returns nil but does NOT re-arm: `isMapped` stays true,
   note 3 still routes to pad 7, and note 5 still routes to its auto-mapped pad.
   Pinned as a new test (e.g. `testBankSwitchDoesNotRearmWhenManualBindingsExist`).
3. **Only real strikes re-arm.** A velocity-0 release of note 20 and an out-of-range
   note 200 leave a mapped session untouched: `isMapped` stays true and old-note
   strikes still route (the existing release/out-of-range guards keep holding).
   Pinned as a new test (e.g. `testReleaseAndOutOfRangeNotesNeverRearm`).
4. **The switch clears only the triggering endpoint's stale notes.** With two
   endpoints observed, a re-arm strike from endpoint A empties A's collector except
   the re-observed triggering note, while endpoint B's collector still holds its
   notes (asserted through the store's `connections()`/`liveConnections()` surface in
   a core test). Pinned as a new test (e.g. `testRearmClearsOnlyTriggeringEndpointNotes`).
5. Every existing discovery, mapping, remap, and record-lifecycle test passes
   unchanged, and `swift build` and `swift test` pass.
6. `docs/invariants.md`'s new PadSession bullet states the re-arm guarantee and names
   the pinning tests from criteria 1–4.

## Done
