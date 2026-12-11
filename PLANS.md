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

**Needs review 2026-12-11 by feature: plan defect — measured: acceptance criterion 1's "all ≈0.5 within 1e-3" is unachievable through AVAudioConverter on this host.** A standalone probe (16,000 Hz CAF, 16,000 frames of the constant 0.5, converted to 48,000 Hz) returns exactly 48,000 samples but the resampler's edge transients deviate on the first and last ~27 samples — max deviation 0.334 (tail 0.166, head 0.475); the interior (skipping 1024 samples per end) is clean to 1e-5 (min 0.4999907, max 0.4999983, mean 0.500000). Every probed rate pair (16k↔48k, 44.1k→48k, 48k→44.1k) shows the same edge behavior, so the whole-buffer 1e-3 constant check fails on ~54 edge samples regardless of implementation. Two further measurements bear on the approach: `AVAudioConverter.convert(to:from:)` (the single-shot variant) throws -50 paramErr on this host, and `AVAudioFile.read(into:)` short-reads — a single read of a 16,000-frame file returns only 15,360 frames (trailing partial packet lost) unless read in a loop of ≤4096-frame chunks — so any reworked criterion should (a) exclude or loosen the resampled buffer's edges (or pin the mean), and (b) specify a chunked read loop for the read-back. The conversion approach itself measures sound: sample count scales exactly by the rate ratio and interior values are faithful.

**Goal.** PLAN.md §8: capture is "mono, 48 kHz" and the recording "plays immediately from that pad." Today `AVMicCapture.stop()` (Sources/DrumPadApp/MicCapture.swift) reads the capture file back at the **file's** sample rate (`AVMicCapture.samples(from:)` builds the read format from `file.fileFormat.sampleRate`) but truncates with `Int(VoicePool.maxDurationSeconds * sampleRate)` — the **session** rate — and commits the samples as-is. `AVAudioRecorder`'s `AVSampleRateKey` is a request, not a guarantee: under `.playAndRecord` (Sources/DrumPadApp/AudioSessionConfig.swift) a connected Bluetooth headset can force the input route to 8/16 kHz, so the file's rate can differ from the session's 48 kHz. Then the 8 s cap counts samples at the wrong rate, and `AudioPlayback` (which schedules the committed buffer in the session-rate format) plays the recording stretched — a 16 kHz capture sounds three times too fast and roughly 19 semitones too high. Convert the read-back samples to the session rate before the cap, so the committed buffer is always session-rate samples.

**Approach.** Add one pure static read path in `AVMicCapture`: `samples(from fileURL: URL, targetSampleRate: Double) -> [Float]?` that opens the file as today, and when `file.fileFormat.sampleRate != targetSampleRate` converts through `AVAudioConverter` (standard framework, no new dependency — the same AVFoundation the file already imports) to a mono float32 format at `targetSampleRate`, then applies the existing max-duration truncation **after** conversion so the cap `Int(VoicePool.maxDurationSeconds * targetSampleRate)` counts session-rate samples. `stop()` calls it with `self.sampleRate` in place of the current `samples(from:)` + inline truncation; the existing `samples(from:)` stays (its defer-delete contract and the existing tests keep working) or becomes a thin wrapper reading at the file's own rate — the implementer's choice, as long as no behavior the current tests pin changes. Conversion failure (converter throws) returns nil, the same contract as an unreadable file: the gesture's commit path already treats nil as "no capture" and discards, so a failed conversion degrades to no recording, never to a wrong-speed one.

**Files touched.** Sources/DrumPadApp/MicCapture.swift, Tests/DrumPadAppTests/MicCaptureTests.swift, docs/invariants.md (the `AVMicCapture` backend bullet in the AppState section: the read-back is converted to the session rate before the cap, naming the pinning test).

**Acceptance criteria.**

1. A capture file written at 16,000 Hz holding 16,000 frames of the constant 0.5, read through the new path with `targetSampleRate: 48_000`, returns 48,000 samples (±1 for converter rounding) all ≈0.5 within 1e-3 — a constant signal survives resampling as the same constant, and the count scales by the rate ratio. Pinned as a new test in MicCaptureTests (e.g. `testSamplesConvertFromAForeignRateToTheTargetRate`).
2. A file written at the target rate round-trips unchanged: the existing `testSamplesRoundTripMatchesWrittenSequenceAndDeletesFile` keeps passing against the new path (or the wrapper), and the file is still deleted by the call.
3. The cap counts session-rate samples: a 44,100 Hz file with 400,000 frames (≈9.07 s) read with `targetSampleRate: 48_000` and the 8 s max duration returns exactly `Int(8.0 * 48_000)` = 384,000 samples — truncation happens after conversion, in session-rate units. The existing `testTruncationCapMatchesVoicePoolConstant` arithmetic stays valid.
4. A conversion that cannot proceed (e.g. target rate 0 or a format the converter rejects) returns nil and still deletes the temp file — the gesture sees "no capture" and discards, so nothing wrong-speed is ever committed.
5. `swift build` and `swift test` pass; the AppState section's mic-seam bullet in docs/invariants.md states the conversion guarantee and names the pinning test.

## Done
