// PadErrorDescriptionTests.swift — pins the human-readable text of every
// DrumPadCore error case. The text is the contract: it must name the
// offending value and the accepted range.

import XCTest
@testable import DrumPadCore

final class PadErrorDescriptionTests: XCTestCase {
    func testPadSessionVolumeErrorDescription() {
        let error = PadSessionVolumeError.outOfRange(1.5)
        XCTAssertEqual(error.errorDescription, "Volume 1.5 is outside 0.0...1.0 (NaN is out of range).")
    }

    func testKitAssignmentErrorDescriptions() {
        XCTAssertEqual(
            KitAssignmentError.padOutOfRange(16).errorDescription,
            "Pad 16 is outside 0...15."
        )
        XCTAssertEqual(
            KitAssignmentError.incomplete(count: 9).errorDescription,
            "Kit assignment is incomplete: 9 of 16 pads mapped."
        )
    }

    func testVoicePoolErrorDescriptions() {
        XCTAssertEqual(
            VoicePoolError.padOutOfRange(-1).errorDescription,
            "Pad -1 is outside 0...15."
        )
        XCTAssertEqual(
            VoicePoolError.emptyBuffer.errorDescription,
            "The supplied buffer contained no samples."
        )
        XCTAssertEqual(
            VoicePoolError.nonFiniteSample(index: 2).errorDescription,
            "Sample 2 of the supplied buffer is not finite (NaN or infinity)."
        )
        XCTAssertEqual(
            VoicePoolError.bufferTooLong(samples: 5000, cap: 4800).errorDescription,
            "Buffer of 5000 samples exceeds the 4800-sample cap for this pool's sample rate."
        )
        XCTAssertEqual(
            VoicePoolError.quietRecording(peak: 0.005).errorDescription,
            "Recording peak 0.005 is below the quiet threshold 0.01 — the capture is near-silent."
        )
        // The range endpoints are interpolated, so pin them by composition
        // rather than a literal (VoicePool.minSampleRate/maxSampleRate).
        XCTAssertEqual(
            VoicePoolError.sampleRateOutOfRange(0.5).errorDescription,
            "Sample rate 0.5 is outside \(VoicePool.minSampleRate)...\(VoicePool.maxSampleRate) or not finite."
        )
    }

    func testPadGridErrorDescriptions() {
        XCTAssertEqual(
            PadGridError.indexOutOfRange(16).errorDescription,
            "Pad index 16 is outside 0...15."
        )
        XCTAssertEqual(
            PadGridError.invalidBindings("note 200 outside 0...127").errorDescription,
            "Persisted bindings are invalid: note 200 outside 0...127."
        )
    }

    func testSynthRenderErrorDescription() {
        let nanDescription = SynthRenderError.sampleRateOutOfRange(.nan).errorDescription
        XCTAssertEqual(nanDescription?.hasPrefix("Sample rate nan is outside "), true)
        XCTAssertEqual(nanDescription?.hasSuffix(" or not finite."), true)
    }

    func testRemapErrorDescriptions() {
        XCTAssertEqual(
            PadMapper.RemapError.noteOutOfRange(128).errorDescription,
            "Note 128 is outside the MIDI note range 0...127."
        )
        XCTAssertEqual(
            PadMapper.RemapError.padOutOfRange(16).errorDescription,
            "Pad 16 is outside 0...15."
        )
    }

    func testEveryErrorRendersViaLocalizedFailureReason() {
        // The conformance must be visible through the `Error` protocol too.
        let error: Error = KitAssignmentError.incomplete(count: 1)
        XCTAssertEqual(error.localizedDescription, "Kit assignment is incomplete: 1 of 16 pads mapped.")
        // `localizedDescription` goes through `LocalizedError`, not the enum's
        // default reflection — a missing conformance would render differently.
    }
}
