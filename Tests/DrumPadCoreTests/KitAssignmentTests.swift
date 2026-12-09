// KitAssignmentTests.swift — Tests for KitAssignment default layout and validation.

import XCTest
@testable import DrumPadCore

final class KitAssignmentTests: XCTestCase {

    // MARK: - defaultKit

    func testDefaultKitPad0IsKick() {
        XCTAssertEqual(KitAssignment.defaultKit.sound(forPad: 0), .kick)
    }

    func testDefaultKitPad15IsAnimalBlip() {
        XCTAssertEqual(KitAssignment.defaultKit.sound(forPad: 15), .animalBlip)
    }

    func testDefaultKitAllPadsMatchAllCases() {
        let allCases = KitSound.allCases
        for pad in 0..<16 {
            XCTAssertEqual(KitAssignment.defaultKit.sound(forPad: pad), allCases[pad])
        }
    }

    // MARK: - init?(_:) validation

    func testInitAcceptsFullValidMapping() throws {
        var mapping = [Int: KitSound]()
        for (index, sound) in KitSound.allCases.enumerated() {
            mapping[index] = sound
        }
        let assignment = KitAssignment(mapping)
        XCTAssertNotNil(assignment)
        XCTAssertEqual(assignment?.mapping.count, 16)
    }

    func testInitRejectsEmptyMapping() {
        let assignment = KitAssignment([:])
        XCTAssertNil(assignment)
    }

    func testInitRejectsMappingWith15Entries() {
        var mapping = [Int: KitSound]()
        // Fill 15 pads (0–14), leave 15 empty.
        for i in 0..<15 {
            mapping[i] = KitSound.allCases[i]
        }
        let assignment = KitAssignment(mapping)
        XCTAssertNil(assignment)
    }

    func testInitRejectsMappingWithNegativeKey() {
        var mapping = [Int: KitSound]()
        for i in 0..<16 {
            mapping[i] = KitSound.allCases[i]
        }
        mapping[-1] = .kick
        let assignment = KitAssignment(mapping)
        XCTAssertNil(assignment)
    }

    func testInitRejectsMappingWithKey16() {
        var mapping = [Int: KitSound]()
        for i in 0..<16 {
            mapping[i] = KitSound.allCases[i]
        }
        mapping[16] = .snare
        let assignment = KitAssignment(mapping)
        XCTAssertNil(assignment)
    }

    // MARK: - init(validating:) throwing

    func testValidatingInitThrowsIncompleteFor15Entries() {
        var mapping = [Int: KitSound]()
        for i in 0..<15 {
            mapping[i] = KitSound.allCases[i]
        }
        XCTAssertThrowsError(try KitAssignment(validating: mapping)) { error in
            guard case KitAssignmentError.incomplete(let count) = error else {
                XCTFail("Expected .incomplete, got \(error)")
                return
            }
            XCTAssertEqual(count, 15)
        }
    }

    func testValidatingInitThrowsPadOutOfRangeFor16() {
        var mapping = [Int: KitSound]()
        for i in 0..<16 {
            mapping[i] = KitSound.allCases[i]
        }
        mapping[16] = .laser
        XCTAssertThrowsError(try KitAssignment(validating: mapping)) { error in
            guard case KitAssignmentError.padOutOfRange(let pad) = error else {
                XCTFail("Expected .padOutOfRange, got \(error)")
                return
            }
            XCTAssertEqual(pad, 16)
        }
    }

    func testValidatingInitThrowsPadOutOfRangeForNegative() {
        var mapping = [Int: KitSound]()
        for i in 0..<16 {
            mapping[i] = KitSound.allCases[i]
        }
        mapping[-1] = .clap
        XCTAssertThrowsError(try KitAssignment(validating: mapping)) { error in
            guard case KitAssignmentError.padOutOfRange(let pad) = error else {
                XCTFail("Expected .padOutOfRange, got \(error)")
                return
            }
            XCTAssertEqual(pad, -1)
        }
    }

    func testValidatingInitSucceedsForFullValidMapping() throws {
        var mapping = [Int: KitSound]()
        for (index, sound) in KitSound.allCases.enumerated() {
            mapping[index] = sound
        }
        let assignment = try KitAssignment(validating: mapping)
        XCTAssertEqual(assignment.mapping.count, 16)
    }

    // MARK: - sound(forPad:) defensive checks

    func testSoundForPadReturnsNilForNegativeIndex() {
        XCTAssertNil(KitAssignment.defaultKit.sound(forPad: -1))
    }

    func testSoundForPadReturnsNilForIndex16() {
        XCTAssertNil(KitAssignment.defaultKit.sound(forPad: 16))
    }

    // MARK: - remapped(_:)

    func testRemappedOverridesSinglePad() {
        let remapped = KitAssignment.defaultKit.remapped([3: .laser])
        XCTAssertNotNil(remapped)
        XCTAssertEqual(remapped?.sound(forPad: 3), .laser)
    }

    func testRemappedLeavesOtherPadsUnchanged() {
        let remapped = KitAssignment.defaultKit.remapped([3: .laser])!
        // Pad 0 should still be kick.
        XCTAssertEqual(remapped.sound(forPad: 0), .kick)
        // Pad 1 should still be snare.
        XCTAssertEqual(remapped.sound(forPad: 1), .snare)
        // Pad 4 should still be clap.
        XCTAssertEqual(remapped.sound(forPad: 4), .clap)
        // Pad 15 should still be animalBlip.
        XCTAssertEqual(remapped.sound(forPad: 15), .animalBlip)
    }

    func testRemappedReturnsNilForOutOfRangeKey() {
        let remapped = KitAssignment.defaultKit.remapped([16: .laser])
        XCTAssertNil(remapped)
    }

    func testRemappedReturnsNilForNegativeKey() {
        let remapped = KitAssignment.defaultKit.remapped([-1: .laser])
        XCTAssertNil(remapped)
    }

    func testRemappedDoesNotMutateOriginal() {
        let original = KitAssignment.defaultKit
        _ = original.remapped([3: .laser])
        // Original should still have openHat at pad 3.
        XCTAssertEqual(original.sound(forPad: 3), .openHat)
    }

    func testRemappedMultipleOverrides() {
        let remapped = KitAssignment.defaultKit.remapped([0: .thunder, 15: .kick])
        XCTAssertNotNil(remapped)
        XCTAssertEqual(remapped?.sound(forPad: 0), .thunder)
        XCTAssertEqual(remapped?.sound(forPad: 15), .kick)
        // Middle pad unchanged.
        XCTAssertEqual(remapped?.sound(forPad: 7), .rim)
    }

    // MARK: - Round-trip

    func testRoundTripFromManualMapping() throws {
        var mapping = [Int: KitSound]()
        mapping[0] = .thunder
        mapping[1] = .kick
        mapping[2] = .snare
        mapping[3] = .clap
        mapping[4] = .rim
        mapping[5] = .tomHigh
        mapping[6] = .tomLow
        mapping[7] = .openHat
        mapping[8] = .closedHat
        mapping[9] = .xylophone
        mapping[10] = .marimba
        mapping[11] = .toyPiano
        mapping[12] = .shaker
        mapping[13] = .bubblePop
        mapping[14] = .laser
        mapping[15] = .animalBlip
        let assignment = try KitAssignment(validating: mapping)
        XCTAssertEqual(assignment.sound(forPad: 0), .thunder)
        XCTAssertEqual(assignment.sound(forPad: 1), .kick)
        XCTAssertEqual(assignment.sound(forPad: 15), .animalBlip)
    }
}
