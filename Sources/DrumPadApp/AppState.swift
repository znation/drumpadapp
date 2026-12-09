// AppState.swift — MainActor bridge between the SwiftUI view tree and
// DrumPadCore's PadSession: the injectable clock drives flash expiry and the
// record gesture; learn-mode remap bindings, the mic-capture/permission
// seams, and the haptics trigger all live here too.

import Foundation
import DrumPadCore

/// Owns the `PadSession` and mirrors its mapping, flash, and connection
/// state as `@Published` properties the view can observe.
///
/// The clock is injected (`now: @escaping () -> Double`, default the
/// monotonic `defaultClock`) so tests drive flash expiry deterministically. `feed(note:velocity:)`
/// simulates a strike from a stand-in endpoint; `tickFlashExpiry()` advances
/// the grid's flash timer to the injected clock's current time.
@MainActor
final class AppState: ObservableObject {
    /// The launch-time default sample rate (Hz): 48 kHz, the rate the
    /// session's voices render at when no other rate is given. Single
    /// definition — `launch` and `AppStateLaunch`'s defaults reference it
    /// instead of repeating the literal.
    static let defaultSampleRate: Double = 48_000

    /// The default clock: the monotonic system uptime, not the wall clock.
    /// Every consumer of `now` measures a duration — flash expiry
    /// (`strike time + 0.2 s`), and the record gesture's long-press threshold
    /// and auto-cap — so a wall-clock step (NTP correction, a grown-up
    /// changing the time, sleep/wake resync) would corrupt them: a backward
    /// step leaves struck pads flashing until the clock catches up (minutes
    /// on a big correction), and a forward step expires flashes instantly.
    /// Uptime never steps, so durations stay correct. Single definition —
    /// `init` and `launch` default to it instead of repeating a closure.
    static let defaultClock: () -> Double = { ProcessInfo.processInfo.systemUptime }

    @Published private(set) var isMapped: Bool
    @Published private(set) var flashingPads: [Int]
    @Published private(set) var connectionStatus: ConnectionStatus
    @Published private(set) var masterVolume: Double
    /// The pad whose recording gesture is armed (nil when idle). Set by the
    /// gesture's `.recordingStarted` action and cleared on `.stopped`; the
    /// UI gates the pad's record pulse on it.
    @Published private(set) var recordingPad: Int?
    /// The pad whose strike the app is learning (nil when idle). Set by
    /// `startLearning(pad:)`; the next note-on with velocity > 0 and a valid
    /// note binds to this pad instead of triggering, then the mode clears.
    @Published private(set) var learningPad: Int?
    /// The kit's display name (from `KitAssignment`), shown in the top bar
    /// and the grown-ups sheet's About section. Immutable for a state's life.
    @Published private(set) var kitName: String

