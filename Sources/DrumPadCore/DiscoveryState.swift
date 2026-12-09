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
    /// Ids marked dormant by an endpoint disappearance. A dormant collector
    /// is excluded from `liveConnections()` but keeps accumulating notes, so
    /// a reappearance (via `markLive`) re-arms the endpoint's stored notes
    /// without re-discovery.
    private var dormantIds: Set<String> = []

    /// The number of collectors currently held. Bounded by the number of
    /// distinct endpoint ids ever observed: a disappeared endpoint's collector
    /// is kept (dormant) so its notes re-arm on reappearance, and every id
    /// passed to `remove` stops being held.
    var collectorCount: Int { collectors.count }

    /// Records an event from `info`, creating the collector for `info.id` on
    /// its first event. A reappearing id updates that collector's endpoint
    /// info in place, keeping its position. Events with notes outside the
    /// MIDI note range 0–127 are ignored by the collector, so they never
    /// enter the store's connection note sets.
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

    /// Snapshots in first-seen endpoint order, dormant collectors included.
    /// Kept as the discovery-side input (mapper feeding) and for callers that
    /// want the full history; the strike gate uses `liveConnections()`.
    func connections() -> [MIDIConnection] {
        collectors.map { $0.connection() }
    }

    /// Marks `id` dormant: its collector (if any) is excluded from
    /// `liveConnections()` from now on, but keeps accumulating notes so a
    /// reappearance re-arms without re-discovery. Marking an id with no
    /// collector yet plants the mark anyway: a collector that later appears
    /// for that id (an event arriving for an id whose disappearance was
    /// reported) starts out dormant, so a vanished endpoint's pads stay
    /// silent until `markLive` clears the mark.
    func markDisappeared(id: String) {
        dormantIds.insert(id)
    }

    /// Clears `id`'s dormant mark, putting its collector (if one exists) back
    /// into `liveConnections()` with the notes it accumulated. Clearing an
    /// unmarked id is a no-op.
    func markLive(id: String) {
        dormantIds.remove(id)
    }

    /// True unless `id` carries a dormant mark. Ids never seen carry no mark,
    /// so they are live by definition — liveness says nothing about having a
    /// collector; use `liveConnections()` for that.
    func isLive(id: String) -> Bool {
        dormantIds.contains(id) == false
    }

    /// Snapshots the live collectors in first-seen endpoint order. Dormant
    /// collectors — endpoints whose disappearance was reported — are excluded
    /// so a vanished endpoint's notes never fill the strike gate.
    func liveConnections() -> [MIDIConnection] {
        collectors
            .filter { dormantIds.contains($0.endpointInfo.id) == false }
            .map { $0.connection() }
    }

    /// Drops the collector for `id`, if one exists; removing an unknown id
    /// is a no-op. Endpoint disappearance uses `markDisappeared` instead (the
    /// notes must survive for a re-arming reappearance); `remove` remains the
    /// way to bound the store when a collector is known to be finished with.
    func remove(id: String) {
        collectors.removeAll { $0.endpointInfo.id == id }
        dormantIds.remove(id)
    }
}
