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
        let buffer = try AVAudioPCMBuffer(pcmFormat: format,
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

    func testSamplesReturnsNilForMissingFile() {
        let url = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("drumpad-test-missing-\(UUID().uuidString).caf")
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        XCTAssertNil(AVMicCapture.samples(from: url))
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
}
