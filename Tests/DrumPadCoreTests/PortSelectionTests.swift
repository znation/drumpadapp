// PortSelectionTests.swift — Tests for PortSelector and MIDIFilter.

import XCTest
@testable import DrumPadCore

final class PortSelectionTests: XCTestCase {
    // MARK: - EndpointRegistry

    func testEndpointAppearedAppendsInFirstSeenOrder() {
        let registry = EndpointRegistry()
        registry.endpointAppeared(MIDIEndpointInfo(id: "A", name: "Pad A", isSource: true))
        registry.endpointAppeared(MIDIEndpointInfo(id: "B", name: "Pad B", isSource: true))
        registry.endpointAppeared(MIDIEndpointInfo(id: "C", name: "Pad C", isSource: true))
        XCTAssertEqual(registry.currentEndpoints().map(\.id), ["A", "B", "C"])
    }

    func testRemovingMiddleEndpointKeepsOrderOfOthers() {
        let registry = EndpointRegistry()
        registry.endpointAppeared(MIDIEndpointInfo(id: "A", name: "Pad A", isSource: true))
        registry.endpointAppeared(MIDIEndpointInfo(id: "B", name: "Pad B", isSource: true))
        registry.endpointAppeared(MIDIEndpointInfo(id: "C", name: "Pad C", isSource: true))
        registry.endpointDisappeared(id: "B")
        XCTAssertEqual(registry.currentEndpoints().map(\.id), ["A", "C"])
    }

    func testRemovingUnknownIdIsNoOp() {
        let registry = EndpointRegistry()
        registry.endpointAppeared(MIDIEndpointInfo(id: "A", name: "Pad A", isSource: true))
        registry.endpointDisappeared(id: "ZZZ")
        XCTAssertEqual(registry.currentEndpoints().map(\.id), ["A"])
    }

    func testReappearanceUpdatesInPlaceWithoutReordering() {
        let registry = EndpointRegistry()
        registry.endpointAppeared(MIDIEndpointInfo(id: "A", name: "Old A", isSource: true))
        registry.endpointAppeared(MIDIEndpointInfo(id: "B", name: "Pad B", isSource: true))
        registry.endpointDisappeared(id: "B")
        // B reappears with updated info: it moves to the end (it was
        // removed), while A keeps its position with updated info.
        registry.endpointAppeared(MIDIEndpointInfo(id: "A", name: "New A", isSource: false))
        registry.endpointAppeared(MIDIEndpointInfo(id: "B", name: "Pad B", isSource: true))
        let endpoints = registry.currentEndpoints()
        XCTAssertEqual(endpoints.map(\.id), ["A", "B"])
        XCTAssertEqual(endpoints[0].name, "New A")
        XCTAssertFalse(endpoints[0].isSource)
    }

    // MARK: - PortSelector

    private func connection(id: String, noteCount: Int) -> MIDIConnection {
        MIDIConnection(
            endpoint: MIDIEndpointInfo(id: id, name: "Port \(id)", isSource: true),
            notes: Array(1...noteCount)
        )
    }

    private func connection(id: String, notes: [Int]) -> MIDIConnection {
        MIDIConnection(
            endpoint: MIDIEndpointInfo(id: id, name: "Port \(id)", isSource: true),
            notes: notes
        )
    }

    // MARK: - padNoteRange

    func testPadNoteRangeAnchorsAtFirstConnectionWith16DistinctNotes() {
        let range = PortSelector.padNoteRange(from: [
            connection(id: "A", notes: Array(101...116)),
        ])
        XCTAssertEqual(range, 101..<117)
    }

    func testPadNoteRangeSkipsShorterConnectionAndUsesFirstQualifier() {
        // A holds only 5 distinct notes; B holds 16 starting at note 7.
        let range = PortSelector.padNoteRange(from: [
            connection(id: "A", notes: Array(1...5)),
            connection(id: "B", notes: Array(7...22)),
        ])
        XCTAssertEqual(range, 7..<23)
    }

    func testPadNoteRangeIsNilWhenNoConnectionHolds16DistinctNotes() {
        XCTAssertNil(PortSelector.padNoteRange(from: [
            connection(id: "A", notes: Array(1...5)),
            connection(id: "B", notes: Array(100...106)),
        ]))
        XCTAssertNil(PortSelector.padNoteRange(from: []))
    }

    func testPadNoteRangeCountsDistinctNotesNotDuplicates() {
        // 20 entries but only 15 distinct notes: not an anchor.
        XCTAssertNil(PortSelector.padNoteRange(from: [
            connection(id: "A", notes: Array(1...15) + [1, 2, 3, 4, 5]),
        ]))
    }

    func testPadNoteRangeIgnoresStrayNoteBelowThePadSet() {
        // A stray note below the preset (5 among 101...116) must not shift the
        // window off the pads: the lowest note that starts a full 16-note
        // window is the anchor, not the set's absolute minimum.
        let range = PortSelector.padNoteRange(from: [
            connection(id: "A", notes: [5] + Array(101...116)),
        ])
        XCTAssertEqual(range, 101..<117)
    }

    // MARK: - PortSelector range rule

