// PadGridTests.swift — Tests for PadGrid pure-logic layout, flash state, and remap persistence.

import XCTest
@testable import DrumPadCore

final class PadGridTests: XCTestCase {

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

    // MARK: - GridSessionState

    func testFlashAndUnflash() {
        let state = GridSessionState()
        state.flash(pad: 3)
        XCTAssertTrue(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [3])

        state.unflash(pad: 3)
        XCTAssertFalse(state.isFlashing(pad: 3))
        XCTAssertEqual(state.allFlashing(), [])
    }

    func testFlashAlreadyFlashingPad() {
        let state = GridSessionState()
        state.flash(pad: 5)
        state.flash(pad: 5)
        XCTAssertEqual(state.allFlashing(), [5])
    }

    func testUnflashNeverFlashedPad() {
        let state = GridSessionState()
        state.flash(pad: 1)
        state.unflash(pad: 99)
        XCTAssertEqual(state.allFlashing(), [1])
    }

    func testAllFlashingAscendingOrder() {
        let state = GridSessionState()
        state.flash(pad: 7)
        state.flash(pad: 2)
        XCTAssertEqual(state.allFlashing(), [2, 7])
    }

    // MARK: - RemapPersistence

    func testEncodeDecodeRoundTrip() throws {
        let bindings: [Int: Int] = [5: 3, 12: 8]
        let data = try RemapPersistence.encode(bindings: bindings)
        let decoded = RemapPersistence.decode(data)
        XCTAssertEqual(decoded, bindings)
    }

    func testDecodeMalformedDataReturnsNil() {
        XCTAssertNil(RemapPersistence.decode(Data("not json".utf8)))
    }

    func testEncodeDecodeEmptyBindingsRoundTrip() throws {
        let data = try RemapPersistence.encode(bindings: [:])
        let decoded = RemapPersistence.decode(data)
        XCTAssertEqual(decoded, [:])
    }

    func testDecodeWrongJSONShapeReturnsNil() {
        // Valid JSON but wrong shape: array instead of object
        XCTAssertNil(RemapPersistence.decode(Data("[1,2,3]".utf8)))
        // Valid JSON but wrong shape: string instead of object
        XCTAssertNil(RemapPersistence.decode(Data("\"hello\"".utf8)))
    }

    // MARK: - RemapPersistence.decodeBindingData validation

    func testDecodeBindingDataRoundTripValid() throws {
        let bindings: [Int: Int] = [5: 3, 127: 15, 0: 0]
        let data = try RemapPersistence.encode(bindings: bindings)
        let decoded = try RemapPersistence.decodeBindingData(data)
        XCTAssertEqual(decoded, bindings)
    }

    func testDecodeBindingDataCorruptedFileThrowsInsteadOfSilentlyResetting() {
        // A truncated/garbage persisted file must not decode as "no bindings".
        XCTAssertThrowsError(try RemapPersistence.decodeBindingData(Data("{\"5\":".utf8)))
    }

    func testDecodeBindingDataRejectsOutOfPadRangeValues() {
        // [Int: Int] decodes any JSON object; out-of-range pads are garbage.
        XCTAssertThrowsError(
            try RemapPersistence.decodeBindingData(Data("{\"60\": 16}".utf8))
        ) { error in
            guard case PadGridError.invalidBindings = error else {
                return XCTFail("expected invalidBindings, got \(error)")
            }
        }
    }

    func testDecodeBindingDataRejectsNegativeNoteKeys() {
        XCTAssertThrowsError(
            try RemapPersistence.decodeBindingData(Data("{\"-1\": 2}".utf8))
        )
    }

    func testDecodeBindingDataRejectsNotesAboveMIDIRange() {
        XCTAssertThrowsError(
            try RemapPersistence.decodeBindingData(Data("{\"128\": 2}".utf8))
        )
    }

    func testPadIndexNegativeRowReturnsNil() {
        XCTAssertNil(PadLayout.padIndex(row: -1, column: 0))
        XCTAssertNil(PadLayout.padIndex(row: 0, column: -1))
    }
}
