// ConnectionTrackerTests.swift — Tests for ConnectionTracker MIDI connection state tracking.

import Testing
// @preconcurrency: the file's global `let` fixtures hold DrumPadCore's
// non-Sendable `MIDIEndpointInfo`; the flag pins strict concurrency on this
// target, and the attribute keeps that cross-module Sendable drift from
// warning (see StrictConcurrencyManifestTests).
@preconcurrency @testable import DrumPadCore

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

@Test func freshTrackerReportsNoControllerName() {
    #expect(ConnectionTracker().connectedControllerName == nil)
}

@Test func firstEndpointNameIsReportedUntilTheLastEndpointLeaves() {
    let tracker = ConnectionTracker()
    tracker.endpointAppeared(infoA)
    #expect(tracker.connectedControllerName == "Pad Controller")
    // A second endpoint never displaces the first-registered name.
    tracker.endpointAppeared(infoB)
    #expect(tracker.connectedControllerName == "Pad Controller")
    // Removing the last endpoint clears the name.
    tracker.endpointDisappeared(id: infoA.id)
    tracker.endpointDisappeared(id: infoB.id)
    #expect(tracker.connectedControllerName == nil)
}

@Test func reappearingEndpointRefreshesControllerNameWithoutStatusChange() {
    let tracker = ConnectionTracker()
    tracker.endpointAppeared(infoA)
    let renamed = MIDIEndpointInfo(id: infoA.id, name: "Renamed", isSource: true)
    #expect(tracker.endpointAppeared(renamed) == false)
    #expect(tracker.connectedControllerName == "Renamed")
    #expect(tracker.status == .connected)
}

// PadSession's public read-out of the same value (grown-ups sheet row).
@Test func padSessionExposesConnectedControllerName() throws {
    let session = try PadSession(
        sampleRate: 48000,
        kitAssignment: KitAssignment.defaultKit.mapping,
        now: { 0 }
    )
    #expect(session.connectedControllerName == nil)
    session.endpointAppeared(MIDIEndpointInfo(id: "a", name: "SMC-PAD", isSource: true))
    #expect(session.connectedControllerName == "SMC-PAD")
    session.endpointDisappeared(id: "a")
    #expect(session.connectedControllerName == nil)
}
