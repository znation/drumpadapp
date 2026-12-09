// EndpointNoteStoreTests.swift — Tests for NoteCollector and EndpointNoteStore.

import Testing
@testable import DrumPadCore

private let infoA = MIDIEndpointInfo(id: "A", name: "Pad Controller", isSource: true)
private let infoB = MIDIEndpointInfo(id: "B", name: "Secondary Port", isSource: true)
private let infoARenamed = MIDIEndpointInfo(id: "A", name: "Renamed A", isSource: true)

private func noteEvent(_ note: Int, velocity: Int = 100) -> PadEvent {
    PadEvent(note: note, velocity: velocity)
}

/// Observes notes `low...high` at the given velocity in descending arrival
/// order (high first), to also exercise sorting — arrival order must not
/// leak into the collector's ascending output.
private func observeNotesDescending(
    _ collector: NoteCollector, from high: Int, to low: Int, velocity: Int = 100
) {
    for note in stride(from: high, through: low, by: -1) {
        collector.observe(noteEvent(note, velocity: velocity))
    }
}

// MARK: - NoteCollector

@Test func collectorSortsNotesAscendingNotArrivalOrder() {
    let collector = NoteCollector(endpoint: infoA)
    // Two scattered notes in descending arrival order.
    collector.observe(noteEvent(30))
    collector.observe(noteEvent(12))
    #expect(collector.connection().notes == [12, 30])
    #expect(collector.connection().endpoint.id == "A")
}

@Test func collectorDeduplicatesRepeatedNotes() {
    let collector = NoteCollector(endpoint: infoA)
    collector.observe(noteEvent(40, velocity: 100))
    collector.observe(noteEvent(40, velocity: 64))
    collector.observe(noteEvent(40, velocity: 127))
    #expect(collector.connection().notes == [40])
}

@Test func collectorIgnoresVelocityZeroReleases() {
    let collector = NoteCollector(endpoint: infoA)
    collector.observe(noteEvent(20, velocity: 0))
    #expect(collector.connection().notes == [])
    collector.observe(noteEvent(20))
    collector.observe(noteEvent(20, velocity: 0))
    #expect(collector.connection().notes == [20])
}

@Test func collectorIgnoresNotesOutsideMIDIRange() {
    // A malformed or non-MIDI event (note outside 0–127) must never enter
    // the collector: it can never become a pad mapping, so recording it
    // would only inflate PortSelector's distinct-note count and could
    // qualify a junk endpoint for selection.
    let collector = NoteCollector(endpoint: infoA)
    collector.observe(noteEvent(128))
    collector.observe(noteEvent(200))
    collector.observe(noteEvent(-1))
    #expect(collector.connection().notes == [])
    collector.observe(noteEvent(0, velocity: 100)) // note 0 IS in range: recorded
    #expect(collector.connection().notes == [0])
    collector.observe(noteEvent(127))
    #expect(collector.connection().notes == [0, 127])
}

@Test func collectorIsUnboundedBeyondPadCount() {
    let collector = NoteCollector(endpoint: infoA)
    // Arrives high-to-low so the ascending-output contract is also covered.
    observeNotesDescending(collector, from: 20, to: 1)
    #expect(collector.connection().notes == Array(1...20))
}

@Test func storeIgnoresOutOfRangeNotesTowardQualification() {
    // Junk strikes from endpoint A (note outside 0–127) never enter the
    // collected note set, so 16 real in-range strikes still make A qualify
    // alone — exactly as if the junk strikes never happened.
    let store = EndpointNoteStore()
    store.observe(noteEvent(200), from: infoA)
    store.observe(noteEvent(-1), from: infoA)
    store.observe(noteEvent(128), from: infoA)
    // The collector exists (an event arrived) but holds no notes.
    #expect(store.connections().first?.notes == [])
    for note in 1...16 {
        store.observe(noteEvent(note), from: infoA)
    }
    #expect(store.connections().first?.notes == Array(1...16))
    let selected = PortSelector.select(from: store.connections())
    #expect(selected.count == 1)
    #expect(selected[0].endpoint.id == "A")
}

// MARK: - EndpointNoteStore

@Test func storeReturnsConnectionsInFirstSeenOrder() {
    let store = EndpointNoteStore()
    store.observe(noteEvent(5), from: infoA)
    store.observe(noteEvent(9), from: infoB)
    #expect(store.connections().map(\.endpoint.id) == ["A", "B"])
    #expect(store.connections()[0].notes == [5])
    #expect(store.connections()[1].notes == [9])
}

