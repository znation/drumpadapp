// SynthSampleRateTests.swift — Tests for SynthKit sample-rate boundary validation.

import XCTest
@testable import DrumPadCore

/// The SynthKit render entry points convert durations to sample counts with
/// `Int(duration * sampleRate)`; a non-finite rate traps that conversion and
/// an absurd rate turns it into a huge allocation. These tests pin the
/// boundary validation every public render function shares.
final class SynthSampleRateTests: XCTestCase {

    // MARK: - Hostile rates throw

    /// The non-finite rates every render entry point must throw for (must not
    /// trap the `Int(duration * sampleRate)` conversion).
    private static let nonFiniteRates = [Double.nan, Double.infinity, -Double.infinity]

    /// Asserts `SynthKit.render` throws `sampleRateOutOfRange` for each rate,
    /// checking the error carries the supplied rate back (NaN must be matched
    /// with `isNaN`, since NaN != NaN).
    private func assertRenderThrowsForRates(_ rates: [Double], _ label: String) {
        for badRate in rates {
            XCTAssertThrowsError(
                try SynthKit.render(.kick, sampleRate: badRate),
                "SynthKit.render should throw for \(badRate)"
            ) { error in
                guard case SynthRenderError.sampleRateOutOfRange(let actual) = error else {
                    XCTFail("Expected .sampleRateOutOfRange for \(badRate), got \(error)")
                    return
                }
                XCTAssertTrue(badRate.isNaN ? actual.isNaN : actual == badRate,
                              "Expected the supplied rate back, got \(actual) for \(badRate) \(label)")
            }
        }
    }

    func testRenderThrowsForNonFiniteSampleRate() {
        assertRenderThrowsForRates(Self.nonFiniteRates, "non-finite")
    }

    func testRenderThrowsForOutOfRangeSampleRate() {
        assertRenderThrowsForRates(
            [0.0, -48000.0, VoicePool.minSampleRate - 1.0, VoicePool.maxSampleRate + 1.0, 300_000.0],
            "out-of-range")
    }

    func testDirectRenderFunctionsThrowForHostileRate() {
        // Every public render* function validates, not just SynthKit.render.
        XCTAssertThrowsError(try renderKick(sampleRate: Double.nan))
        XCTAssertThrowsError(try renderThunder(sampleRate: 0.0))
        XCTAssertThrowsError(try renderAnimalBlip(sampleRate: -5.0))
        XCTAssertThrowsError(try renderClap(sampleRate: 300_000.0))
    }

    // MARK: - Valid rates still render

    func testRenderAcceptsRangeEndpoints() throws {
        let high = try SynthKit.render(.kick, sampleRate: VoicePool.maxSampleRate)
        XCTAssertEqual(high.count, Int(0.4 * VoicePool.maxSampleRate))
    }

    func testRenderAcceptsTypicalRates() throws {
        for goodRate in [44_100.0, 48_000.0] {
            for sound in KitSound.allCases {
                let buffer = try SynthKit.render(sound, sampleRate: goodRate)
                XCTAssertEqual(buffer.count, Int(sound.duration * goodRate),
                               "\(sound.name) at \(goodRate) Hz: wrong sample count")
            }
        }
    }
}
