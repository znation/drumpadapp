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
    /// The launch-time default sample rate (Hz): 48 kHz, the rate the
    /// session's voices render at when no other rate is given. Single
    /// definition — `launch` and `AppStateLaunch`'s defaults reference it
    /// instead of repeating the literal.
    static let defaultSampleRate: Double = 48_000

    @Published private(set) var isMapped: Bool
    @Published private(set) var flashingPads: [Int]
    @Published private(set) var connectionStatus: ConnectionStatus
    @Published private(set) var masterVolume: Double
    /// The pad whose recording gesture is armed (nil when idle). Set by the
    /// gesture's `.recordingStarted` action and cleared on `.stopped`; the
    /// UI gates the pad's record pulse on it.
    @Published private(set) var recordingPad: Int?

    private let session: PadSession
    private let now: () -> Double
    /// The audio backend every non-nil strike outcome plays through.
    /// Injected so tests (and previews) can record or silence playback;
    /// `launch` swaps in a started `AudioPlayback` when hardware allows.
    private var audio: PadAudio
    /// The microphone capture seam the record gesture records through.
    /// Injected so tests run headlessly; the default backend records nothing.
    private let mic: MicCapture
    /// Whether the mic actually started for the armed gesture: distinguishes
    /// "capture is running" from "gesture armed but capture failed", so a
    /// failed start can never commit a buffer from a capture that never ran.
    private var captureArmed = false
    /// One parser per endpoint id: the MIDI byte stream is per-endpoint,
    /// and CoreMIDI interleaves sources, so one endpoint's partial message
    /// must never be completed by another endpoint's bytes (a stray data
    /// byte from endpoint B would otherwise finish endpoint A's open note
    /// with B's velocity, flashing A's pad with corrupted data — or B's
    /// status byte would drop A's partial message on the floor). Bounded
    /// like the note store: one entry per endpoint id ever seen, and
    /// `midiEndpointDisappeared` drops the entry.
    private var parsers: [String: MIDIPacketParser] = [:]

    /// Creates the app state.
    ///
    /// - Throws: whatever `PadSession.init` throws (an invalid kit mapping or
    ///   an out-of-range sample rate — e.g. 0, outside
    ///   `VoicePool.minSampleRate`…`maxSampleRate` — throws before anything
    ///   is constructed, never trapping).
    init(sampleRate: Double = AppState.defaultSampleRate,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
         now: @escaping () -> Double = { Date().timeIntervalSince1970 },
         audio: PadAudio = SilentAudio(),
         mic: MicCapture = UnavailableMicCapture()) throws {
        self.session = try PadSession(sampleRate: sampleRate, kitAssignment: kitAssignment, now: now)
        self.now = now
        self.audio = audio
        self.mic = mic
        isMapped = session.isMapped
        flashingPads = session.flashingPads
        connectionStatus = session.connectionStatus
        masterVolume = session.masterVolume
    }

    /// Builds the launch-time `AppState` with real audio: preloads every
    /// pad's voice buffer from the session into a fresh `AudioPlayback` and
    /// starts it. If the engine cannot start (no audio hardware), the state
    /// keeps its default `SilentAudio` — the app stays usable silently.
    ///
    /// - Throws: whatever `PadSession.init` throws.
    static func launch(sampleRate: Double = AppState.defaultSampleRate,
                       kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
                       now: @escaping () -> Double = { Date().timeIntervalSince1970 }) throws -> AppState {
        let state = try AppState(sampleRate: sampleRate, kitAssignment: kitAssignment, now: now)
        do {
            var buffers = [Int: [Float]]()
            for pad in PadLayout.padRange {
                if let buffer = state.session.voiceBuffer(forPad: pad) {
                    buffers[pad] = buffer
                }
            }
            let playback = AudioPlayback(sampleRate: sampleRate, buffers: buffers)
            try playback.start()
            state.audio = playback
        } catch {
            // No audio hardware (or the engine refused to start): stay silent.
        }
        return state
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
        if let outcome {
            audio.play(pad: outcome.pad, gain: outcome.gain)
        }
        sync()
        return outcome
    }

    /// Advances the grid's flash expiry to the injected clock's current time
    /// and refreshes the published mirrors.
    func tickFlashExpiry() {
        session.advance(now: now())
        sync()
    }

    // MARK: - Record gesture lifecycle

    /// Starts (or manually stops) the record gesture on a pad: a fresh press
    /// begins the pending long-press, and a press while the pad records
    /// stops it manually. Drives `PadSession`'s owned `RecordingSession`
    /// with the injected clock.
    func recordPress(pad: Int) {
        handleRecordAction(session.record(pad: pad, at: now()))
    }

    /// Ends the in-flight record gesture on the held pad: a candidate
    /// long-press is cancelled, an armed recording stops manually (and,
    /// when the mic captured samples, commits them).
    func recordRelease() {
        handleRecordAction(session.release())
    }

    /// Advances the record gesture's state machine to the injected clock:
    /// arms the recording at the 0.6 s long-press threshold, or stops it at
    /// the 8 s auto-cap.
    func tickRecordGesture() {
        handleRecordAction(session.recordTick(now: now()))
    }

    /// Routes one `RecordAction` from the session: updates the published
    /// `recordingPad` mirror and drives the injected `MicCapture` seam.
    ///
    /// - `.recordingStarted`: publishes the pad and starts capture; a failed
    ///   start ends the gesture immediately so nothing stays armed.
    /// - `.stopped`: clears the mirror and commits only when capture actually
    ///   started (`captureArmed`); a committed override swaps the pad's
    ///   audio buffer through `PadAudio.replace`.
    /// - `.pendingLongPress` / `.cancelled` / nil: no state change.
    private func handleRecordAction(_ action: RecordAction?) {
        guard let action else { return }
        switch action {
        case .recordingStarted(let pad):
            recordingPad = pad
            do {
                try mic.start()
                captureArmed = true
            } catch {
                // Capture cannot run: end the gesture now so no armed state
                // survives and no buffer can commit from a capture that
                // never started.
                handleRecordAction(session.release())
            }
        case .stopped(let pad, _):
            recordingPad = nil
            guard captureArmed else { return }
            captureArmed = false
            // `try?` flattens the inner optional (SE-0230): nil covers both
            // a throw and "nothing recorded".
            guard let buffer = try? mic.stop() else { return }
            // Commit through the pool's validation and peak normalization;
            // a successful commit makes the session's buffer for the pad the
            // override, which the audio seam swaps in for playback.
            if (try? session.commitRecording(buffer, forPad: pad)) != nil,
               let override = session.voiceBuffer(forPad: pad) {
                audio.replace(pad: pad, samples: override)
            }
        case .pendingLongPress, .cancelled:
            break
        }
    }

    /// Forwards raw MIDI bytes from a CoreMIDI endpoint: decodes them with
    /// the owned `MIDIPacketParser` and routes each completed event through
    /// the session for that endpoint, then refreshes the published mirrors.
    /// The endpoint is registered as a source on first data so connection
    /// state and discovery behave as with real hardware.
    func midiData(endpointID: String, endpointName: String, bytes: [UInt8]) {
        let endpoint = MIDIEndpointInfo(id: endpointID, name: endpointName, isSource: true)
        session.endpointAppeared(endpoint)
        let parser = parsers[endpointID] ?? MIDIPacketParser()
        parsers[endpointID] = parser
        for event in parser.append(bytes) {
            if let outcome = session.handle(event, from: endpoint) {
                audio.play(pad: outcome.pad, gain: outcome.gain)
            }
        }
        sync()
    }

    /// Reports a CoreMIDI endpoint appearance to the session and refreshes
    /// the published mirrors.
    func midiEndpointAppeared(id: String, name: String) {
        session.endpointAppeared(MIDIEndpointInfo(id: id, name: name, isSource: true))
        sync()
    }

    /// Reports a CoreMIDI endpoint removal to the session (panicking the
    /// grid when it was the last endpoint) and refreshes the published
    /// mirrors.
    func midiEndpointDisappeared(id: String) {
        session.endpointDisappeared(id: id)
        // A severed stream's partial message must not be completed by a
        // later reappearance's bytes: drop the endpoint's parser state so
        // a reconnect starts a fresh parse.
        parsers.removeValue(forKey: id)
        sync()
    }

    /// Sets the session's master volume from the UI: clamps the value into
    /// `0.0...1.0` (NaN to 0.0) so the throwing core setter can never reject
    /// it, forwards, and refreshes the published mirrors.
    func setMasterVolume(_ value: Double) {
        let clamped: Double
        if value.isNaN {
            clamped = 0.0
        } else {
            clamped = min(max(value, 0.0), 1.0)
        }
        // Safe: `clamped` is within the core setter's accepted range by
        // construction, so the throw path is unreachable.
        try! session.setMasterVolume(clamped)
        sync()
    }

    /// Refreshes the published mirrors from the session, assigning only the
    /// properties whose value actually changed. `@Published` notifies on
    /// every assignment, so without this guard each MIDI event (note-offs,
    /// repeat endpoint reports) would re-render the SwiftUI grid with
    /// unchanged values.
    private func sync() {
        let mapped = session.isMapped
        if mapped != isMapped {
            isMapped = mapped
        }
        let flashing = session.flashingPads
        if flashing != flashingPads {
            flashingPads = flashing
        }
        let status = session.connectionStatus
        if status != connectionStatus {
            connectionStatus = status
        }
        let volume = session.masterVolume
        if volume != masterVolume {
            masterVolume = volume
        }
    }
}
