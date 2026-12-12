// MIDIVelocity.swift — The single definition of the MIDI velocity range.

import Foundation

// MARK: - MIDIVelocity

/// The MIDI velocity contract (0–127): the single definition every
/// velocity-boundary derivation in the core comes from — the velocity
/// analogue of `MIDINote.range` for note numbers.
///
/// MIDI 1.0 keeps velocity 7-bit structurally (the packet parser can never
/// emit an out-of-range value), but defensive consumers — the gain mapping's
/// clamp, the app layer's full-level tap velocity — derive their boundary
/// from this range rather than fresh literals, so a boundary change moves
/// every site at once.
public enum MIDIVelocity {
    /// The valid MIDI velocity range, 0...127.
    public static let range: ClosedRange<Int> = 0...127
}
