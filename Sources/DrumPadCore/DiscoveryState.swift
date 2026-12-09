// DiscoveryState.swift — Per-endpoint note collectors and the discovery note store.

import Foundation

/// Accumulates the distinct pad note numbers observed from one MIDI endpoint.
///
/// The collector is pure event bookkeeping: it records every distinct struck
/// note it sees, with no cap — qualification at 16 notes is `PortSelector`'s
/// rule, not the collector's. Velocity-0 events are releases and are ignored:
/// they are not strikes, so they never occupy a distinct-note slot, whatever
/// their number happens to be. Notes outside the MIDI note range 0–127 are
/// rejected at the boundary (see `observe`).
final class NoteCollector {
    /// The latest endpoint info seen for this collector's id. Settable by
    /// `EndpointNoteStore` to refresh in place on reappearance; read via
    /// `endpointInfo`.
    fileprivate(set) var info: MIDIEndpointInfo
    /// Distinct struck notes seen from this endpoint so far. Releases are
    /// never recorded, so the set only ever grows.
    private(set) var notes: Set<Int> = []

    /// Starts collecting for `endpoint`; no notes yet.
    init(endpoint: MIDIEndpointInfo) {
        self.info = endpoint
    }

    /// The endpoint this collector observes.
    var endpointInfo: MIDIEndpointInfo { info }

    /// Records a struck note.
    ///
    /// The velocity guard keeps the collector's "distinct struck notes" contract
    /// whole: the collector's output feeds both `PortSelector`'s qualification
    /// and `PadSession.feedMapperUntilMapped` (which re-synthesizes each note
    /// as a strike), so a release that leaked in here would occupy a
    /// distinct-note slot despite no such strike ever arriving — and a stream
    /// of garbage/CC releases could push discovery across the 16-note
    /// qualification without any real strike. Notes outside the MIDI note
    /// range 0–127 are likewise ignored: no hardware pad could send them,
    /// they can never become a mapping, and recording them would only inflate
    /// the distinct-note count that qualifies an endpoint for port selection.
    ///
    /// - Parameter event: The event. Events with `velocity <= 0` are releases
    ///   and are ignored, as are notes outside the MIDI note range 0–127.
    func observe(_ event: PadEvent) {
        guard event.velocity > 0, (0...127).contains(event.note) else { return }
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

    /// The number of collectors currently held. The store is bounded by the
    /// live endpoint population: every id passed to `remove` stops being
    /// held, so an endpoint that disconnects and reconnects repeatedly never
    /// leaves a collector behind.
    var collectorCount: Int { collectors.count }

    /// Records an event from `info`, creating the collector for `info.id` on
    /// its first event. A reappearing id updates that collector's endpoint
    /// info in place, keeping its position.
    func observe(_ event: PadEvent, from info: MIDIEndpointInfo) {
        if let index = collectors.firstIndex(where: { $0.endpointInfo.id == info.id }) {
            // Refresh the endpoint info in place (preserving the notes and
            // the collector's position); releases are ignored, so this never
            // changes the collected notes.
            collectors[index].info = info
            collectors[index].observe(event)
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

    /// Drops the collector for `id`, if one exists; removing an unknown id
    /// is a no-op. Called when an endpoint disappears so its notes stop
    /// feeding port selection — a vanished endpoint must never keep its
    /// (possibly stale) note set in the selected connections.
    func remove(id: String) {
        collectors.removeAll { $0.endpointInfo.id == id }
    }
}
