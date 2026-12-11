# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A committed recording plays at the right speed whatever rate the mic route wrote (planned 2026-12-10 by the plan role)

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
