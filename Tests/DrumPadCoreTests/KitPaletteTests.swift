// KitPaletteTests.swift — The deterministic per-sound hue contract.

import XCTest
@testable import DrumPadCore

final class KitPaletteTests: XCTestCase {
    /// Every sound's hue is inside `0..<1` — a value at or above 1 would be
    /// out of the hue wheel SwiftUI expects.
    func testHueIsInsideUnitIntervalForAllSounds() {
        for sound in KitSound.allCases {
            let hue = KitPalette.hue(for: sound)
            XCTAssertGreaterThanOrEqual(hue, 0.0, "\(sound) hue below 0")
            XCTAssertLessThan(hue, 1.0, "\(sound) hue at or above 1")
        }
    }

    /// The 16 hues are pairwise distinct: no two sounds share a color.
    func testHuesArePairwiseDistinct() {
        var seen = Set<Double>()
        for sound in KitSound.allCases {
            XCTAssertTrue(seen.insert(KitPalette.hue(for: sound)).inserted,
                          "two kit sounds share a hue: \(sound)")
        }
        XCTAssertEqual(seen.count, KitSound.allCases.count)
    }

    /// Successive cases in `allCases` advance by exactly one even step
    /// (`1/allCases.count`), wrapping modulo 1 at the end — maximally
    /// separated and deterministic from the declaration order.
    func testSuccessiveSoundsAdvanceByEvenStepModuloOne() {
        let cases = KitSound.allCases
        let step = 1.0 / Double(cases.count)
        for (index, sound) in cases.enumerated() {
            XCTAssertEqual(KitPalette.hue(for: sound), Double(index) * step,
                           accuracy: 1e-12, "\(sound) is not \(index)/\(cases.count)")
            let next = cases[(index + 1) % cases.count]
            let advance = (KitPalette.hue(for: next) - KitPalette.hue(for: sound) + 1.0)
                .truncatingRemainder(dividingBy: 1.0)
            XCTAssertEqual(advance, step, accuracy: 1e-12,
                           "\(sound) → \(next) advances by \(advance), not \(step)")
        }
        // The wrap step proves the modulo: last case + step ≡ first case.
        let last = cases[cases.count - 1]
        let first = cases[0]
        let wrap = (KitPalette.hue(for: first) - KitPalette.hue(for: last) + 1.0)
            .truncatingRemainder(dividingBy: 1.0)
        XCTAssertEqual(wrap, step, accuracy: 1e-12)
    }

    /// The mapping is stable: calling twice with the same sound returns the
    /// same value (no hidden randomness or time dependence).
    func testHueIsStableAcrossCalls() {
        for sound in KitSound.allCases {
            XCTAssertEqual(KitPalette.hue(for: sound), KitPalette.hue(for: sound))
        }
    }
}
