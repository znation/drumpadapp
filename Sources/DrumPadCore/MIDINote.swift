// MIDINote.swift — The single definition of the MIDI note-number range.

import Foundation

// MARK: - MIDINote

/// The MIDI note-number contract (0–127): the single definition every
/// note-range check in the core derives from — the note-index analogue of
/// `PadLayout.padRange` for pad indices.
///
/// No hardware pad can send a note outside this range, so out-of-range notes
/// are never pad strikes: each site keeps its own contract (throwing,
/// returning nil, or ignoring the event) but agrees on the boundary itself.
public enum MIDINote {
    /// The valid MIDI note-number range, 0...127.
    public static let range: ClosedRange<Int> = 0...127

    /// Whether `note` is a valid MIDI note number (0–127): the shared
    /// predicate the note-range guards use to reject out-of-range notes
    /// (throwing, returning nil, or ignoring them per each API's contract).
    public static func isValid(_ note: Int) -> Bool {
        range.contains(note)
    }
}
