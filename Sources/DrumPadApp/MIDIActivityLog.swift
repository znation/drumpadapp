// MIDIActivityLog.swift — The grown-ups "Controller activity" monitor's
// storage: an in-memory, capped, newest-first record of every decoded MIDI
// event the app routes. No clock, no persistence — insertion order is the
// record, and the log vanishes on relaunch.

import Foundation

/// One recorded MIDI event: which endpoint sent it, its note and velocity,
/// and the pad the event routed to (nil when it mapped to no pad — a
/// discovery feed, an unmapped note, a velocity-0 release, or a strike
/// consumed by learn mode).
struct MIDIActivityEntry: Equatable {
    let endpointName: String
    let note: Int
    let velocity: Int
    let pad: Int?
}

/// The controller-activity log: entries newest-first, capped so the monitor
/// cannot grow without bound. Pure value semantics — `AppState` owns one and
/// mirrors it into a `@Published` property.
struct MIDIActivityLog: Equatable {
    /// The most entries the log ever holds; `append` evicts the oldest beyond
    /// this.
    static let capacity = 32

    private(set) var entries: [MIDIActivityEntry] = []

    /// Records one event at the front, evicting the oldest entries beyond
    /// `capacity`.
    mutating func append(_ entry: MIDIActivityEntry) {
        entries.insert(entry, at: 0)
        if entries.count > Self.capacity {
            entries.removeLast(entries.count - Self.capacity)
        }
    }

    /// Empties the log.
    mutating func clear() {
        entries.removeAll()
    }
}
