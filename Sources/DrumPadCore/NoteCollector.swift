// NoteCollector.swift — Per-endpoint note accumulation for auto-map discovery.

import Foundation

/// Accumulates the distinct pad note numbers observed from one MIDI endpoint.
///
/// The collector is pure event bookkeeping: it records every distinct struck
/// note it sees, with no cap — qualification at 16 notes is `PortSelector`'s
/// rule, not the collector's. Velocity-0 events are releases and are ignored.
final class NoteCollector {
    private let info: MIDIEndpointInfo
    /// Distinct struck notes seen from this endpoint so far. Releases are
    /// never recorded, so the set only ever grows.
    private(set) var notes: Set<Int> = []

    /// Starts collecting for `endpoint`; no notes yet.
    init(endpoint: MIDIEndpointInfo) {
        self.info = endpoint
    }

    /// The endpoint this collector observes.
    var endpointInfo: MIDIEndpointInfo { info }

    /// Records an event. Releases (velocity 0) are ignored; otherwise the
    /// note is added when not already present.
    func observe(_ event: PadEvent) {
        guard event.velocity > 0 else { return }
        notes.insert(event.note)
    }

    /// A snapshot of this endpoint and its notes, ascending.
    func connection() -> MIDIConnection {
        MIDIConnection(endpoint: info, notes: notes.sorted())
    }
}

/// One `NoteCollector` per endpoint id, in first-seen order.
///
/// The store's output is `PortSelector.select(from:)`'s exact input type
/// (`[MIDIConnection]`), so the app milestone wires `connections()` straight
/// into `PortSelector` with no glue. Identity bookkeeping stays in
/// `EndpointRegistry`; this store only tracks events.
final class EndpointNoteStore {
    private var collectors: [NoteCollector] = []

    /// Records an event from `info`, creating the collector for `info.id` on
    /// its first event. A reappearing id updates that collector's endpoint
    /// info in place, keeping its position.
    func observe(_ event: PadEvent, from info: MIDIEndpointInfo) {
        if let index = collectors.firstIndex(where: { $0.endpointInfo.id == info.id }) {
            // Preserve the notes already collected; only the endpoint info
            // is refreshed from the latest snapshot passed for this id.
            let notes = collectors[index].connection().notes
            let collector = NoteCollector(endpoint: info)
            notes.forEach { collector.observe(PadEvent(note: $0, velocity: 1)) }
            collector.observe(event)
            collectors[index] = collector
        } else {
            let collector = NoteCollector(endpoint: info)
            collector.observe(event)
            collectors.append(collector)
        }
    }

    /// Snapshots in first-seen endpoint order.
    func connections() -> [MIDIConnection] {
        collectors.map { $0.connection() }
    }
}
