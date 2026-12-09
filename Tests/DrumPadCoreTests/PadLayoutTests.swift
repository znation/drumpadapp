// PadLayoutTests.swift — Tests for PadLayout pure-logic layout (PadSlot,
// PadLayout, PadGridError.indexOutOfRange).

import XCTest
@testable import DrumPadCore

final class PadLayoutTests: XCTestCase {

    // MARK: - PadLayout.slot(forPad:)

    func testSlotForPad0() throws {
        let slot = try PadLayout.slot(forPad: 0)
        XCTAssertEqual(slot.index, 0)
        XCTAssertEqual(slot.row, 0)
        XCTAssertEqual(slot.column, 0)
    }

    func testSlotForPad5() throws {
        let slot = try PadLayout.slot(forPad: 5)
        XCTAssertEqual(slot.index, 5)
        XCTAssertEqual(slot.row, 1)
        XCTAssertEqual(slot.column, 1)
    }

    func testSlotForPad15() throws {
        let slot = try PadLayout.slot(forPad: 15)
        XCTAssertEqual(slot.index, 15)
        XCTAssertEqual(slot.row, 3)
        XCTAssertEqual(slot.column, 3)
    }

    func testSlotForPad16Throws() {
        XCTAssertThrowsError(try PadLayout.slot(forPad: 16))
    }

    func testSlotForPadMinus1Throws() {
        XCTAssertThrowsError(try PadLayout.slot(forPad: -1))
    }

    // MARK: - PadLayout.isValid(_:)

    func testIsValidAcceptsBoundaryPadIndices() {
        XCTAssertTrue(PadLayout.isValid(0))
        XCTAssertTrue(PadLayout.isValid(15))
    }

    func testIsValidRejectsOutOfRangeIndices() {
        XCTAssertFalse(PadLayout.isValid(-1))
        XCTAssertFalse(PadLayout.isValid(16))
        XCTAssertFalse(PadLayout.isValid(Int.min))
        XCTAssertFalse(PadLayout.isValid(Int.max))
    }

    func testPadRangeMatchesReadingOrderCount() {
        // The range and the reading order are one definition: every pad in
        // reading order is valid, and the range holds exactly 16 pads.
        XCTAssertEqual(PadLayout.padRange.count, PadLayout.readingOrder().count)
        for pad in PadLayout.readingOrder() {
            XCTAssertTrue(PadLayout.isValid(pad))
        }
    }

    // MARK: - PadLayout.padIndex(row:column:)

    func testPadIndexRow2Column3() {
        XCTAssertEqual(PadLayout.padIndex(row: 2, column: 3), 11)
    }

    func testPadIndexRow4Column0ReturnsNil() {
        XCTAssertNil(PadLayout.padIndex(row: 4, column: 0))
    }

    func testPadIndexRow0Column4ReturnsNil() {
        XCTAssertNil(PadLayout.padIndex(row: 0, column: 4))
    }

    // MARK: - PadLayout.readingOrder()

    func testReadingOrder() {
        XCTAssertEqual(PadLayout.readingOrder(), Array(0..<16))
    }
    func testPadIndexNegativeRowReturnsNil() {
        XCTAssertNil(PadLayout.padIndex(row: -1, column: 0))
        XCTAssertNil(PadLayout.padIndex(row: 0, column: -1))
    }
}
