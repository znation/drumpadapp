// MicCaptureTests.swift — Acceptance tests for the real capture backend's
// file round-trip (recording plan part 2/2, criterion 1): a known [Float]
// sequence written to a temp file reads back through `AVMicCapture.samples(from:)`
// unchanged, the file is deleted by the call, and a missing or empty capture
// reports nil. The recorder itself needs hardware, so only the file path is
// pinned headlessly.

import AVFoundation
import DrumPadCore
import XCTest
@testable import DrumPadApp

final class MicCaptureTests: XCTestCase {
    /// Writes `samples` as mono float32 PCM to a unique temp CAF and returns
    /// the file URL.
    private func writeTempFile(_ samples: [Float], sampleRate: Double = 48_000) throws -> URL {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-test-\(UUID().uuidString).caf")
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                   sampleRate: sampleRate,
                                   channels: 1,
                                   interleaved: false)!
        let file = try AVAudioFile(forWriting: url,
                                   settings: [AVFormatIDKey: kAudioFormatLinearPCM,
                                              AVLinearPCMBitDepthKey: 32,
                                              AVLinearPCMIsFloatKey: true,
                                              AVLinearPCMIsNonInterleaved: true,
                                              // Without the key the file is
                                              // written at a default 8 kHz
                                              // whatever `sampleRate` says
                                              // (measured 2026-12-11), so a
                                              // "16 kHz" file would not be one.
                                              AVSampleRateKey: sampleRate])
        let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                          frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let channel = buffer.floatChannelData![0]
        for (i, sample) in samples.enumerated() {
            channel[i] = sample
        }
        try file.write(from: buffer)
        return url
    }

    /// Pins the shared failed-finalization contract: `samples(from:targetSampleRate:)`
    /// throws `.finalizationFailed` (never returns nil — the gesture reports a
    /// throw as a lost recording) and the call still deletes the capture file,
    /// so nothing wrong-speed or corrupt is ever committed AND the file is
    /// never persisted. The two tests that pin it differ only in how the bad
    /// file is made and the target rate they pass.
    private func assertFinalizationFailedAndDeletesFile(_ url: URL,
                                                       targetSampleRate: Double,
                                                       deletes: String) {
        XCTAssertThrowsError(
            try AVMicCapture.samples(from: url, targetSampleRate: targetSampleRate)
        ) { error in
            guard case MicCaptureError.finalizationFailed = error else {
                return XCTFail("expected .finalizationFailed, got \(error)")
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path), deletes)
    }

    func testSamplesRoundTripMatchesWrittenSequenceAndDeletesFile() throws {
        // Float32 PCM is binary-exact through the round-trip, but pin the
        // tolerance at 1e-6 per the acceptance criterion.
        let samples: [Float] = [0.0, 0.5, -0.25, 1.0, -1.0, 0.123456, -0.999999]
        let url = try writeTempFile(samples)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))

        let read = AVMicCapture.samples(from: url)

        XCTAssertEqual(read?.count, samples.count)
        if let read {
            for (a, b) in zip(samples, read) {
                XCTAssertEqual(a, b, accuracy: 1e-6)
            }
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path),
                       "samples(from:) deletes the temp file")
    }

    /// Regression: `AVAudioFile.read(into:)` short-reads the final partial
    /// packet, so a single read into a `file.length`-capacity buffer silently
    /// drops trailing frames. A 16,000-frame file must read back whole.
    func testSamplesReadsAllTrailingFramesPastOneReadPacket() throws {
        let samples = (0..<16_000).map { Float($0) / 16_000 }
        let url = try writeTempFile(samples, sampleRate: 16_000)

        let read = AVMicCapture.samples(from: url)

        XCTAssertEqual(read?.count, 16_000,
                       "samples(from:) must not lose the capture's trailing frames")
        if let read {
            XCTAssertEqual(read[0], samples[0], accuracy: 1e-6)
            XCTAssertEqual(read[8_000], samples[8_000], accuracy: 1e-6)
            XCTAssertEqual(read[15_999], samples[15_999], accuracy: 1e-6)
        }
    }

    func testSamplesReturnsNilForMissingFile() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-test-missing-\(UUID().uuidString).caf")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNil(AVMicCapture.samples(from: url))
    }

    /// A crash or force-quit mid-recording orphans the capture file: its
    /// `stop()` never ran, so the only deletion path (`samples(from:)`'s
    /// defer) never executed. The launch-time sweep must delete every
    /// `drumpad-capture-*` leftover — the brief promises nothing the user
    /// records is ever persisted — and must never touch files that do not
    /// carry the prefix.
    func testSweepDeletesOrphanedCaptureFilesAndKeepsForeignFiles() throws {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-sweep-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let orphan1 = dir.appendingPathComponent("\(AVMicCapture.captureFilePrefix)one.caf")
        let orphan2 = dir.appendingPathComponent("\(AVMicCapture.captureFilePrefix)two.caf")
        let foreign = dir.appendingPathComponent("not-a-capture.txt")
        for file in [orphan1, orphan2, foreign] {
            try Data("mic audio".utf8).write(to: file)
        }

        AVMicCapture.sweepStaleCaptureFiles(in: dir)

        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan1.path),
                       "an orphaned capture file must not survive the sweep")
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan2.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: foreign.path),
                      "files without the capture prefix must never be touched")
    }

    /// A missing or unreadable directory must not trap or throw: the sweep
    /// is a best-effort cleanup on the launch path.
    func testSweepToleratesMissingDirectory() {
        let missing = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-sweep-missing-\(UUID().uuidString)")
        XCTAssertFalse(FileManager.default.fileExists(atPath: missing.path))
        AVMicCapture.sweepStaleCaptureFiles(in: missing) // must not trap
    }

    func testSamplesReturnsNilForEmptyCapture() throws {
        // A zero-frame file: write one frame, truncate the file to zero
        // length, and the reader must report nil rather than an empty array.
        let url = try writeTempFile([0.5])
        try Data().write(to: url) // zero-length file
        XCTAssertNil(AVMicCapture.samples(from: url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path),
                       "the empty file is deleted too")
    }

    func testTruncationCapMatchesVoicePoolConstant() {
        // The backend truncates to `VoicePool.maxDurationSeconds` at the
        // session rate; pin the cap arithmetic against the public constant
        // (the recorder path is hardware-bound, so the cap is the pin).
        let cap = Int(VoicePool.maxDurationSeconds * 48_000)
        XCTAssertEqual(cap, 384_000)
    }

    /// A capture file written at a foreign rate (a Bluetooth headset can
    /// force the input route to 8/16 kHz) converts to the session rate
    /// through `samples(from:targetSampleRate:)`: a constant signal stays
    /// constant, the count scales by the rate ratio, and the full count
    /// proves the chunked read carries every trailing frame through the
    /// conversion. The 1024-per-end exclusion is measured: `AVAudioConverter`
    /// edge transients deviate by up to 0.334 across roughly the first and
    /// last 27 samples of any conversion (probe 2026-12-11), while the
    /// interior is faithful to 1e-3 or better.
    func testSamplesConvertFromAForeignRateToTheTargetRate() throws {
        let input = Array(repeating: Float(0.5), count: 16_000)
        let url = try writeTempFile(input, sampleRate: 16_000)

        let converted = try AVMicCapture.samples(from: url, targetSampleRate: 48_000)

        XCTAssertEqual(converted.count, 48_000, accuracy: 1,
                       "the count scales by the rate ratio (a short read would land near 46,080)")
        let interior = converted[1024..<(converted.count - 1024)]
        for sample in interior {
            XCTAssertEqual(sample, 0.5, accuracy: 1e-3)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path),
                       "the conversion path deletes the temp file")
    }

    /// The max-duration cap counts session-rate samples: a 44,100 Hz file
    /// (≈9.07 s) converts to ≈9.07 s of 48,000 Hz samples, and the same cap
    /// arithmetic `stop()` applies then truncates to exactly
    /// `Int(8.0 * 48_000)` = 384,000 samples.
    func testTruncationAfterConversionCountsSessionRateSamples() throws {
        let input = Array(repeating: Float(0.1), count: 400_000)
        let url = try writeTempFile(input, sampleRate: 44_100)

        let converted = try AVMicCapture.samples(from: url, targetSampleRate: 48_000)

        // 400,000 frames at 44,100 Hz is 400,000 * 48,000/44,100
        // ≈ 435,374 session-rate frames — over the 8 s cap, so the cap
        // must actually truncate after conversion.
        XCTAssertEqual(converted.count, Int(400_000.0 * 48_000.0 / 44_100.0), accuracy: 1)
        XCTAssertGreaterThan(converted.count, 384_000)
        let cap = Int(VoicePool.maxDurationSeconds * 48_000)
        XCTAssertEqual(cap, 384_000)
        let capped = converted.count > cap ? Array(converted.prefix(cap)) : converted
        XCTAssertEqual(capped.count, 384_000)
    }

    /// A conversion that cannot proceed (target rate 0) throws
    /// `.finalizationFailed` and still deletes the temp file: the gesture
    /// reports a throw as a lost recording, so nothing wrong-speed is ever
    /// committed AND the loss is never silent.
    func testConversionFailureThrowsAndDeletesFile() throws {
        let url = try writeTempFile(Array(repeating: Float(0.5), count: 1_000),
                                    sampleRate: 16_000)

        assertFinalizationFailedAndDeletesFile(url, targetSampleRate: 0,
                                               deletes: "the failed conversion still deletes the temp file")
    }

    /// A corrupt capture file (garbage bytes where a CAF should be) throws
    /// `.finalizationFailed` instead of returning nil: nil would reach the
    /// gesture's silent "nothing recorded" discard branch, and the child's
    /// lost recording would vanish with zero signal.
    func testCorruptCaptureFileThrowsAndDeletesFile() throws {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-test-corrupt-\(UUID().uuidString).caf")
        try Data("not an audio file at all".utf8).write(to: url)

        assertFinalizationFailedAndDeletesFile(url, targetSampleRate: 48_000,
                                               deletes: "the corrupt file is deleted too")
    }

    /// A capture file truncated mid-data — the header declares more frames
    /// than the file holds (finalization never completed, or the writer died
    /// mid-write) — throws `.finalizationFailed`: the frames that do read
    /// back are a SHORT capture, and committing them would silently replace
    /// the pad's sound with a snippet of the child's recording.
    func testTruncatedCaptureFileThrowsAndDeletesFile() throws {
        // 24,000 frames of float32 mono ≈ 96 KB of data; halving the file
        // is guaranteed to cut into the data (a CAF header is far smaller).
        let url = try writeTempFile(Array(repeating: Float(0.5), count: 24_000))
        let size = try FileManager.default
            .attributesOfItem(atPath: url.path)[.size] as! Int
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(size / 2))
        try handle.close()

        assertFinalizationFailedAndDeletesFile(url, targetSampleRate: 48_000,
                                               deletes: "the truncated file is deleted too")
    }

    func testUnavailableErrorDescriptionNamesCauseAndFix() {
        // The text is the contract: naming the cause and where to fix it,
        // matching the LocalizedError convention of the core error enums
        // (pinned in Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift).
        let error: Error = MicCaptureError.unavailable
        XCTAssertEqual(
            error.localizedDescription,
            "Microphone recording is unavailable: no microphone permission or hardware. Grant microphone access in Settings > DrumPad."
        )
    }

    func testFinalizationFailedErrorDescriptionNamesCauseAndRetry() {
        let error: Error = MicCaptureError.finalizationFailed
        XCTAssertEqual(
            error.localizedDescription,
            "The recording could not be finalized: the captured audio file is missing, unreadable, or empty. Hold the pad again to try once more."
        )
    }
}