    func testSelectPrefersPadRangePortOverOutOfRangeJunkPort() {
        // The two documented presets: 1...16 and 101...116, first-seen order
        // puts 1...16 first. The derived range is 1...16; the 101...116 set
        // lies outside it and never qualifies.
        let selected = PortSelector.select(from: [
            connection(id: "A", notes: Array(1...16)),
            connection(id: "B", notes: Array(101...116)),
        ])
        XCTAssertEqual(selected.map(\.endpoint.id), ["A"])
    }

    func testMixedPadPlusExtraSetStillQualifiesAndJunkPortIsExcluded() {
        // A holds 1...16 plus note 17 (17 distinct, 16 inside range 1...16):
        // junk mixed into a valid set does not disqualify. B is pure junk
        // (100...115, all outside 1...16) and is excluded.
        let selected = PortSelector.select(from: [
            connection(id: "A", notes: Array(1...16) + [17]),
            connection(id: "B", notes: Array(100...115)),
        ])
        XCTAssertEqual(selected.map(\.endpoint.id), ["A"])
    }

    func testStrayLowNoteDoesNotCostThePadPortItsPreference() {
        // P is the pad preset with one stray low note; J is a junk port holding
        // its own 16 notes. If the stray note shifted P's window off the preset,
        // nothing would qualify and the merged fallback would let J route too.
        let selected = PortSelector.select(from: [
            connection(id: "P", notes: [20] + Array(101...116)),
            connection(id: "J", notes: Array(1...16)),
        ])
        XCTAssertEqual(selected.map(\.endpoint.id), ["P"])
    }

    func testScatteredAnchorThatDoesNotFillRangeFallsBackToAll() {
        // A's 16 distinct notes are 1...8 plus 100...107: it anchors the
        // range at 1 (1...16) but holds only 8 distinct notes inside it, so
        // nothing qualifies and the merged fallback returns all connections.
        let all = PortSelector.select(from: [
            connection(id: "A", notes: Array(1...8) + Array(100...107)),
        ])
        XCTAssertEqual(all.map(\.endpoint.id), ["A"])
    }

    func testSelectPrefersQualifyingConnectionsInFirstSeenOrder() {
        // A qualifies (16 distinct notes), B does not (3), C qualifies (16).
        let selected = PortSelector.select(from: [
            connection(id: "A", noteCount: 16),
            connection(id: "B", noteCount: 3),
            connection(id: "C", noteCount: 16),
        ])
        XCTAssertEqual(selected.map(\.endpoint.id), ["A", "C"])
    }

    func testSelectFallsBackToAllWhenNoneQualify() {
        let all = PortSelector.select(from: [
            connection(id: "A", noteCount: 5),
            connection(id: "B", noteCount: 7),
        ])
        XCTAssertEqual(all.map(\.endpoint.id), ["A", "B"])
    }

    func testSelectWithEmptyInputReturnsEmpty() {
        XCTAssertTrue(PortSelector.select(from: []).isEmpty)
    }

    func testSelectQualifiesOnDistinctNotesNotDuplicates() {
        // A has 20 entries but only 15 distinct notes: does not qualify.
        // B has 3 distinct notes: does not qualify. Since neither qualifies,
        // the merged fallback must return BOTH — a raw-count implementation
        // would wrongly qualify A (20 >= 16) and return only A.
        let dupes = MIDIConnection(
            endpoint: MIDIEndpointInfo(id: "A", name: "Port A", isSource: true),
            notes: Array(1...15) + [1, 2, 3, 4, 5]
        )
        let selected = PortSelector.select(from: [dupes, connection(id: "B", noteCount: 3)])
        XCTAssertEqual(selected.map(\.endpoint.id), ["A", "B"],
                       "neither connection qualifies, so the merged fallback returns both")
    }

    // MARK: - MIDIFilter

    func testIsPadNoteRejectsVelocityZero() {
        XCTAssertFalse(MIDIFilter.isPadNote(
            PadEvent(note: 5, velocity: 0), mappedNotes: [5]))
    }

    func testIsPadNoteRejectsUnmappedNote() {
        XCTAssertFalse(MIDIFilter.isPadNote(
            PadEvent(note: 99, velocity: 127), mappedNotes: [1, 2, 3]))
    }

    func testIsPadNoteAcceptsMappedNoteWithVelocity() {
        XCTAssertTrue(MIDIFilter.isPadNote(
            PadEvent(note: 5, velocity: 127), mappedNotes: [5]))
    }

    func testIsPadNoteAcceptsMappedNoteWithLowVelocity() {
        XCTAssertTrue(MIDIFilter.isPadNote(
            PadEvent(note: 5, velocity: 1), mappedNotes: [5]))
    }

    func testIsPadNoteRejectsNotesOutsideMIDIRange() {
        // Even if a malformed note outside 0–127 somehow reached the
        // mapped-note set, it must never trigger: no hardware pad could
        // have sent it.
        XCTAssertFalse(MIDIFilter.isPadNote(
            PadEvent(note: 128, velocity: 100), mappedNotes: [128]))
        XCTAssertFalse(MIDIFilter.isPadNote(
            PadEvent(note: -1, velocity: 100), mappedNotes: [-1]))
    }
}
