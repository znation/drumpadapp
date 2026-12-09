// MIDIConnectionStateTests.swift — Tests for ConnectionTracker MIDI connection state tracking.

import Testing
@testable import DrumPadCore

private let infoA = MIDIEndpointInfo(id: "A", name: "Pad Controller", isSource: true)
private let infoB = MIDIEndpointInfo(id: "B", name: "Secondary Port", isSource: true)

@Test func freshTrackerIsDisconnected() {
    #expect(ConnectionTracker().status == .disconnected)
}

@Test func firstEndpointConnectsAndSecondDoesNotChangeStatus() {
    let tracker = ConnectionTracker()
    #expect(tracker.endpointAppeared(infoA) == true)
    #expect(tracker.status == .connected)
    #expect(tracker.endpointAppeared(infoB) == false)
    #expect(tracker.status == .connected)
}

@Test func statusChangesOnlyWhenTheLastEndpointLeaves() {
    let tracker = ConnectionTracker()
    tracker.endpointAppeared(infoA)
    tracker.endpointAppeared(infoB)
    // infoB still registered: removing infoA leaves no status change.
    #expect(tracker.endpointDisappeared(id: infoA.id) == false)
    #expect(tracker.status == .connected)
    // Removing the last endpoint flips to disconnected.
    #expect(tracker.endpointDisappeared(id: infoB.id) == true)
    #expect(tracker.status == .disconnected)
}

@Test func removingAnUnknownIdNeverChangesStatus() {
    let tracker = ConnectionTracker()
    #expect(tracker.endpointDisappeared(id: "unknown") == false)
    #expect(tracker.status == .disconnected)
    tracker.endpointAppeared(infoA)
    #expect(tracker.endpointDisappeared(id: "unknown") == false)
    #expect(tracker.status == .connected)
}

@Test func reconnectAfterDisconnectWorks() {
    let tracker = ConnectionTracker()
    tracker.endpointAppeared(infoA)
    tracker.endpointDisappeared(id: infoA.id)
    #expect(tracker.status == .disconnected)
    #expect(tracker.endpointAppeared(infoA) == true)
    #expect(tracker.status == .connected)
}

@Test func reappearingEndpointUpdatesInPlaceWithoutStatusChange() {
    let tracker = ConnectionTracker()
    tracker.endpointAppeared(infoA)
    let renamed = MIDIEndpointInfo(id: infoA.id, name: "Renamed", isSource: true)
    #expect(tracker.endpointAppeared(renamed) == false)
    #expect(tracker.status == .connected)
}
