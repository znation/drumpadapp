// SynthSampleRateTests.swift — Tests for SynthKit sample-rate boundary validation.

import XCTest
@testable import DrumPadCore

/// The SynthKit render entry points convert durations to sample counts with
/// `Int(duration * sampleRate)`; a non-finite rate traps that conversion and
/// an absurd rate turns it into a huge allocation. These tests pin the
/// boundary validation every public render function shares.
final class SynthSampleRateTests: XCTestCase {

    // MARK: - Hostile rates throw

    func testRenderThrowsForNonFiniteSampleRate() {
        for badRate in [Double.nan, Double.infinity, -Double.infinity] {
            XCTAssertThrowsError(
                try SynthKit.render(.kick, sampleRate: badRate),
                "SynthKit.render should throw, not trap, for \(badRate)"
            ) { error in
                guard case SynthRenderError.sampleRateOutOfRange(let actual) = error else {
                    XCTFail("Expected .sampleRateOutOfRange, got \(error)")
                    return
                }
                XCTAssertTrue(badRate.isNaN ? actual.isNaN : actual == badRate,
                              "Expected the supplied non-finite rate back, got \(actual) for \(badRate)")
            }
        }
    }

    func testRenderThrowsForOutOfRangeSampleRate() {
        for badRate in [0.0, -48000.0, VoicePool.minSampleRate - 1.0, VoicePool.maxSampleRate + 1.0, 300_000.0] {
            XCTAssertThrowsError(
                try SynthKit.render(.thunder, sampleRate: badRate),
                "SynthKit.render should throw for \(badRate)"
            ) { error in
                guard case SynthRenderError.sampleRateOutOfRange(let actual) = error else {
                    XCTFail("Expected .sampleRateOutOfRange, got \(error)")
                    return
                }
                XCTAssertEqual(actual, badRate)
            }
        }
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
