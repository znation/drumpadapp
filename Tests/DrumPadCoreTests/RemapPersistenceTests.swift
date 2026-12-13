// RemapPersistenceTests.swift — Tests for RemapPersistence (remap binding
// persistence). Layout tests live in PadLayoutTests.swift; flash-state tests
// in GridSessionStateTests.swift.

import XCTest
@testable import DrumPadCore

final class RemapPersistenceTests: XCTestCase {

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
        // The reason renders the pad bound from the single definition
        // (`padRangeText`, "0...15"), never a fresh literal — same wording
        // convention as the PadErrors descriptions.
        assertDecodeBindingDataRejects("{\"60\": 16}", reason: "pad 16 outside 0...15")
    }

    func testDecodeBindingDataRejectsNegativeNoteKeys() {
        assertDecodeBindingDataRejects("{\"-1\": 2}", reason: "note -1 outside 0...127")
    }

    func testDecodeBindingDataRejectsNotesAboveMIDIRange() {
        assertDecodeBindingDataRejects("{\"128\": 2}", reason: "note 128 outside 0...127")
    }

    /// Asserts `decodeBindingData` rejects `json` by throwing
    /// `PadGridError.invalidBindings` with exactly `reason`. Failures report
    /// at the calling test, not inside the helper.
    private func assertDecodeBindingDataRejects(_ json: String, reason: String,
                                                file: StaticString = #filePath,
                                                line: UInt = #line) {
        XCTAssertThrowsError(
            try RemapPersistence.decodeBindingData(Data(json.utf8))
        ) { error in
            guard case PadGridError.invalidBindings(let actualReason) = error else {
                return XCTFail("expected invalidBindings, got \(error)", file: file, line: line)
            }
            XCTAssertEqual(actualReason, reason, file: file, line: line)
        }
    }
}
