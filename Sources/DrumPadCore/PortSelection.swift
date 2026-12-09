// PortSelection.swift — Qualifying-port selection and pad-note filtering.

import Foundation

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
