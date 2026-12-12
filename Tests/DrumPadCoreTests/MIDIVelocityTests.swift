// MIDIVelocityTests.swift — Tests for the MIDIVelocity velocity-range contract.

import XCTest
@testable import DrumPadCore

final class MIDIVelocityTests: XCTestCase {

    func testRangeHoldsEveryMIDIVelocity() {
        // The MIDI velocity byte space is exactly 128 values, 0–127.
        XCTAssertEqual(MIDIVelocity.range.lowerBound, 0)
        XCTAssertEqual(MIDIVelocity.range.upperBound, 127)
        XCTAssertEqual(MIDIVelocity.range.count, 128)
    }

    func testGainClampBoundsComeFromTheRange() {
        // The mapper's clamp derives from MIDIVelocity.range: a velocity at
        // the upper bound maps to gain 1.0, one past it clamps to the same
        // 1.0, and one below the lower bound clamps to the 0.3 floor. If the
        // clamp ever drifted back to fresh literals with different bounds,
        // these pin the boundary the range promises.
        let mapper = PadMapper()
        XCTAssertEqual(mapper.gain(for: MIDIVelocity.range.upperBound), 1.0, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: MIDIVelocity.range.upperBound + 1), 1.0, accuracy: 1e-9)
        XCTAssertEqual(mapper.gain(for: MIDIVelocity.range.lowerBound - 1), 0.3, accuracy: 1e-9)
    }
}
