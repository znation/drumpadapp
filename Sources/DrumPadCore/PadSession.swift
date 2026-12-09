// PadSession.swift — Event-routing core joining discovery, mapping, pool, and flash.

import Foundation

// MARK: - PadSessionOutcome

/// The result of routing one event through the session: which pad flashed,
/// at what gain, for which note, and whether the pad has a session override.
struct PadSessionOutcome {
    let pad: Int
    let gain: Double
    let note: Int
    let voiceIsOverride: Bool
}

// MARK: - PadSession

/// Pure-logic event-routing core: joins discovery (EndpointNoteStore),
/// port selection (PortSelector), mapping (PadMapper), pool (VoicePool),
/// and flash state (GridSessionState) into one "strike → flash" pipeline.
///
/// No AVFoundation, no CoreMIDI, no SwiftUI. The caller injects a clock
/// closure so tests can control time.
final class PadSession {
    private let store = EndpointNoteStore()
    private let mapper: PadMapper
    private let pool: VoicePool
    private let grid = GridSessionState()
    private let now: () -> Double

    /// Whether the mapper has completed auto-map (all 16 pads assigned).
    var isMapped: Bool { mapper.isMapped }

    /// Creates a PadSession with the given sample rate, kit assignment, and
    /// clock closure. Propagates VoicePool init errors (e.g. bad sample rate).
    init(sampleRate: Double, kitAssignment: [Int: KitSound], now: @escaping () -> Double) throws {
        self.pool = try VoicePool(sampleRate: sampleRate, kitAssignment: kitAssignment)
        self.mapper = PadMapper()
        self.now = now
    }

    /// Routes one raw hardware event. Returns nil when nothing happens
    /// (unmapped note, release, or non-pad note after mapping), else
    /// returns the outcome of flashing the triggered pad.
    ///
    /// On each event:
    /// 1. Records the event in the note store and re-runs port selection
    ///    and auto-map feeding.
    /// 2. Once mapped, checks if the event is a pad note in the selected
    ///    connections' note sets.
    /// 3. Triggers the voice pool and flashes the grid.
    func handle(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        // Step 1: Record in store, re-select ports, feed mapper until mapped.
        let wasMapped = mapper.isMapped
        store.observe(event, from: endpoint)
        feedMapperUntilMapped()

        // If mapper was not mapped before this event, the event is part of
        // discovery — return nil regardless (the acceptance criteria say the
        // *next* event after mapping triggers).
        guard wasMapped else { return nil }

        // Step 2: Filter to only pad notes from selected ports.
        let selected = PortSelector.select(from: store.connections())
        let mappedNotes = Set(selected.flatMap { $0.notes })
        guard MIDIFilter.isPadNote(event, mappedNotes: mappedNotes) else {
            return nil
        }

        // Step 3: Trigger the voice pool.
        guard let trigger = pool.trigger(event, using: mapper) else {
            return nil
        }

        // Step 4: Flash the pad and return outcome.
        let currentTime = now()
        grid.flash(pad: trigger.pad, at: currentTime)
        let isOverride = pool.hasOverride(pad: trigger.pad)
        return PadSessionOutcome(
            pad: trigger.pad,
            gain: trigger.gain,
            note: event.note,
            voiceIsOverride: isOverride
        )
    }

    /// Advances the grid's flash expiry to the given time.
    func advance(now: Double) {
        grid.advance(to: now)
    }

    /// Returns the grid's current flashing pads (ascending). Exposed for
    /// testing and UI integration.
    var flashingPads: [Int] { grid.allFlashing() }

    /// Whether the given pad is currently flashing. Exposed for testing.
    func isFlashing(pad index: Int) -> Bool { grid.isFlashing(pad: index) }

    // MARK: - Private

    /// Feeds selected connections' notes to the mapper until isMapped is true.
    /// Uses velocity 100 as a synthetic struck note for each known note.
    private func feedMapperUntilMapped() {
        guard !mapper.isMapped else { return }
        let selected = PortSelector.select(from: store.connections())
        for connection in selected {
            for note in connection.notes {
                guard !mapper.isMapped else { return }
                mapper.observe(PadEvent(note: note, velocity: 100))
            }
        }
    }
}
