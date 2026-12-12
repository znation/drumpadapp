// PadSessionVoiceTests.swift — VoicePool construction failure, override reflection, and the
// voice-buffer seam.

import XCTest
@testable import DrumPadCore

final class PadSessionVoiceTests: XCTestCase {
    // MARK: - VoicePool construction failure propagates


    func testInvalidSampleRateThrows() {
        assertInitThrowsSampleRateOutOfRange(.nan)
    }

    func testZeroSampleRateThrowsPoolSampleRateError() {
        assertInitThrowsSampleRateOutOfRange(0)
    }

    func testSampleRateAbovePoolMaximumThrows() {
        assertInitThrowsSampleRateOutOfRange(VoicePool.maxSampleRate + 1)
    }

    func testKitMappingWithPadIndex16ThrowsPadOutOfRange() {
        var mapping = KitAssignment.defaultKit.mapping
        mapping[16] = .kick
        XCTAssertThrowsError(
            try PadSession(sampleRate: 48000, kitAssignment: mapping, now: { 0 })
        ) { error in
            guard case let KitAssignmentError.padOutOfRange(pad) = error else {
                XCTFail("Expected padOutOfRange, got \(error)")
                return
            }
            XCTAssertEqual(pad, 16)
        }
    }

    func testKitMappingWithFifteenEntriesThrowsIncomplete() {
        // Drop one pad from the default mapping: 15 entries, no bad keys.
        var mapping = KitAssignment.defaultKit.mapping
        mapping[3] = nil
        XCTAssertEqual(mapping.count, 15)
        XCTAssertThrowsError(
            try PadSession(sampleRate: 48000, kitAssignment: mapping, now: { 0 })
        ) { error in
            guard case let KitAssignmentError.incomplete(count: count) = error else {
                XCTFail("Expected incomplete, got \(error)")
                return
            }
            XCTAssertEqual(count, 15)
        }
    }

    // MARK: - Outcome reflects session override

    func testOutcomeVoiceIsOverrideTrueAfterSetOverride() throws {
        var currentTime: Double = 0
        let session = try PadSession(
            sampleRate: 48000,
            kitAssignment: KitAssignment.defaultKit.mapping,
            now: { currentTime }
        )
        autoMap(session)

        // Note 3 maps to pad 2 (notes 1–16 ascending → pads 0–15).
        currentTime = 1.0
        let before = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertNotNil(before)
        XCTAssertEqual(before?.pad, 2)
        XCTAssertFalse(before!.voiceIsOverride)

        // Pin the true branch: after a session override on that pad, the
        // outcome reports it (accessor behavior is pinned by
        // testHasOverrideAccessor).
        try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)
        currentTime = 1.05
        let after = session.handle(PadEvent(note: 3, velocity: 100), from: endpoint)
        XCTAssertNotNil(after)
        XCTAssertEqual(after?.pad, 2)
        XCTAssertTrue(after!.voiceIsOverride)
    }

    // MARK: - VoicePool.hasOverride

    func testHasOverrideAccessor() throws {
        let pool = try VoicePool(sampleRate: 48000, kitAssignment: KitAssignment.defaultKit.mapping)

        // Fresh pad has no override.
        XCTAssertFalse(pool.hasOverride(pad: 3))

        // Set an override.
        let buffer: [Float] = [0.5, 0.3, 0.1]
        try pool.setOverride(buffer, forPad: 3)
        XCTAssertTrue(pool.hasOverride(pad: 3))

        // Out-of-range indices return false.
        XCTAssertFalse(pool.hasOverride(pad: -1))
        XCTAssertFalse(pool.hasOverride(pad: 16))

        // After trigger, override stays (notes 1–16 auto-mapped ascending).
        let mapper = PadMapper()
        for note in 1...16 { mapper.observe(PadEvent(note: note, velocity: 100)) }
        _ = pool.trigger(PadEvent(note: 3, velocity: 100), using: mapper)
        XCTAssertTrue(pool.hasOverride(pad: 3))

        // Clear overrides.
        pool.clearOverrides()
        XCTAssertFalse(pool.hasOverride(pad: 3))
    }

    // MARK: - Voice-buffer seam (plan part 3/5)

    func testVoiceBufferReturnsKitBufferForMappedPadsAndNilOutsideRange() throws {
        let (session, _) = try makeMappedSession()

        // Pad 0 is the kick: the seam returns exactly what the pool
        // preloaded — the kit render at the session's sample rate.
        let expected = try SynthKit.render(KitAssignment.defaultKit.mapping[0]!, sampleRate: 48000)
        let buffer = try XCTUnwrap(session.voiceBuffer(forPad: 0))
        XCTAssertEqual(buffer.count, expected.count)
        XCTAssertEqual(buffer, expected)

        // Every assigned pad has a buffer; out-of-range indices are nil.
        for pad in 0..<16 {
            XCTAssertNotNil(session.voiceBuffer(forPad: pad), "pad \(pad) should have a buffer")
        }
        XCTAssertNil(session.voiceBuffer(forPad: -1))
        XCTAssertNil(session.voiceBuffer(forPad: 16))
    }
}
