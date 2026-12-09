// VoicePoolTests.swift — Tests for VoicePool 16-voice playback pool.

import XCTest
@testable import DrumPadCore

final class VoicePoolTests: XCTestCase {
    /// Creates a kit assignment mapping pads 0–15 to distinct KitSound values.
    private func makeFullKitAssignment() -> [Int: KitSound] {
        let sounds = KitSound.allCases
        var assignment: [Int: KitSound] = [:]
        for (pad, sound) in sounds.enumerated() {
            assignment[pad] = sound
        }
        return assignment
    }

    /// Creates a PadMapper with notes 1–16 auto-mapped at velocity 127 — the
    /// setup every trigger test needs so note-to-pad mapping exists.
    private func makeAutoMappedMinder() -> PadMapper {
        let mapper = PadMapper()
        for n in 1...16 {
            mapper.observe(PadEvent(note: n, velocity: 127))
        }
        return mapper
    }

    func testPreloadMatchesSynthKitRender() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        for pad in 0..<16 {
            guard let sound = assignment[pad] else {
                XCTFail("Pad \(pad) should have a kit assignment")
                continue
            }
            let expected = try SynthKit.render(sound, sampleRate: 48000.0)
            let voice = pool.voice(forPad: pad)
            XCTAssertNotNil(voice, "Pad \(pad) should have a voice")
            XCTAssertEqual(voice?.buffer, expected,
                           "Pad \(pad) buffer should match SynthKit.render exactly")
        }
    }

    func testVoiceForOutOfRangePadReturnsNil() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        XCTAssertNil(pool.voice(forPad: -1), "Pad -1 should return nil")
        XCTAssertNil(pool.voice(forPad: 16), "Pad 16 should return nil")
        XCTAssertNil(pool.voice(forPad: 100), "Pad 100 should return nil")
    }

    func testVoiceForUnassignedPadReturnsNil() throws {
        // Only assign pads 0–14, leaving pad 15 unassigned — the last valid
        // index, so the nil comes from the missing-kit-voice guard rather
        // than the range guard.
        let sounds = KitSound.allCases.prefix(15)
        var assignment: [Int: KitSound] = [:]
        for (pad, sound) in sounds.enumerated() {
            assignment[pad] = sound
        }
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        XCTAssertNotNil(pool.voice(forPad: 0))
        XCTAssertNotNil(pool.voice(forPad: 7))
        XCTAssertNotNil(pool.voice(forPad: 14))
        XCTAssertNil(pool.voice(forPad: 15), "Pad 15 should return nil (unassigned)")
        XCTAssertNil(pool.voice(forPad: 16), "Pad 16 should return nil (out of range)")
    }

    func testSetOverrideReplacesKitDefault() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let kitDefault = pool.voice(forPad: 3)?.buffer
        XCTAssertNotNil(kitDefault)

        // Create a simple override buffer (100 samples of 0.5).
        let overrideBuffer = [Float](repeating: 0.5, count: 100)
        try? pool.setOverride(overrideBuffer, forPad: 3)

        let overridden = pool.voice(forPad: 3)
        XCTAssertNotNil(overridden)
        // After peak-normalization, 0.5 becomes 1.0.
        XCTAssertEqual(overridden?.buffer, [Float](repeating: 1.0, count: 100))

        // Other pads still return their kit defaults.
        let pad0 = pool.voice(forPad: 0)
        let expectedPad0 = try SynthKit.render(assignment[0]!, sampleRate: 48000.0)
        XCTAssertEqual(pad0?.buffer, expectedPad0)
    }

    func testClearOverridesRestoresKitDefaults() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let kitDefault = pool.voice(forPad: 3)?.buffer
        XCTAssertNotNil(kitDefault)

        let overrideBuffer = [Float](repeating: 0.3, count: 50)
        try? pool.setOverride(overrideBuffer, forPad: 3)

        let overridden = pool.voice(forPad: 3)
        XCTAssertNotEqual(overridden?.buffer, kitDefault)

        pool.clearOverrides()

        let restored = pool.voice(forPad: 3)
        XCTAssertEqual(restored?.buffer, kitDefault,
                       "After clearOverrides, pad 3 should return its kit default")
    }

    func testSetOverrideThrowsPadOutOfRange() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let buffer = [Float](repeating: 0.5, count: 100)
        XCTAssertThrowsError(try pool.setOverride(buffer, forPad: 16)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(16))
        }
        XCTAssertThrowsError(try pool.setOverride(buffer, forPad: -1)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(-1))
        }
    }

    func testSetOverrideThrowsEmptyBuffer() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        XCTAssertThrowsError(try pool.setOverride([], forPad: 0)) { error in
            XCTAssertEqual(error as? VoicePoolError, .emptyBuffer)
        }
    }

    // MARK: - Non-finite sample rejection

    // A corrupt recording (e.g. mic capture returning NaN samples) must be
    // rejected, not peak-normalized into garbage: Swift's `max` ignores NaN,
    // so an all-NaN buffer reads as "peak 0" and would be stored as-is, and a
    // mixed buffer's NaN samples would survive scaling — the pad would play
    // noise while reporting `voiceIsOverride == true`.

    func testSetOverrideThrowsForAllNaNBuffer() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let nanBuffer: [Float] = [.nan, .nan, .nan]
        XCTAssertThrowsError(try pool.setOverride(nanBuffer, forPad: 0)) { error in
            XCTAssertEqual(error as? VoicePoolError, .nonFiniteSample(index: 0))
        }
        XCTAssertFalse(pool.hasOverride(pad: 0),
                       "A rejected override must leave the pad untouched")
    }

    func testSetOverrideThrowsForNaNAmongFiniteSamples() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // The fault index is the first non-finite sample, whatever the peak.
        let mixed: [Float] = [0.5, -0.25, Float.nan, 0.75]
        XCTAssertThrowsError(try pool.setOverride(mixed, forPad: 1)) { error in
            XCTAssertEqual(error as? VoicePoolError, .nonFiniteSample(index: 2))
        }
        XCTAssertFalse(pool.hasOverride(pad: 1))
    }

    func testSetOverrideThrowsForInfiniteSamples() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        XCTAssertThrowsError(try pool.setOverride([0.5, .infinity], forPad: 3)) { error in
            XCTAssertEqual(error as? VoicePoolError, .nonFiniteSample(index: 1))
        }
        XCTAssertThrowsError(try pool.setOverride([-.infinity, 0.5], forPad: 3)) { error in
            XCTAssertEqual(error as? VoicePoolError, .nonFiniteSample(index: 0))
        }
        XCTAssertFalse(pool.hasOverride(pad: 3))
    }

    func testSetOverrideAcceptsFiniteBufferWithExtremes() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Finite extremes (largest/smallest normal Float) are legitimate
        // quiet-or-loud recordings and must still be accepted and normalized.
        let extremes: [Float] = [Float.greatestFiniteMagnitude, -Float.greatestFiniteMagnitude, 0.0]
        XCTAssertNoThrow(try pool.setOverride(extremes, forPad: 4))
        let voice = pool.voice(forPad: 4)
        XCTAssertNotNil(voice)
        for sample in voice?.buffer ?? [] {
            XCTAssertTrue(sample.isFinite)
            XCTAssertLessThanOrEqual(abs(sample), 1.0 + 1e-6)
        }
    }

    // A near-silent recording whose peak is a denormal Float (e.g. mic capture
    // of silence with DC offset) must still normalize cleanly: `Float(1.0 / peak)`
    // would overflow to .infinity for peaks below ~Float.leastNormalMagnitude,
    // turning every sample into ±inf or NaN — the same garbage the non-finite
    // input guard exists to prevent, smuggled in through the normalization math.
    func testSetOverrideNormalizesDenormalPeakWithoutOverflow() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Denormal peak: 1/peak ≈ 7.1e44 overflows Float (max ≈ 3.4e38).
        let denormalPeak = Float.leastNonzeroMagnitude
        let buffer: [Float] = [denormalPeak, 0.0, -denormalPeak]
        XCTAssertNoThrow(try pool.setOverride(buffer, forPad: 5))

        let voice = pool.voice(forPad: 5)
        XCTAssertNotNil(voice)
        for sample in voice?.buffer ?? [] {
            XCTAssertTrue(sample.isFinite,
                          "Normalized samples must stay finite: got \(sample)")
            XCTAssertLessThanOrEqual(abs(sample), 1.0)
        }
        // The peak sample normalizes to 1.0, the zero sample stays 0.
        XCTAssertEqual(voice?.buffer[0], 1.0)
        XCTAssertEqual(voice?.buffer[1], 0.0)
        XCTAssertEqual(voice?.buffer[2], -1.0)
    }

    func testSetOverrideThrowsBufferTooLong() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // 8 seconds + 1 sample at 48000 Hz = 384001 samples.
        let cap = Int(8.0 * 48000.0) // 384000
        let tooLong = [Float](repeating: 0.5, count: cap + 1)

        XCTAssertThrowsError(try pool.setOverride(tooLong, forPad: 0)) { error in
            XCTAssertEqual(error as? VoicePoolError, .bufferTooLong(samples: cap + 1, cap: cap))
        }
    }

    func testSetOverrideAcceptsExactlyEightSeconds() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Exactly 8 seconds at 48000 Hz = 384000 samples.
        let cap = Int(8.0 * 48000.0)
        let exact = [Float](repeating: 0.5, count: cap)

        XCTAssertNoThrow(try pool.setOverride(exact, forPad: 0))
    }

    /// The cap is `Int(8.0 * sampleRate)`, truncated to whole samples. At
    /// 48000 Hz the product is exact, so only a rate whose 8-second product is
    /// fractional can tell truncation from rounding: 44100.1 Hz gives
    /// 8 × 44100.1 = 352800.8 → truncation 352800, rounding would give 352801.
    func testBufferCapTruncatesFractionalEightSecondProduct() throws {
        let pool = try VoicePool(sampleRate: 44100.1, kitAssignment: makeFullKitAssignment())
        let cap = 352800 // Int(8.0 * 44100.1) == 352800.8 truncated; NOT the rounded 352801

        // Exactly cap samples is accepted.
        let exact = [Float](repeating: 0.25, count: cap)
        XCTAssertNoThrow(try pool.setOverride(exact, forPad: 0))

        // cap + 1 samples is rejected, and the error reports the truncated cap.
        let tooLong = [Float](repeating: 0.25, count: cap + 1)
        XCTAssertThrowsError(try pool.setOverride(tooLong, forPad: 0)) { error in
            XCTAssertEqual(error as? VoicePoolError, .bufferTooLong(samples: cap + 1, cap: cap))
        }
    }

    func testSetOverridePeakNormalizes() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Buffer with peak 0.25.
        let buffer: [Float] = [0.1, 0.25, -0.2, 0.05]
        try? pool.setOverride(buffer, forPad: 0)

        let voice = pool.voice(forPad: 0)
        XCTAssertNotNil(voice)
        guard let normalized = voice?.buffer else { return }

        // Peak should be 1.0 (or within 1e-6).
        let peak = normalized.map { abs($0) }.max() ?? 0.0
        XCTAssertEqual(peak, 1.0, accuracy: 1e-6,
                       "Peak-normalized buffer should have max absolute sample 1.0")

        // No sample should exceed 1.0 in absolute value.
        for sample in normalized {
            XCTAssertLessThanOrEqual(abs(sample), 1.0 + 1e-6,
                                     "No sample should exceed 1.0 in absolute value")
        }
    }

    func testSetOverrideWithAllZeroBufferStoresItAsIs() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // An all-zero buffer (a silent recording) has peak 0: the pool must
        // store it as-is instead of scaling by 1/0, which would poison every
        // sample with NaN (0.0 * infinity).
        let zeros: [Float] = [0.0, 0.0, 0.0, 0.0]
        XCTAssertNoThrow(try pool.setOverride(zeros, forPad: 2))

        let voice = pool.voice(forPad: 2)
        XCTAssertNotNil(voice)
        guard let stored = voice?.buffer else { return }
        XCTAssertEqual(stored, zeros,
                       "An all-zero override should be stored unchanged")
        for sample in stored {
            XCTAssertTrue(sample.isFinite,
                          "No stored sample may be NaN or infinite")
        }
    }

    func testVoiceForBoundaryPad15WithOverride() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Pad 15 is the last valid index: voice() must accept it. With an
        // override set, it wins over the kit default.
        let overrideBuffer: [Float] = [0.25, -0.5, 0.5]
        try pool.setOverride(overrideBuffer, forPad: 15)
        let overridden = pool.voice(forPad: 15)
        XCTAssertNotNil(overridden)
        XCTAssertEqual(overridden?.pad, 15)
        // Peak is 0.5, so peak-normalization scales by 2.
        XCTAssertEqual(overridden?.buffer, [0.5, -1.0, 1.0])

        // Pad 16 is just outside the range: voice() returns nil (the other
        // side of the same guard).
        XCTAssertNil(pool.voice(forPad: 16),
                     "voice(forPad: 16) must return nil — one past the valid range")
    }

    func testSetOverrideNormalizesNegativeOnlyBuffer() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Peak is the maximum *absolute* sample: a buffer whose largest
        // signed value is still negative (peak -0.5) must normalize to
        // absolute peak 1.0, not be mistaken for silence.
        let buffer: [Float] = [-0.5, -0.25, -0.125]
        try? pool.setOverride(buffer, forPad: 5)

        let voice = pool.voice(forPad: 5)
        XCTAssertNotNil(voice)
        guard let normalized = voice?.buffer else { return }

        let peak = normalized.map { abs($0) }.max() ?? 0.0
        XCTAssertEqual(peak, 1.0, accuracy: 1e-6,
                       "Negative-only buffer should normalize to absolute peak 1.0")
        // -0.5 / 0.5 = -1.0; the sign is preserved.
        XCTAssertEqual(normalized[0], -1.0, accuracy: 1e-6)
        XCTAssertEqual(normalized[1], -0.5, accuracy: 1e-6)
    }

    func testTriggerWithAutoMappedNotes() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let mapper = makeAutoMappedMinder()

        // Note 7 at velocity 127 should trigger pad 6 with gain 1.0.
        let event = PadEvent(note: 7, velocity: 127)
        let trigger = pool.trigger(event, using: mapper)
        XCTAssertNotNil(trigger)
        XCTAssertEqual(trigger?.pad, 6)
        XCTAssertEqual(trigger!.gain, 1.0, accuracy: 1e-6)
    }

    func testTriggerWithMidVelocity() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let mapper = makeAutoMappedMinder()

        // Note 7 at velocity 64 should trigger pad 6 with gain in (0.3, 1.0).
        let event = PadEvent(note: 7, velocity: 64)
        let trigger = pool.trigger(event, using: mapper)
        XCTAssertNotNil(trigger)
        XCTAssertEqual(trigger?.pad, 6)
        XCTAssertGreaterThan(trigger!.gain, 0.3)
        XCTAssertLessThan(trigger!.gain, 1.0)
    }

    func testTriggerWithVelocityZeroReturnsNil() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let mapper = makeAutoMappedMinder()

        // Velocity 0 is a release; trigger should return nil.
        let event = PadEvent(note: 7, velocity: 0)
        let trigger = pool.trigger(event, using: mapper)
        XCTAssertNil(trigger)
    }

    func testTriggerWithUnmappedNoteReturnsNil() throws {
        let assignment = makeFullKitAssignment()
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        let mapper = makeAutoMappedMinder()

        // Note 100 is unmapped.
        let event = PadEvent(note: 100, velocity: 127)
        let trigger = pool.trigger(event, using: mapper)
        XCTAssertNil(trigger)
    }

    func testOverridesAreSessionOnly() throws {
        let assignment = makeFullKitAssignment()
        let pool1 = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)
        let pool2 = try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)

        // Set an override on pool1.
        let overrideBuffer = [Float](repeating: 0.7, count: 100)
        try? pool1.setOverride(overrideBuffer, forPad: 5)

        // Pool1's pad 5 should have the override.
        let pool1Voice = pool1.voice(forPad: 5)
        XCTAssertNotNil(pool1Voice)
        XCTAssertEqual(pool1Voice?.buffer, [Float](repeating: 1.0, count: 100))

        // Pool2's pad 5 should still have its kit default.
        let pool2Voice = pool2.voice(forPad: 5)
        let expectedKitDefault = try SynthKit.render(assignment[5]!, sampleRate: 48000.0)
        XCTAssertEqual(pool2Voice?.buffer, expectedKitDefault,
                       "Pool2 should not see pool1's override")
    }

    // MARK: - Sample-rate validation

    /// The non-finite rates VoicePool.init must throw for (must not trap the
    /// sample-count conversions).
    private static let nonFiniteRates = [Double.nan, Double.infinity, -Double.infinity]

    /// Asserts `VoicePool.init` throws `sampleRateOutOfRange` for each rate,
    /// checking the error carries the supplied rate back (NaN must be matched
    /// with `isNaN`, since NaN != NaN).
    private func assertInitThrowsForRates(_ rates: [Double], _ label: String) {
        let assignment = makeFullKitAssignment()
        for badRate in rates {
            XCTAssertThrowsError(try VoicePool(sampleRate: badRate, kitAssignment: assignment)) { error in
                guard case VoicePoolError.sampleRateOutOfRange(let rate)? = (error as? VoicePoolError) else {
                    XCTFail("Expected .sampleRateOutOfRange for \(badRate), got \(error)")
                    return
                }
                XCTAssertTrue(badRate.isNaN ? rate.isNaN : rate == badRate,
                              "Error should carry the offending rate back, got \(rate) for \(badRate) \(label)")
            }
        }
    }

    func testInitThrowsForNonFiniteSampleRate() {
        assertInitThrowsForRates(Self.nonFiniteRates, "non-finite")
    }

    func testInitThrowsForOutOfBoundsSampleRate() {
        assertInitThrowsForRates([0.0, -48000.0, 300_000.0], "out-of-bounds")
    }

    func testInitAcceptsSampleRateRangeEndpoints() throws {
        let assignment = makeFullKitAssignment()
        _ = try VoicePool(sampleRate: VoicePool.minSampleRate, kitAssignment: assignment)
        _ = try VoicePool(sampleRate: VoicePool.maxSampleRate, kitAssignment: assignment)
    }

    func testInitThrowsForOutOfRangePadKey() {
        // One out-of-range key must fail loudly, not be silently skipped:
        // a skipped key would leave the pad permanently voiceless.
        var assignment = makeFullKitAssignment()
        assignment[16] = .kick
        XCTAssertThrowsError(try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(16))
        }
    }

    func testInitThrowsForNegativePadKey() {
        var assignment = makeFullKitAssignment()
        assignment[-1] = .snare
        XCTAssertThrowsError(try VoicePool(sampleRate: 48000.0, kitAssignment: assignment)) { error in
            XCTAssertEqual(error as? VoicePoolError, .padOutOfRange(-1))
        }
    }

    func testInitAcceptsEmptyAssignment() throws {
        // An empty mapping has no bad keys; every pad simply has no kit voice.
        let pool = try VoicePool(sampleRate: 48000.0, kitAssignment: [:])
        for pad in 0..<16 {
            XCTAssertNil(pool.voice(forPad: pad))
        }
    }
}
