// SplitMix64Tests.swift — Tests for SplitMix64 seeded PRNG.

import XCTest
@testable import DrumPadCore

/// Tests for the seeded PRNG that backs every noise-based SynthKit render.
/// Expected values are the SplitMix64 reference algorithm (Vigna, O'Neill):
/// state += 0x9E3779B97F4A7C15, then the two mix steps with
/// 0xBF58476D1CE4E5B9 and 0x94D049BB133111EB, then z ^ (z >> 31).
/// They were derived by implementing that algorithm independently, not by
/// running the code under test.
final class SplitMix64Tests: XCTestCase {
    func testNextMatchesReferenceSequenceForSeedZero() {
        var rng = SplitMix64(seed: 0)
        XCTAssertEqual(rng.next(), 16294208416658607535)
        XCTAssertEqual(rng.next(), 7960286522194355700)
        XCTAssertEqual(rng.next(), 487617019471545679)
        XCTAssertEqual(rng.next(), 17909611376780542444)
    }

    func testNextMatchesReferenceSequenceForSeedOne() {
        var rng = SplitMix64(seed: 1)
        XCTAssertEqual(rng.next(), 10451216379200822465)
        XCTAssertEqual(rng.next(), 13757245211066428519)
        XCTAssertEqual(rng.next(), 17911839290282890590)
    }

    func testDifferentSeedsDiverge() {
        var a = SplitMix64(seed: 0)
        var b = SplitMix64(seed: 1)
        XCTAssertNotEqual(a.next(), b.next(),
                          "different seeds must not produce the same first value")
    }

    func testNextDoubleInRange() {
        var rng = SplitMix64(seed: 12345)
        for _ in 0..<1000 {
            let d = rng.nextDouble()
            XCTAssertTrue(d >= 0.0 && d < 1.0, "nextDouble() = \(d) outside [0, 1)")
        }
    }

    func testNextDoubleMatchesReferenceValues() {
        // nextDouble() = Double(next() >> 11) * 2^-53.
        var rng = SplitMix64(seed: 0)
        XCTAssertEqual(rng.nextDouble(), 0.8833108082136426, accuracy: 1e-15)
        XCTAssertEqual(rng.nextDouble(), 0.43152799704850997, accuracy: 1e-15)
        XCTAssertEqual(rng.nextDouble(), 0.026433771592597743, accuracy: 1e-15)
    }

    func testNextSignedInRange() {
        var rng = SplitMix64(seed: 67890)
        for _ in 0..<1000 {
            let d = rng.nextSigned()
            XCTAssertTrue(d >= -1.0 && d < 1.0, "nextSigned() = \(d) outside [-1, 1)")
        }
    }

    func testNextSignedMatchesReferenceValues() {
        // nextSigned() = nextDouble() * 2 - 1.
        var rng = SplitMix64(seed: 0)
        XCTAssertEqual(rng.nextSigned(), 0.7666216164272852, accuracy: 1e-15)
        XCTAssertEqual(rng.nextSigned(), -0.13694400590298006, accuracy: 1e-15)
        XCTAssertEqual(rng.nextSigned(), -0.9471324568148045, accuracy: 1e-15)
    }

    func testSameSeedReproducesSameSequence() {
        var a = SplitMix64(seed: 23456)
        var b = SplitMix64(seed: 23456)
        for _ in 0..<100 {
            XCTAssertEqual(a.next(), b.next(),
                           "identical seeds must produce identical sequences")
        }
    }
}