    private let session: PadSession
    /// The pad→sound mapping the session was built with, kept for the grid's
    /// per-sound colors (`kitSound(forPad:)`). Same values `PadSession`
    /// validated at init; never mutated.
    private let kitSoundMap: [Int: KitSound]
    private let now: () -> Double
    /// The audio backend every non-nil strike outcome plays through.
    /// Injected so tests (and previews) can record or silence playback;
    /// `launch` swaps in a started `AudioPlayback` when hardware allows.
    private var audio: PadAudio
    /// The microphone capture seam the record gesture records through.
    /// Injected so tests run headlessly; the default backend records nothing.
    /// `launch` swaps in the real `AVMicCapture` backend.
    private var mic: MicCapture
    /// The microphone-permission seam gating the record gesture: presses no-op
    /// while access is not granted. Injected so tests never hit the system
    /// dialog; the default grants so dev builds proceed.
    private let permission: MicPermissionProvider
    /// The remap persistence seam: bindings load from it at init (so a
    /// relaunch reconstructs the remapped session) and a successful learn-
    /// mode bind saves to it. `NoRemapStore` is the default so tests and
    /// previews persist nothing; `launch` swaps in `UserDefaultsRemapStore`.
    private let remapStore: RemapStore
    /// The haptics seam every non-nil strike outcome fires beside its audio
    /// playback. Injected so tests can count triggers and haptics-less hosts
    /// stay silent; `launch` swaps in whatever `launchDefaultHaptics()`
    /// supports (or `SilentHaptics` when CoreHaptics is unavailable).
    private let haptics: PadHaptics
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
         kitName: String = KitAssignment.defaultKit.name,
         now: @escaping () -> Double = AppState.defaultClock,
         audio: PadAudio = SilentAudio(),
         mic: MicCapture = UnavailableMicCapture(),
         permission: MicPermissionProvider = GrantedMicPermissionProvider(),
         remapStore: RemapStore = NoRemapStore(),
         haptics: PadHaptics = SilentHaptics()) throws {
        let savedBindings = remapStore.load()
        self.session = try PadSession(sampleRate: sampleRate, kitAssignment: kitAssignment, now: now,
                                      savedBindings: savedBindings)
        self.kitSoundMap = kitAssignment
        self.now = now
        self.audio = audio
        self.mic = mic
        self.permission = permission
        self.remapStore = remapStore
        self.haptics = haptics
        self.kitName = kitName
        learningPad = nil
        isMapped = session.isMapped
        flashingPads = session.flashingPads
        connectionStatus = session.connectionStatus
        masterVolume = session.masterVolume
    }

    /// Builds the launch-time `AppState` with real audio and a real mic: the
    /// pad voices are preloaded into a fresh `AudioPlayback` and started,
    /// `AVMicCapture` becomes the capture backend, and the system permission
    /// provider gates the gesture. If the engine cannot start (no audio
    /// hardware), the state keeps its default `SilentAudio` — the app stays
    /// usable silently. The mic backend is attached regardless: capture needs
    /// microphone access, not the audio engine.
    ///
    /// - Throws: whatever `PadSession.init` throws.
    static func launch(sampleRate: Double = AppState.defaultSampleRate,
                       kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
                       kitName: String = KitAssignment.defaultKit.name,
                       now: @escaping () -> Double = AppState.defaultClock) throws -> AppState {
        let state = try AppState(sampleRate: sampleRate, kitAssignment: kitAssignment, kitName: kitName, now: now,
                                 permission: SystemMicPermissionProvider(),
                                 remapStore: UserDefaultsRemapStore(),
                                 haptics: launchDefaultHaptics())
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
        state.mic = AVMicCapture(sampleRate: sampleRate)
        return state
    }

    /// The kit sound assigned to a pad, or `nil` outside `PadLayout.padRange`
    /// (matching `KitAssignment.sound(forPad:)` semantics). `RootView` colors
    /// each non-flashing pad by this sound's `KitPalette` hue; the recorded-
    /// override case keeps the kit-sound color — an override swaps the buffer,
    /// not the `KitSound` — so colors never flicker when a pad is recorded.
    func kitSound(forPad pad: Int) -> KitSound? {
        guard PadLayout.isValid(pad) else { return nil }
        return kitSoundMap[pad]
    }

    /// Simulates one strike from the stand-in endpoint: the endpoint is
    /// registered first (so discovery and connection state behave as with
    /// real hardware), then the event is routed through the session. Returns
    /// the session outcome (nil during discovery, for unmapped notes, and for
    /// strikes consumed by learn mode — see `routeStrike`), and refreshes the
    /// published mirrors.
    @discardableResult
    func feed(note: Int, velocity: Int) -> PadSessionOutcome? {
        let endpoint = MIDIEndpointInfo(id: "simulated", name: "Simulated SMC-PAD", isSource: true)
        session.endpointAppeared(endpoint)
        let outcome = routeStrike(PadEvent(note: note, velocity: velocity), from: endpoint)
        playStrike(outcome)
        sync()
        return outcome
    }

    // MARK: - Learn mode

    /// Arms learn mode on a pad: the next valid note-on binds to it instead
    /// of triggering. No-op when the pad is outside `PadLayout.padRange`.
    func startLearning(pad: Int) {
        guard PadLayout.isValid(pad) else { return }
        learningPad = pad
    }

    /// Disarms learn mode; strikes after this trigger normally.
    func stopLearning() {
        learningPad = nil
    }

    /// Routes one strike event: while learning, a note-on with velocity > 0
    /// and a valid note binds to `learningPad` (persisting the bindings, and
    /// consuming the strike — nil outcome, no playback, no flash) instead of
    /// triggering; a velocity-0 release, an out-of-range note, or a remap
    /// throw leaves learn mode armed and plays nothing. Otherwise the event
    /// goes through the session normally.
    private func routeStrike(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        guard let pad = learningPad else {
            return session.handle(event, from: endpoint)
        }
        guard event.velocity > 0, MIDINote.isValid(event.note) else { return nil }
        do {
            try session.remap(note: event.note, toPad: pad)
            remapStore.save(try session.savedBindings())
            learningPad = nil
            return nil
        } catch {
            // Unbindable (out-of-range note or pad): stay armed, play nothing.
            return nil
        }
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
    /// stops it manually. No-op while microphone access is not granted (the
    /// pre-prompt flow in `RootView` requests it first). Drives `PadSession`'s
    /// owned `RecordingSession` with the injected clock.
    func recordPress(pad: Int) {
        guard permission.status == .granted else { return }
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

    /// Requests microphone access through the permission seam and reports
    /// whether it was granted — RootView's pre-prompt confirm button calls
    /// this before starting the pending gesture.
    func requestMicPermission(completion: @escaping (Bool) -> Void) {
        permission.request(completion: completion)
    }

    /// The current microphone-access state, for the view's pre-prompt
    /// ordering (RootView shows the explanation only while `.notDetermined`).
    var permissionStatus: MicPermission { permission.status }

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
            playStrike(routeStrike(event, from: endpoint))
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

    /// Plays audio and fires haptics for a non-nil strike outcome. A nil
    /// outcome (discovery phase, unmapped note, learn-mode bind) is silent.
    private func playStrike(_ outcome: PadSessionOutcome?) {
        guard let outcome else { return }
        audio.play(pad: outcome.pad, gain: outcome.gain)
        haptics.trigger()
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
