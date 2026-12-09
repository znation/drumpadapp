// AppState.swift — MainActor bridge between the SwiftUI view tree and
// DrumPadCore's PadSession, with an injectable clock so tests control
// flash expiry.

import Foundation
import DrumPadCore

/// Owns the `PadSession` and mirrors its mapping, flash, and connection
/// state as `@Published` properties the view can observe.
///
/// The clock is injected (`now: @escaping () -> Double`, default wall-clock)
/// so tests drive flash expiry deterministically. `feed(note:velocity:)`
/// simulates a strike from a stand-in endpoint; `tickFlashExpiry()` advances
/// the grid's flash timer to the injected clock's current time.
@MainActor
final class AppState: ObservableObject {
    @Published private(set) var isMapped: Bool
    @Published private(set) var flashingPads: [Int]
    @Published private(set) var connectionStatus: ConnectionStatus

    private let session: PadSession
    private let now: () -> Double

    /// Creates the app state.
    ///
    /// - Throws: whatever `PadSession.init` throws (an invalid kit mapping or
    ///   an out-of-range sample rate — e.g. 0, outside
    ///   `VoicePool.minSampleRate`…`maxSampleRate` — throws before anything
    ///   is constructed, never trapping).
    init(sampleRate: Double = 48_000,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
         now: @escaping () -> Double = { Date().timeIntervalSince1970 }) throws {
        self.session = try PadSession(sampleRate: sampleRate, kitAssignment: kitAssignment, now: now)
        self.now = now
        isMapped = session.isMapped
        flashingPads = session.flashingPads
        connectionStatus = session.connectionStatus
    }

    /// Simulates one strike from the stand-in endpoint: the endpoint is
    /// registered first (so discovery and connection state behave as with
    /// real hardware), then the event is routed through the session.
    /// Returns the session outcome (nil during discovery and for unmapped
    /// notes), and refreshes the published mirrors.
    @discardableResult
    func feed(note: Int, velocity: Int) -> PadSessionOutcome? {
        let endpoint = MIDIEndpointInfo(id: "simulated", name: "Simulated SMC-PAD", isSource: true)
        session.endpointAppeared(endpoint)
        let outcome = session.handle(PadEvent(note: note, velocity: velocity), from: endpoint)
        sync()
        return outcome
    }

    /// Advances the grid's flash expiry to the injected clock's current time
    /// and refreshes the published mirrors.
    func tickFlashExpiry() {
        session.advance(now: now())
        sync()
    }

    private func sync() {
        isMapped = session.isMapped
        flashingPads = session.flashingPads
        connectionStatus = session.connectionStatus
    }
}
