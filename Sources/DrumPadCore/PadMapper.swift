import Foundation

/// A MIDI note event, decoupled from CoreMIDI so the mapping logic is pure
/// and unit-testable. Velocity 0 means "release" (SMC-PAD sends note-on
/// velocity 0 for releases; one-shots must not retrigger).
struct PadEvent {
    let note: Int
    let velocity: Int
}

/// Maps hardware pad note numbers to on-screen pad indices 0–15.
///
/// Auto-map (default, zero-config): collects distinct note numbers as they
/// arrive; once 16 distinct notes have been seen, sorts them ascending and
/// assigns pads 0–15 in that order (reading order). Works for both the
/// 1–16 and 101–116 presets with no user configuration. Notes arriving
/// after mapping is complete are ignored for mapping purposes.
///
/// Manual overrides via `remap(note:toPad:)` survive later auto-map
/// observations; remapping onto an occupied pad displaces the note that
/// held it (leaving that note unmapped).
final class PadMapper {
    /// Number of distinct notes that complete an auto-map.
    static let padCount = 16

    /// note number → pad index (0–15)
    private(set) var padForNote: [Int: Int] = [:]

    /// Distinct note numbers seen so far, in arrival order.
    private var observedNotes: [Int] = []

    /// Pad index → note number bound to it (includes manual overrides).
    private var noteForPad: [Int: Int] = [:]

    /// Notes that were manually remapped before auto-map completed.
    /// These bindings survive auto-map.
    private var manuallyRemappedNotes: Set<Int> = []

    /// True once auto-map has assigned all 16 pads.
    private(set) var isMapped: Bool = false

    /// Returns the pad index for a note event, or `nil` when the note is
    /// unmapped, the event is a release (velocity 0), or auto-map has not
    /// yet completed.
    func note(_ event: PadEvent) -> Int? {
        guard event.velocity > 0 else { return nil }
        return padForNote[event.note]
    }

    /// Observes an event for auto-map purposes. Distinct note numbers are
    /// collected until 16 have been seen; then pads 0–15 are assigned in
    /// ascending note order. Events after mapping is complete are ignored
    /// for mapping.
    func observe(_ event: PadEvent) {
        guard !isMapped else { return }
        // Releases (velocity 0) are ignored for mapping (PLAN.md §7): only
        // struck notes occupy the 16 distinct-note slots.
        guard event.velocity > 0 else { return }
        if !observedNotes.contains(event.note) {
            observedNotes.append(event.note)
        }
        if observedNotes.count == Self.padCount {
            completeAutoMap()
        }
    }

    /// Maps velocity 1–127 linearly onto gain 0.3–1.0. Velocity 0 returns
    /// 0.3 (never used for triggering, but must not crash or go negative).
    /// Velocities outside 0–127 are clamped into range.
    func gain(for velocity: Int) -> Double {
        let v = min(max(velocity, 0), 127)
        guard v > 0 else { return 0.3 }
        return 0.3 + (1.0 - 0.3) * Double(v - 1) / Double(127 - 1)
    }

    /// Manually binds one note to one pad. Throws when `note` is outside the
    /// MIDI note range 0–127 (`RemapError.noteOutOfRange`) or `pad` is out of
    /// 0–15 (`RemapError.padOutOfRange`). If `pad` is already bound to a
    /// different note, that note is displaced: it is unbound and left unmapped.
    /// The moved note's previous pad, if any, is freed. Remapped bindings
    /// survive later auto-map observations.
    ///
    /// The note-range guard keeps manual bindings loadable: `RemapPersistence`
    /// rejects any persisted binding whose note lies outside 0–127, so an
    /// unvalidated note here would let a grown-up bind a note the hardware can
    /// never send and then have the whole saved mapping discarded as garbage on
    /// relaunch — the remap silently vanishing.
    func remap(note: Int, toPad pad: Int) throws {
        guard (0...127).contains(note) else {
            throw RemapError.noteOutOfRange(note)
        }
        guard (0..<Self.padCount).contains(pad) else {
            throw RemapError.padOutOfRange(pad)
        }
        // Displace the destination pad's existing note, if any: it is
        // unbound and left unmapped.
        if let existing = noteForPad[pad], existing != note {
            padForNote[existing] = nil
        }
        // Unbind the note's previous pad, if any.
        if let oldPad = padForNote[note] {
            noteForPad[oldPad] = nil
        }
        padForNote[note] = pad
        noteForPad[pad] = note
        manuallyRemappedNotes.insert(note)
    }

    enum RemapError: Error, Equatable {
        /// The note lies outside the MIDI note range 0–127, so no hardware pad
        /// could ever send it and the binding could not be persisted.
        case noteOutOfRange(Int)
        /// The pad index lies outside 0–15.
        case padOutOfRange(Int)
    }

    private func completeAutoMap() {
        let sorted = observedNotes.sorted()
        for (pad, noteNumber) in sorted.enumerated() {
            // Manual overrides win: a note that was remapped before
            // auto-map keeps its manual binding.
            if manuallyRemappedNotes.contains(noteNumber) { continue }
            // A pad already bound to a different note by `remap` keeps
            // its binding; the auto-mapped note for that pad stays
            // unmapped rather than stealing it.
            if let existing = noteForPad[pad], existing != noteNumber { continue }
            padForNote[noteNumber] = pad
            noteForPad[pad] = noteNumber
        }
        isMapped = true
    }
}
