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
                                              AVLinearPCMIsNonInterleaved: true])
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
}
