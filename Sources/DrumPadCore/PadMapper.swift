// PadMapper.swift — Note-to-pad mapping with auto-map and manual remap.

import Foundation

/// A MIDI note event, decoupled from CoreMIDI so the mapping logic is pure
/// and unit-testable. Velocity 0 means "release" (SMC-PAD sends note-on
/// velocity 0 for releases; one-shots must not retrigger).
public struct PadEvent {
    public let note: Int
    public let velocity: Int

    public init(note: Int, velocity: Int) {
        self.note = note
        self.velocity = velocity
    }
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
    /// Number of distinct notes that complete an auto-map — one per grid
    /// pad, from `PadLayout.padRange`'s single definition.
    static let padCount = PadLayout.padRange.count

    /// note number → pad index (0–15)
    private(set) var padForNote: [Int: Int] = [:]

    /// Distinct note numbers seen so far, in arrival order.
    private var observedNotes: [Int] = []

    /// How many distinct notes discovery has collected so far — the
    /// "N/16" progress the top bar's status line shows. Bounded by
    /// `padCount`: `observe` ignores events once auto-map has completed,
    /// so the count can never exceed 16.
    var observedNoteCount: Int { observedNotes.count }

    /// Pad index → note number bound to it (includes manual overrides).
    private(set) var noteForPad: [Int: Int] = [:]

    /// Notes that were manually remapped before auto-map completed.
    /// These bindings survive auto-map.
    private var manuallyRemappedNotes: Set<Int> = []

    /// True once auto-map has assigned all 16 pads.
    private(set) var isMapped: Bool = false

    /// True when at least one manual binding exists. Callers use this to
    /// protect a grown-up's remapped configuration: a session holding manual
    /// bindings never silently re-derives its map (the bank-switch re-arm in
    /// `PadSession` gates on `!hasManualBindings`).
    var hasManualBindings: Bool { !manuallyRemappedNotes.isEmpty }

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
    /// for mapping. Only strikes with notes in the MIDI note range 0–127
    /// are collected: an out-of-range note is not a pad strike (no hardware
    /// pad can send it), so it must never occupy one of the 16 auto-map
    /// slots or displace a genuine pad note.
    func observe(_ event: PadEvent) {
        guard !isMapped else { return }
        // Releases (velocity 0) are ignored for mapping (PLAN.md §7): only
        // struck notes occupy the 16 distinct-note slots.
        guard event.velocity > 0 else { return }
        // The same 0–127 contract `remap` and `restore` enforce: out-of-range
        // notes are skipped, not recorded.
        guard MIDINote.isValid(event.note) else { return }
        if !observedNotes.contains(event.note) {
            observedNotes.append(event.note)
        }
        if observedNotes.count == Self.padCount {
            completeAutoMap()
        }
    }

    /// Maps velocity 1–127 linearly onto gain 0.3–1.0. Velocity 0 returns
    /// 0.3 (never used for triggering, but must not crash or go negative).
    /// Velocities outside `MIDIVelocity.range` are clamped into range — the
    /// clamp bounds and the formula's top velocity both derive from the
    /// single definition, never fresh literals.
    func gain(for velocity: Int) -> Double {
        let v = min(max(velocity, MIDIVelocity.range.lowerBound), MIDIVelocity.range.upperBound)
        guard v > 0 else { return 0.3 }
        return 0.3 + (1.0 - 0.3) * Double(v - 1) / Double(MIDIVelocity.range.upperBound - 1)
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
        guard MIDINote.isValid(note) else {
            throw RemapError.noteOutOfRange(note)
        }
        guard PadLayout.isValid(pad) else {
            throw RemapError.padOutOfRange(pad)
        }
        bind(note: note, toPad: pad)
    }

    /// A snapshot of the manual bindings: each manually remapped note and
    /// the pad it is bound to — exactly the dictionary shape
    /// `RemapPersistence.encode` takes and the one a grown-up's remaps should
    /// survive relaunch by. Auto-mapped bindings are excluded: they re-derive
    /// from the note stream every launch, so persisting them as overrides
    /// would freeze a snapshot of one session's hardware into the saved map.
    func bindings() -> [Int: Int] {
        var result: [Int: Int] = [:]
        for (note, pad) in padForNote where manuallyRemappedNotes.contains(note) {
            result[note] = pad
        }
        return result
    }

    /// Re-applies persisted bindings, each `(note, pad)` pair through the
    /// same displacement path as `remap(note:toPad:)`, so a persisted binding
    /// onto an occupied pad behaves exactly as a live remap would.
    /// Pairs whose note is outside 0–127 or pad outside 0–15 are skipped,
    /// not thrown: persisted data can be garbage or from older hardware, and
    /// restore degrades to "skip the bad pair, keep the rest".
    func restore(bindings: [Int: Int]) {
        for (note, pad) in bindings {
            guard MIDINote.isValid(note) else { continue }
            guard PadLayout.isValid(pad) else { continue }
            bind(note: note, toPad: pad)
        }
    }

    /// Displaces any existing note on the destination pad, unbinds the
    /// note's previous pad, writes both dictionary entries, and marks the
    /// note as manually remapped. Shared by `remap(note:toPad:)` and
    /// `restore(bindings:)` so the displacement semantics cannot drift.
    private func bind(note: Int, toPad pad: Int) {
        if let existing = noteForPad[pad], existing != note {
            padForNote[existing] = nil
        }
        if let oldPad = padForNote[note] {
            noteForPad[oldPad] = nil
        }
        padForNote[note] = pad
        noteForPad[pad] = note
        manuallyRemappedNotes.insert(note)
    }

    /// Returns the mapper to its freshly-constructed state: no pad
    /// bindings, no observed notes, no manual bindings, and `isMapped`
    /// false. Auto-map then re-derives from the note stream exactly as a
    /// first launch does — the core operation behind the grown-ups "reset
    /// to auto-map".
    func clearManualBindings() {
        padForNote = [:]
        noteForPad = [:]
        observedNotes = []
        manuallyRemappedNotes = []
        isMapped = false
    }

    /// Decodes persisted bindings with `RemapPersistence.decodeBindingData`
    /// and restores them via `restore(bindings:)`. Returns false — leaving the
    /// mapper untouched — when the data is malformed or holds out-of-range
    /// bindings, so the caller can tell "restored" from "corrupt storage"
    /// without catching.
    func restore(from data: Data) -> Bool {
        guard let decoded = try? RemapPersistence.decodeBindingData(data) else {
            return false
        }
        restore(bindings: decoded)
        return true
    }

    /// Rejection reasons from `remap(note:toPad:)`.
    enum RemapError: Error, Equatable {
        /// The note lies outside the MIDI note range 0–127, so no hardware pad
        /// could ever send it and the binding could not be persisted.
        case noteOutOfRange(Int)
        /// The pad index lies outside 0–15.
        case padOutOfRange(Int)
    }

    /// Binds pads 0–15 to the sorted distinct observed notes, skipping notes
    /// with a manual binding and pads already bound by a manual remap.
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
