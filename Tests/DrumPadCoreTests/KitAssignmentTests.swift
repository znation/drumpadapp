// KitAssignmentTests.swift — Tests for KitAssignment default layout and validation.

import XCTest
@testable import DrumPadCore

final class KitAssignmentTests: XCTestCase {
    /// A complete pad→sound mapping: every one of the 16 KitSound cases at
    /// its enumerated index (pad 0 = first case … pad 15 = last).
    private func fullMapping() -> [Int: KitSound] {
        var mapping = [Int: KitSound]()
        for (index, sound) in KitSound.allCases.enumerated() {
            mapping[index] = sound
        }
        return mapping
    }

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

    // MARK: - name

    func testDefaultKitNameIsDrumPadKit() {
        XCTAssertEqual(KitAssignment.defaultKit.name, "DrumPad Kit")
    }

    func testInitKeepsCustomNameAndValidates() {
        let assignment = KitAssignment(fullMapping(), name: "Test Kit")
        XCTAssertEqual(assignment?.name, "Test Kit")
        XCTAssertEqual(assignment?.sound(forPad: 0), .kick)
    }

    func testInitRejectsInvalidMappingRegardlessOfName() {
        var mapping = fullMapping()
        mapping.removeValue(forKey: 15)
        XCTAssertNil(KitAssignment(mapping, name: "Test Kit"))
    }

    func testInitDefaultsNameWhenNotGiven() {
        XCTAssertEqual(KitAssignment(fullMapping())?.name, "DrumPad Kit")
    }

    // MARK: - init?(_:) validation

    func testInitAcceptsFullValidMapping() throws {
        let assignment = KitAssignment(fullMapping())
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
        var mapping = fullMapping()
        mapping[-1] = .kick
        let assignment = KitAssignment(mapping)
        XCTAssertNil(assignment)
    }

    func testInitRejectsMappingWithKey16() {
        var mapping = fullMapping()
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
        var mapping = fullMapping()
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
        var mapping = fullMapping()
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
        let assignment = try KitAssignment(validating: fullMapping())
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
        // A deliberate permutation of all 16 sounds: proves remap + validate
        // preserve an arbitrary pad→sound mapping, not the enumerated default.
        let mapping: [Int: KitSound] = [
            0: .thunder, 1: .kick, 2: .snare, 3: .clap,
            4: .rim, 5: .tomHigh, 6: .tomLow, 7: .openHat,
            8: .closedHat, 9: .xylophone, 10: .marimba, 11: .toyPiano,
            12: .shaker, 13: .bubblePop, 14: .laser, 15: .animalBlip,
        ]
        let assignment = try KitAssignment(validating: mapping)
        XCTAssertEqual(assignment.sound(forPad: 0), .thunder)
        XCTAssertEqual(assignment.sound(forPad: 1), .kick)
        XCTAssertEqual(assignment.sound(forPad: 15), .animalBlip)
    }

    /// Compile-time pin: `requiresSendable` only accepts a `Sendable` type,
    /// so removing `KitAssignment: Sendable` fails `swift test` at compile
    /// time (the strict-concurrency build flags the `defaultKit` static let
    /// otherwise). The runtime assertion is trivial — the pin is the call
    /// compiling at all.
    private func requiresSendable<T: Sendable>(_ type: T.Type) {}

    func testKitAssignmentIsSendable() {
        requiresSendable(KitAssignment.self)
        XCTAssertNotNil(KitAssignment.defaultKit)
    }
}
