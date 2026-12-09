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
    /// The pad-note range: the lowest note that starts a fully populated
    /// 16-note window (16 consecutive notes) in the first connection
    /// (first-seen order) holding one. Nil when no connection holds 16
    /// consecutive notes.
    ///
    /// The anchor is a *populated window's* start, not the set's absolute
    /// minimum: a stray note below the preset (a bank message, a stuck note)
    /// would otherwise shift the window off the pads the controller actually
    /// emits, costing the pad port its qualification and dropping selection
    /// to the merged fallback where junk ports route too.
    static func padNoteRange(from connections: [MIDIConnection]) -> Range<Int>? {
        for connection in connections {
            let sorted = Set(connection.notes).sorted()
            guard sorted.count >= PadMapper.padCount else { continue }
            // A window of 16 consecutive notes is 16 adjacent entries of the
            // sorted set, so the first such run starts the range. Ascending
            // scan keeps the lowest start, matching the reading-order anchor.
            for start in 0...(sorted.count - PadMapper.padCount)
            where sorted[start + PadMapper.padCount - 1] - sorted[start] == PadMapper.padCount - 1 {
                return sorted[start]..<(sorted[start] + PadMapper.padCount)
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
            && MIDINote.isValid(event.note)
            && mappedNotes.contains(event.note)
    }
}
