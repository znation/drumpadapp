// PadDisplayTests.swift — Pins the 1-based pad-display convention at its
// single definition (`PadDisplay.number(of:)` in
// Sources/DrumPadApp/PadDisplay.swift): the display numbers for
// `PadLayout.padRange` must run 1…padCount with no gaps and no repeats, so a
// 0-based slip, an off-by-one, or a doubled offset fails here instead of
// silently mislabeling the grid, the VoiceOver announcements, and the
// grown-ups sheet's rows (whose exact strings the wording tests pin).

import XCTest
@testable import DrumPadCore
@testable import DrumPadApp

final class PadDisplayTests: XCTestCase {
    func testDisplayNumbersRunOneThroughPadCountInReadingOrder() {
        let numbers = PadLayout.padRange.map { PadDisplay.number(of: $0) }
        // Derived from the contract: 16 pads, labels 1…16 row-major, so the
        // mapped numbers must be exactly the consecutive 1…count range.
        XCTAssertEqual(numbers, Array(1...PadLayout.padRange.count))
    }

    func testDisplayNumberIsOneAboveTheIndexAtBothEndsOfTheRange() {
        XCTAssertEqual(PadDisplay.number(of: PadLayout.padRange.lowerBound), 1)
        XCTAssertEqual(
            PadDisplay.number(of: PadLayout.padRange.upperBound - 1),
            PadLayout.padRange.count)
    }
}
