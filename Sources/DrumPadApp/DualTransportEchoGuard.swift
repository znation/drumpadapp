// DualTransportEchoGuard.swift — the SMC-PAD exposes Bluetooth and USB-C
// MIDI endpoints at once, so one physical strike arrives over both
// transports. This guard drops the duplicate note-on so the voice pool
// triggers once and the grid pad flashes once.

import DrumPadCore

/// Drops dual-transport echo note-ons: a note-on whose note number's last
/// accepted note-on came from a **different** endpoint within
/// `windowSeconds` is the same physical strike arriving over a second
/// transport, and is reported as an echo instead of being routed.
///
/// Pure policy state — it knows nothing of sessions, routing, or playback;
/// `AppState.routeStrike` consults it before routing and logs the verdict
/// either way. Every guard-eligible note-on that is not an echo records
/// `(endpointID, time)` for its note, so the map stays bounded at ≤128
/// entries like the note store; an echo leaves the first copy's record
/// standing. Velocity-0 releases and invalid notes are never guard-eligible
/// (`PadSession.handle` drops them anyway). A single-transport session is
/// unchanged: the different-endpoint condition never holds.
struct DualTransportEchoGuard {
    /// Dual-transport echo window, in seconds: the documented Bluetooth-MIDI
    /// transport latency (~10–30 ms) with margin. An echo must arrive
    /// STRICTLY later than the first copy (`time > last.time`): the
    /// documented BLE latency is positive, and two events at the same clock
    /// instant are not a latency copy (fake-clock fixtures and genuine
    /// simultaneous sources stay routable).
    static let windowSeconds: Double = 0.05

    /// Per-note last accepted note-on: endpoint id + clock time, keyed by
    /// note number.
    private var lastAcceptedNoteOnByNote: [Int: (endpointID: String, time: Double)] = [:]

    /// Consumes one decoded note-on and returns true when it is a
    /// dual-transport echo — a guarded note-on whose note's last accepted
    /// note-on came from a different endpoint strictly later than it, within
    /// the window. Guard-eligible non-echoes record their `(endpointID,
    /// time)`; echoes and non-guarded events (velocity 0, invalid note) do
    /// not.
    mutating func observe(note: Int, velocity: Int, endpointID: String, time: Double) -> Bool {
        guard velocity > 0, MIDINote.isValid(note) else { return false }
        if let last = lastAcceptedNoteOnByNote[note],
           last.endpointID != endpointID,
           time > last.time,
           time - last.time < Self.windowSeconds {
            return true
        }
        lastAcceptedNoteOnByNote[note] = (endpointID, time)
        return false
    }
}