@Test func reappearanceUpdatesInfoInPlaceKeepingNotesAndPosition() {
    let store = EndpointNoteStore()
    store.observe(noteEvent(5), from: infoA)
    store.observe(noteEvent(9), from: infoB)
    // A reappears with updated info after B was added.
    store.observe(noteEvent(6), from: infoARenamed)
    let connections = store.connections()
    #expect(connections.map(\.endpoint.id) == ["A", "B"])
    #expect(connections[0].endpoint.name == "Renamed A")
    #expect(connections[0].notes == [5, 6])
    #expect(connections[1].notes == [9])
}

@Test func reappearanceWithReleaseKeepsNotesAndPosition() {
    let store = EndpointNoteStore()
    store.observe(noteEvent(5), from: infoA)
    store.observe(noteEvent(9), from: infoB)
    // A reappears with a release event: no note is added, and the collector
    // keeps its notes, position, and refreshed info.
    store.observe(noteEvent(7, velocity: 0), from: infoARenamed)
    let connections = store.connections()
    #expect(connections.map(\.endpoint.id) == ["A", "B"])
    #expect(connections[0].endpoint.name == "Renamed A")
    #expect(connections[0].notes == [5])
    #expect(connections[1].notes == [9])
}

@Test func storeIgnoresReleasesTowardQualificationCount() {
    let store = EndpointNoteStore()
    // A garbage/CC stream of 15 distinct releases plus one real strike must
    // not push the endpoint across PortSelector's 16-distinct-note
    // qualification: only struck notes occupy the set.
    for note in 0..<15 {
        store.observe(noteEvent(note, velocity: 0), from: infoA)
    }
    store.observe(noteEvent(15), from: infoA)
    #expect(store.connections()[0].notes == [15])
    // With only one struck note, no endpoint qualifies at 16 distinct notes:
    // selection falls back to merged-fallback mode over the single connection
    // (a release-inflated set would instead make A qualify alone).
    let selected = PortSelector.select(from: store.connections())
    #expect(selected.count == 1)
    #expect(selected[0].notes == [15])
}

@Test func removeDropsCollectorSoItsNotesLeaveSelection() {
    let store = EndpointNoteStore()
    for note in 0..<16 {
        store.observe(noteEvent(note), from: infoA)
    }
    store.observe(noteEvent(50), from: infoB)
    store.remove(id: "A")
    // A's collector is gone: only B remains in the selection, and A's
    // notes no longer keep the non-qualifying B out of the merge fallback.
    #expect(store.connections().map(\.endpoint.id) == ["B"])
    #expect(store.connections()[0].notes == [50])
    #expect(PortSelector.select(from: store.connections()).map(\.endpoint.id) == ["B"])
}

@Test func removeOfUnknownIdIsNoOp() {
    let store = EndpointNoteStore()
    store.observe(noteEvent(5), from: infoA)
    store.remove(id: "never-seen")
    #expect(store.connections().map(\.endpoint.id) == ["A"])
    #expect(store.collectorCount == 1)
}

@Test func repeatedRemoveAfterReappearanceKeepsCollectorCountBounded() {
    let store = EndpointNoteStore()
    // A cycling endpoint: observe, disappear, re-observe — many times.
    // Without removal the collectors array would grow one entry per cycle.
    for cycle in 0..<10 {
        store.observe(noteEvent(1 + cycle), from: infoA)
        store.remove(id: "A")
    }
    store.observe(noteEvent(1), from: infoA)
    #expect(store.collectorCount == 1)
    #expect(store.connections()[0].notes == [1])
}

// MARK: - End-to-end with PortSelector

@Test func portSelectorKeepsOnlyTheEndpointReachingPadCount() {
    let store = EndpointNoteStore()
    for note in 0..<16 {
        store.observe(noteEvent(note), from: infoA)
    }
    store.observe(noteEvent(50), from: infoB)
    store.observe(noteEvent(51), from: infoB)
    store.observe(noteEvent(52), from: infoB)
    let selected = PortSelector.select(from: store.connections())
    #expect(selected.map(\.endpoint.id) == ["A"])
}

@Test func portSelectorFallsBackToMergingAllWhenNoneQualify() {
    let store = EndpointNoteStore()
    for note in 0..<5 {
        store.observe(noteEvent(note), from: infoA)
    }
    for note in 0..<7 {
        store.observe(noteEvent(100 + note), from: infoB)
    }
    let selected = PortSelector.select(from: store.connections())
    #expect(selected.map(\.endpoint.id) == ["A", "B"])
}
