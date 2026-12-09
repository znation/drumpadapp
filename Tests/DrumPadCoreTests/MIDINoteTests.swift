// MIDINoteTests.swift — Tests for the MIDINote note-range contract.

import XCTest
@testable import DrumPadCore

final class MIDINoteTests: XCTestCase {

    func testRangeHoldsEveryMIDINoteNumber() {
        // The MIDI note-number byte space is exactly 128 values, 0–127.
        XCTAssertEqual(MIDINote.range.lowerBound, 0)
        XCTAssertEqual(MIDINote.range.upperBound, 127)
        XCTAssertEqual(MIDINote.range.count, 128)
    }

    func testIsValidAcceptsBoundaryNotes() {
        XCTAssertTrue(MIDINote.isValid(0))
        XCTAssertTrue(MIDINote.isValid(127))
    }

    func testIsValidRejectsOutOfRangeNotes() {
        XCTAssertFalse(MIDINote.isValid(-1))
        XCTAssertFalse(MIDINote.isValid(128))
        XCTAssertFalse(MIDINote.isValid(Int.min))
        XCTAssertFalse(MIDINote.isValid(Int.max))
    }

    func testEveryRangeValueIsValid() {
        for note in MIDINote.range {
            XCTAssertTrue(MIDINote.isValid(note), "note \(note) must be valid")
        }
    }
}
