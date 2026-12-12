// MIDIService.swift — MIDI endpoint types and the endpoint registry.

import Foundation

/// A value-type snapshot of one discovered MIDI endpoint. The CoreMIDI
/// object id is rendered as a String so this type stays free of CoreMIDI
/// and unit-testable on any machine.
public struct MIDIEndpointInfo: Sendable {
    public let id: String
    public let name: String
    public let isSource: Bool

    public init(id: String, name: String, isSource: Bool) {
        self.id = id
        self.name = name
        self.isSource = isSource
    }
}

/// Note numbers observed from one endpoint, deduplicated and ascending.
struct MIDIConnection {
    let endpoint: MIDIEndpointInfo
    let notes: [Int]
}

/// Tracks MIDI endpoints as they appear and disappear.
///
/// Endpoints are kept in first-seen order; reappearance of an existing id
/// updates its info in place without changing its position, and removing
/// an unknown id is a no-op.
final class EndpointRegistry {
    private var endpoints: [MIDIEndpointInfo] = []

    /// Registers an endpoint. A new id is appended; an id already present
    /// is updated in place, keeping its position.
    func endpointAppeared(_ info: MIDIEndpointInfo) {
        if let index = endpoints.firstIndex(where: { $0.id == info.id }) {
            endpoints[index] = info
        } else {
            endpoints.append(info)
        }
    }

    /// Removes the endpoint with `id`. Removing an unknown id is a no-op.
    func endpointDisappeared(id: String) {
        endpoints.removeAll { $0.id == id }
    }

    /// The currently registered endpoints, in first-seen order.
    func currentEndpoints() -> [MIDIEndpointInfo] {
        endpoints
    }
}

