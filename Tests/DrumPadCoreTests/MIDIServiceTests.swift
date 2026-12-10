// MIDIServiceTests.swift — Direct tests for EndpointRegistry's bookkeeping
// contract (first-seen order, in-place updates, no-op removals), isolated
// from PortSelector's qualification logic.

import Testing
@testable import DrumPadCore

private func endpoint(_ id: String, name: String = "Port", isSource: Bool = true)
    -> MIDIEndpointInfo {
    MIDIEndpointInfo(id: id, name: name, isSource: isSource)
}

private func sameEndpoint(_ a: MIDIEndpointInfo, _ b: MIDIEndpointInfo) -> Bool {
    a.id == b.id && a.name == b.name && a.isSource == b.isSource
}

private func assertEndpoints(
    _ actual: [MIDIEndpointInfo],
    _ expected: [MIDIEndpointInfo]
) {
    #expect(actual.count == expected.count, "endpoint count mismatch")
    for (a, b) in zip(actual, expected) {
        #expect(sameEndpoint(a, b), "endpoint \(a.id) != expected \(b.id)")
    }
}

@Test func testEndpointAppearedAppendsInFirstSeenOrder() {
    let registry = EndpointRegistry()
    let a = endpoint("A"), b = endpoint("B"), c = endpoint("C")
    registry.endpointAppeared(c)
    registry.endpointAppeared(a)
    registry.endpointAppeared(b)
    assertEndpoints(registry.currentEndpoints(), [c, a, b])
}

@Test func testEndpointAppearedUpdatesExistingInPlace() {
    let registry = EndpointRegistry()
    let a = endpoint("A", name: "Old Name", isSource: true)
    let b = endpoint("B")
    registry.endpointAppeared(a)
    registry.endpointAppeared(b)
    registry.endpointAppeared(endpoint("A", name: "New Name", isSource: false))
    let updated = endpoint("A", name: "New Name", isSource: false)
    assertEndpoints(registry.currentEndpoints(), [updated, b])
}

@Test func testEndpointDisappearedRemovesEndpoint() {
    let registry = EndpointRegistry()
    let a = endpoint("A"), b = endpoint("B"), c = endpoint("C")
    registry.endpointAppeared(a)
    registry.endpointAppeared(b)
    registry.endpointAppeared(c)
    registry.endpointDisappeared(id: "B")
    assertEndpoints(registry.currentEndpoints(), [a, c])
}

@Test func testEndpointDisappearedUnknownIdIsNoOp() {
    let registry = EndpointRegistry()
    let a = endpoint("A")
    registry.endpointAppeared(a)
    registry.endpointDisappeared(id: "ZZZ")
    assertEndpoints(registry.currentEndpoints(), [a])
}
