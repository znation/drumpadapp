// MIDIService.swift — MIDI endpoint discovery, registration, and port selection.

import Foundation

/// A value-type snapshot of one discovered MIDI endpoint. The CoreMIDI
/// object id is rendered as a String so this type stays free of CoreMIDI
/// and unit-testable on any machine.
struct MIDIEndpointInfo {
    let id: String
    let name: String
    let isSource: Bool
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

/// Picks the endpoint(s) that carry pad notes.
///
/// Per PLAN.md §7: "with multiple enumerated ports, prefer the port that
/// emits pad notes, else merge all". An endpoint qualifies when its
/// deduplicated note set contains at least `PadMapper.padCount` (16)
/// distinct notes.
enum PortSelector {
    /// Returns the qualifying connections in first-seen order, or all
    /// connections when none qualify (merged fallback). Empty input
    /// returns empty.
    static func select(from connections: [MIDIConnection]) -> [MIDIConnection] {
        let qualifying = connections.filter { Set($0.notes).count >= PadMapper.padCount }
        return qualifying.isEmpty ? connections : qualifying
    }
}

/// Turns raw MIDI events into pad-relevant ones (PLAN.md §7 filtering).
///
/// Encoder CCs and function-button notes never reach this filter as
/// `PadEvent`s; unmapped notes and velocity-0 releases are dropped here.
enum MIDIFilter {
    /// True only for a note-on with velocity > 0 whose note is in
    /// `mappedNotes`.
    static func isPadNote(_ event: PadEvent, mappedNotes: Set<Int>) -> Bool {
        event.velocity > 0 && mappedNotes.contains(event.note)
    }
}
