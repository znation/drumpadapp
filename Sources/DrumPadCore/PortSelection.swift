// PortSelection.swift — Qualifying-port selection and pad-note filtering.

import Foundation

/// Picks the endpoint(s) that carry pad notes.
///
/// Per PLAN.md §7: "with multiple enumerated ports, prefer the port that
/// emits pad notes, else merge all". A port "emits pad notes" under the
/// range rule: it holds at least `PadMapper.padCount` (16) distinct notes
/// inside the pad-note range derived from the connections. A mixed
/// pad-plus-extra set still qualifies — junk notes mixed into an otherwise
/// valid 16-note set do not disqualify the connection — while a connection
/// whose notes all lie outside the range never qualifies.
enum PortSelector {
    /// The pad-note range, anchored by the first connection (first-seen
    /// order) whose note set holds at least `PadMapper.padCount` (16)
    /// distinct notes: its lowest note through lowest + 15. Nil when no
    /// connection holds 16 distinct notes.
    static func padNoteRange(from connections: [MIDIConnection]) -> Range<Int>? {
        for connection in connections {
            let distinct = Set(connection.notes)
            if distinct.count >= PadMapper.padCount, let lowest = distinct.min() {
                return lowest..<(lowest + PadMapper.padCount)
            }
        }
        return nil
    }

    /// Returns the qualifying connections in first-seen order, or all
    /// connections when none qualify (merged fallback). A connection
    /// qualifies iff its note set holds at least `PadMapper.padCount` (16)
    /// distinct notes inside the range from `padNoteRange(from:)`. Empty
    /// input returns empty.
    static func select(from connections: [MIDIConnection]) -> [MIDIConnection] {
        guard let range = padNoteRange(from: connections) else { return connections }
        let qualifying = connections.filter { connection in
            Set(connection.notes).intersection(range).count >= PadMapper.padCount
        }
        return qualifying.isEmpty ? connections : qualifying
    }
}

/// Turns raw MIDI events into pad-relevant ones (PLAN.md §7 filtering).
///
/// Encoder CCs and function-button notes never reach this filter as
/// `PadEvent`s; unmapped notes, out-of-range notes (outside 0–127, which no
/// hardware pad can send) and velocity-0 releases are dropped here.
enum MIDIFilter {
    /// True only for a note-on with velocity > 0 whose note lies in the MIDI
    /// note range 0–127 and is in `mappedNotes`.
    static func isPadNote(_ event: PadEvent, mappedNotes: Set<Int>) -> Bool {
        event.velocity > 0
            && (0...127).contains(event.note)
            && mappedNotes.contains(event.note)
    }
}
