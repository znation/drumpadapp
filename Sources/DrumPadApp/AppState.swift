// AppState.swift — MainActor bridge between the SwiftUI view tree and
// DrumPadCore's PadSession: the stored state, `init`, `launch`, `sync()`,
// and the audio forwarders live here; the behavior clusters live in
// same-class extension files — AppState+Routing.swift (MIDI routing and
// strike lifecycle), AppState+Recording.swift (record-gesture forwarding),
// and AppState+GrownUps.swift (learn mode, test sweep, remap reset, volume,
// haptics). The record-gesture state machine (mic capture and permission
// seams) lives in RecordingGesture.swift; AppState forwards to it.

import Foundation
import os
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
    /// instead of repeating the literal. `nonisolated`: default-argument
    /// expressions evaluate in the caller's context, which is not the main
    /// actor, so an actor-isolated static here is a Swift 6 concurrency error.
    nonisolated static let defaultSampleRate: Double = 48_000

    /// The bound on the session-configuration await (seconds). The system's
    /// activation completion may never fire; without a bound `launch` would
    /// show its ProgressView forever. A real activation completes in well
    /// under a second, so the bound is generous — exceeding it means the
    /// hang is real, and the degrade-to-silence contract (surfaced status,
    /// retry on the next foreground return) takes over. `nonisolated`:
    /// default-argument expressions evaluate off the main actor.
    nonisolated static let defaultSessionConfigTimeout: TimeInterval = 10

    /// Seconds between two pads of the grown-ups "Test all pads" sweep:
    /// 16 pads at this interval ≈ 4.5 s per sweep — slow enough to hear
    /// each pad, short enough to stay one gesture. Tests inject a much
    /// shorter interval. `nonisolated`: default-argument expressions
    /// evaluate off the main actor.
    nonisolated static let defaultTestSweepInterval: Double = 0.3

    /// The default clock: the monotonic system uptime, not the wall clock.
    /// Every consumer of `now` measures a duration — flash expiry
    /// (`strike time + 0.2 s`), and the record gesture's long-press threshold
    /// and auto-cap — so a wall-clock step (NTP correction, a grown-up
    /// changing the time, sleep/wake resync) would corrupt them: a backward
    /// step leaves struck pads flashing until the clock catches up (minutes
    /// on a big correction), and a forward step expires flashes instantly.
    /// Uptime never steps, so durations stay correct. Single definition —
    /// `init` and `launch` default to it instead of repeating a closure.
    /// `nonisolated` + `@Sendable` (captures nothing): default-argument
    /// expressions evaluate off the main actor, so the isolated form is a
    /// Swift 6 concurrency error.
    nonisolated static let defaultClock: @Sendable () -> Double = { ProcessInfo.processInfo.systemUptime }

    @Published private(set) var isMapped: Bool
    /// True when the session's manual remap looks stale — 16 distinct
    /// unmapped strikes from one endpoint have failed trigger while manual
    /// bindings exist (the session's `remapLooksStale`). Mirrored in `sync()`;
    /// the grown-ups sheet's Remap section reads it to point at "Reset remap".
    @Published private(set) var remapLooksStale: Bool = false
    /// Discovery progress — how many distinct notes auto-map has observed
    /// so far (0–16). Mirrors `session.autoMapObservedCount` in `sync()`;
    /// the top-bar status line reads it while unmapped.
    @Published private(set) var autoMapObservedCount: Int
    @Published private(set) var flashingPads: [Int]
    @Published private(set) var connectionStatus: ConnectionStatus
    /// The name of the connected controller endpoint (nil when disconnected):
    /// the grown-ups sheet's Connection row reads it. Mirrored in `sync()`.
    @Published private(set) var connectedControllerName: String?
    @Published private(set) var masterVolume: Double
    /// Whether strikes fire the haptic transient: the grown-ups sheet's
    /// Sounds-section toggle reads and flips it. Initialized from
    /// `hapticsStore.load() ?? true` — a fresh install and stored garbage both
    /// come up haptics on.
    @Published var hapticsEnabled: Bool
    /// The pad whose recording gesture is armed (nil when idle). `RecordingGesture`
    /// reports it through the wiring callback `init` sets; the UI gates the
    /// pad's record pulse on it.
    @Published private(set) var recordingPad: Int?
    /// True when the most recent capture's finalization threw (`mic.stop()`
    /// failed): that recording was lost, and the failure must stay visible
    /// instead of vanishing with the gesture. Cleared when a new gesture
    /// arms or a later recording commits. Reported by `RecordingGesture`
    /// through its `onCaptureFailure` callback.
    @Published private(set) var lastCaptureFailed: Bool = false
    /// True when this state's audio is not live: the launch's session
    /// configuration or engine start threw (and `launch` kept the default
    /// `SilentAudio`), or a later engine restart threw (an interruption or
    /// route change stopped the engine and `restartIfStopped` could not bring
    /// it back). The status area surfaces it (`RootView`), and every
    /// foreground return retries audio (`AppStateLaunch.sceneBecameActive`
    /// → `restartAudioIfStopped()` / `retryAudio()`). Cleared when audio is
    /// live again — a successful retry or a successful restart.
    @Published private(set) var audioDegraded: Bool = false
    /// True when a `MIDILink.start()` attempt was refused by CoreMIDI (the
    /// client or its input port): the link is inert, so no controller can
    /// connect and the status reads the same zero-signal state as every
    /// connection problem. Set through `noteMIDIStartFailure(status:)` (the hook
    /// `AppStateLaunch` wires into `MIDILink.onStartFailure` before the
    /// launch-time `start()`), named by the grown-ups sheet's Connection
    /// row (`GrownUpsSheet.midiStartFailedRow`), and retried on every
    /// foreground return (`sceneBecameActive` → `retryMIDILink()`). Cleared
    /// when a retry finds the link live again.
    @Published var midiStartFailed: Bool = false
    /// The retry closure `retryMIDILink()` runs: the launch wires it to
    /// `MIDILink.start()` + `isLive` (both idempotent / side-effect-free
    /// on a live link), returning whether the link came up. Internal so
    /// `sceneBecameActive()`'s foreground retry and its tests can reach it.
    var midiRetry: (() -> Bool)?
    /// The audio bring-up / degraded-recovery seam
    /// (Sources/DrumPadApp/AudioBringUp.swift): owns the bring-up path,
    /// the held retry closure, and the "never silent" failure contract;
    /// reports through the callback properties `init` wires at the end.
    /// Reached through the four forwarding methods below.
    let bringUp: AudioBringUp
    /// Seconds left before the 8 s recording auto-cap (nil when no recording
    /// is running), the pad's countdown read-out. Refreshed by
    /// `refreshCountdownMirror()` from the session's recording clock, assigned
    /// only when it differs so idle ticks do not republish.
    @Published var recordingSecondsRemaining: Double?
    /// The pad whose strike the app is learning (nil when idle). Set by
    /// `startLearning(pad:)`; the next note-on with velocity > 0 and a valid
    /// note binds to this pad instead of triggering, then the mode clears.
    @Published var learningPad: Int?
    /// The kit's display name (from `KitAssignment`), shown in the top bar
    /// and the grown-ups sheet's About section. Immutable for a state's life.
    @Published private(set) var kitName: String
    /// The app version string shown in the grown-ups sheet's About section
    /// (see `AppVersion.summary`). Immutable for a state's life.
    @Published private(set) var appVersion: String
    /// The grown-ups controller-activity monitor's record, newest-first and
    /// capped at `MIDIActivityLog.capacity`. Mirrored in `sync()` from
    /// `midiLog`; every decoded event routed through `routeStrike` appends an
    /// entry. In-memory only — nothing is persisted, and a fresh state starts
    /// with an empty log.
    @Published private(set) var midiActivity: [MIDIActivityEntry] = []
    /// The pads holding this session's recording overrides, ascending —
    /// mirrored from `session.recordedPads()` in `sync()`, refreshed by the
    /// record gesture's override-commit callback so the grown-ups sheet's
    /// "Recorded this session" row updates the moment a recording lands,
    /// without waiting for a strike. In-memory only; a fresh state starts
    /// empty and `restorePadSounds()` empties it again.
    @Published private(set) var recordedPads: [Int] = []
    /// True while a "Test all pads" sweep is playing the kit back (see
    /// `runTestSweep`); the grown-ups sheet's Sounds row reads it to title
    /// itself "Stop test".
    @Published var isTestSweeping: Bool = false

    let session: PadSession
    /// True when this session's launch found persisted remap bindings in the
    /// store that were rejected (malformed or out-of-range): the session came
    /// up on pure auto-map and the corrupt bytes were cleared. Set once at
    /// init, never mutated.
    let remapBindingsRejectedAtLaunch: Bool
    /// The pad→sound mapping the session was built with, kept for the grid's
    /// per-sound colors (`kitSound(forPad:)`). Same values `PadSession`
    /// validated at init; never mutated.
    let kitSoundMap: [Int: KitSound]
    let now: () -> Double
    /// The audio backend every non-nil strike outcome plays through.
    /// Injected so tests (and previews) can record or silence playback;
    /// `launch` swaps in a started `AudioPlayback` when hardware allows.
    /// Internal (matching `audioInterruptionRecovery`) so
    /// `sceneBecameActive()`'s foreground re-arm and its tests can reach it.
    var audio: PadAudio
    /// The audio backend's output latency in whole milliseconds, or nil when
    /// it cannot report one (silent backend, stopped engine). Computed
    /// passthrough rather than a published mirror: the grown-ups sheet
    /// renders fresh each time it opens, and a diagnostic row tolerates
    /// drift between renders — a mirror would need refresh wiring at every
    /// engine-swap site for no user-visible gain.
    var audioLatencyMilliseconds: Int? { audio.outputLatencyMilliseconds }
    /// The interruption/route-change recovery seam. `launch` retains it here
    /// for the life of the state: the observer blocks capture the recovery
    /// weakly, so nothing else may own it — if the state let go, the recovery
    /// object would deallocate at the end of `launch` and every restart
    /// handler would quietly become a no-op.
    var audioInterruptionRecovery: AudioInterruptionRecovering?
    /// The record-gesture state machine: owns the mic-capture and permission
    /// seams (both injected, as documented on `RecordingGesture`) and drives
    /// `PadSession`'s `RecordingSession`. The record API in
    /// AppState+Recording.swift forwards to it; it reports the armed pad
    /// and committed overrides back through the callbacks `init` wires.
    let recording: RecordingGesture
    /// The Bluetooth-status seam: the grown-ups sheet re-reads `blocker` at
    /// render (`bluetoothBlocker` below), the same live-read-at-render
    /// pattern as `permissionStatus` — no `@Published` mirror, no `sync()`
    /// work. `launch` swaps in the CoreBluetooth-backed provider.
    let bluetooth: BluetoothStatusProvider
    /// The remap persistence seam: bindings load from it at init (so a
    /// relaunch reconstructs the remapped session) and a successful learn-
    /// mode bind saves to it. `NoRemapStore` is the default so tests and
    /// previews persist nothing; `launch` swaps in `UserDefaultsRemapStore`.
    let remapStore: RemapStore
    /// The master-volume persistence seam: a stored volume loads (and
    /// clamps into range) at init, and every `setMasterVolume` commit saves.
    /// `NoVolumeStore` is the default so tests and previews persist nothing;
    /// `launch` swaps in `UserDefaultsVolumeStore`.
    let volumeStore: VolumeStore
    /// The persistence seam for the haptics on/off preference: `init` loads
    /// it (degrading nil to "on", the brief's core experience) and
    /// `setHapticsEnabled` saves the grown-up's choice. `NoHapticsStore` is
    /// the default so tests and previews persist nothing; `launch` swaps in
    /// `UserDefaultsHapticsStore`.
    let hapticsStore: HapticsStore
    /// The haptics seam every non-nil strike outcome fires beside its audio
    /// playback. Injected so tests can count triggers and haptics-less hosts
    /// stay silent; `launch` swaps in whatever `launchDefaultHaptics()`
    /// supports (or `SilentHaptics` when CoreHaptics is unavailable).
    let haptics: PadHaptics
    /// The VoiceOver announcement seam grown-up state transitions fire
    /// through. `SilentAnnouncer` is the default so tests, previews, and
    /// hosts without accessibility services stay silent; `launch` swaps in
    /// `SystemAnnouncer`.
    let announcer: AccessibilityAnnouncer
    /// The diagnostics seam every decoded MIDI event and endpoint
    /// appearance/removal mirrors to the system log (the real-hardware
    /// capture path). Injected so tests can record calls; `launch` swaps in
    /// `OSLogMIDIDiagnostics`.
    let midiDiagnostics: MIDIDiagnostics
    /// One parser per endpoint id: the MIDI byte stream is per-endpoint,
    /// and CoreMIDI interleaves sources, so one endpoint's partial message
    /// must never be completed by another endpoint's bytes (a stray data
    /// byte from endpoint B would otherwise finish endpoint A's open note
    /// with B's velocity, flashing A's pad with corrupted data — or B's
    /// status byte would drop A's partial message on the floor). Bounded
    /// like the note store: one entry per endpoint id ever seen, and
    /// `midiEndpointDisappeared` drops the entry.
    var parsers: [String: MIDIPacketParser] = [:]
    /// The controller-activity log backing `midiActivity`: every event
    /// routed through `routeStrike` is appended; `sync()` mirrors it.
    var midiLog = MIDIActivityLog()
    /// The dual-transport echo guard: drops the second copy of a strike that
    /// arrives over both the Bluetooth and USB-C endpoints (see
    /// `DualTransportEchoGuard`). `routeStrike` consults it before routing.
    var echoGuard = DualTransportEchoGuard()
    /// The in-flight "Test all pads" sweep's task (nil when idle). Cancelled
    /// by `toggleTestSweep` / `stopTestSweep` and by the sheet's dismissal;
    /// `runTestSweep`'s defer clears `isTestSweeping` when it ends.
    var testSweepTask: Task<Void, Never>?
    /// Seconds between two pads of a "Test all pads" sweep (an init-seam
    /// parameter so tests inject a short interval instead of the 0.3 s
    /// real-time default).
    let testSweepInterval: Double

    /// Creates the app state.
    ///
    /// - Throws: whatever `PadSession.init` throws (an invalid kit mapping or
    ///   an out-of-range sample rate — e.g. 0, outside
    ///   `VoicePool.minSampleRate`…`maxSampleRate` — throws before anything
    ///   is constructed, never trapping).
    init(sampleRate: Double = AppState.defaultSampleRate,
         kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
         kitName: String = KitAssignment.defaultKit.name,
         appVersion: String = AppVersion.summary(),
         now: @escaping () -> Double = AppState.defaultClock,
         audio: PadAudio = SilentAudio(),
         mic: MicCapture = UnavailableMicCapture(),
         permission: MicPermissionProvider = GrantedMicPermissionProvider(),
         bluetooth: BluetoothStatusProvider = AllowedBluetoothStatusProvider(),
         remapStore: RemapStore = NoRemapStore(),
         volumeStore: VolumeStore = NoVolumeStore(),
         hapticsStore: HapticsStore = NoHapticsStore(),
         haptics: PadHaptics = SilentHaptics(),
         announcer: AccessibilityAnnouncer = SilentAnnouncer(),
         midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics(),
         testSweepInterval: Double = AppState.defaultTestSweepInterval) throws {
        let savedBindings = remapStore.load()
        self.session = try PadSession(sampleRate: sampleRate, kitAssignment: kitAssignment, now: now,
                                      savedBindings: savedBindings)
        if session.remapBindingsRejectedAtLaunch {
            // The persisted remap was corrupt: clear the bytes (same empty-
            // bindings save path as `clearRemap`, whose throw path is
            // likewise unreachable — encoding an empty `[Int: Int]` cannot
            // fail) so the relaunch does not keep re-reading garbage.
            try! remapStore.save(session.savedBindings())
        }
        self.remapBindingsRejectedAtLaunch = session.remapBindingsRejectedAtLaunch
        self.kitSoundMap = kitAssignment
        self.now = now
        self.audio = audio
        self.remapStore = remapStore
        self.volumeStore = volumeStore
        self.hapticsStore = hapticsStore
        self.haptics = haptics
        self.announcer = announcer
        self.midiDiagnostics = midiDiagnostics
        self.bringUp = AudioBringUp()
        self.testSweepInterval = testSweepInterval
        self.kitName = kitName
        self.appVersion = appVersion
        learningPad = nil
        isMapped = session.isMapped
        autoMapObservedCount = session.autoMapObservedCount
        flashingPads = session.flashingPads
        connectionStatus = session.connectionStatus
        connectedControllerName = session.connectedControllerName
        // Restore a stored volume before the published mirror is first set,
        // so `masterVolume` comes up at the stored value. A non-finite
        // stored value (NaN, ±infinity — corrupt storage; the app itself only
        // ever saves clamped finite values) restores the `1.0` default rather
        // than letting the clamp's direction pick silence or full volume;
        // finite values clamp into 0.0...1.0. The session setter only accepts
        // in-range values, so it cannot throw here.
        if let stored = volumeStore.load() {
            let restored: Double
            if !stored.isFinite {
                restored = 1.0
            } else {
                restored = min(max(stored, PadSession.volumeRange.lowerBound), PadSession.volumeRange.upperBound)
            }
            try! session.setMasterVolume(restored)
        }
        masterVolume = session.masterVolume
        // Restore the haptics preference before the published mirror is first
        // set. nil (never stored, or stored garbage) degrades to true:
        // haptics-on-trigger is part of the brief's core experience.
        hapticsEnabled = hapticsStore.load() ?? true
        self.recording = RecordingGesture(session: session, now: now, mic: mic, permission: permission)
        self.bluetooth = bluetooth
        self.recording.onRecordingPadChange = { [weak self] pad in
            self?.recordingPad = pad
            // A newly armed gesture supersedes the previous recording's
            // outcome: clear a stale capture-failure flag so the flag means
            // "the last ENDED recording failed", not "one recording ever
            // failed this session".
            if let pad {
                self?.lastCaptureFailed = false
                self?.announcer.announce(AccessibilityAnnouncement.recordingArmed(pad: pad))
            }
            // Mute the playback output while a record gesture is armed so
            // strike audio cannot bleed into the mic capture; un-mute the
            // moment the mirror clears (every gesture-end path republishes
            // through this closure). The commit audition runs after the
            // un-mute, so the committed recording stays audible.
            self?.audio.setOutputMuted(pad != nil)
        }
        self.recording.onCaptureFailure = { [weak self] pad in
            self?.lastCaptureFailed = true
            // The failure is a gesture outcome, not just a sheet row: a
            // VoiceOver user hears the pad's recording was lost and the pad
            // keeps its kit sound.
            self?.announcer.announce(AccessibilityAnnouncement.recordingFailed(pad: pad))
        }
        self.recording.onOverrideCommit = { [weak self] pad, samples in
            self?.audio.replace(pad: pad, samples: samples)
            self?.announcer.announce(AccessibilityAnnouncement.recordingCommitted(pad: pad))
            // Audition the committed buffer immediately: the pad plays its
            // new sound once, so the record gesture ends with audible
            // confirmation.  Gain is the session master volume (velocity 127
            // → PadMapper.gain is 1.0), so the audition matches a strike at
            // full velocity scaled by the slider.
            self?.audio.play(pad: pad, gain: self?.masterVolume ?? 1.0)
            // A committed recording succeeded: the previous failure is
            // superseded, so the flag goes back to false.
            self?.lastCaptureFailed = false
            // Refresh the recordedPads mirror the moment the commit lands:
            // the pad holds an override now, so the grown-ups sheet's
            // "Recorded this session" row must not stay stale until the
            // next strike.
            self?.sync()
        }
        // Wire the audio bring-up seam last: the coordinator is only fully
        // initialized here, so these closures can capture it weakly (the
        // coordinator retains the seam — a strong capture would be a cycle).
        bringUp.onDegradedChanged = { [weak self] degraded in
            self?.audioDegraded = degraded
        }
        bringUp.isDegraded = { [weak self] in
            self?.audioDegraded ?? false
        }
        bringUp.onEngineStarted = { [weak self] playback in
            self?.audio = playback
        }
        bringUp.onRecordGestureAbort = { [weak self] in
            await self?.abortRecordGesture()
        }
        bringUp.onRecoveryRetained = { [weak self] recovery in
            self?.audioInterruptionRecovery = recovery
        }
        bringUp.currentEngine = { [weak self] in
            self?.audio ?? SilentAudio()
        }
        bringUp.voiceBuffers = { [session] in
            var buffers = [Int: [Float]]()
            for pad in PadLayout.padRange {
                if let buffer = session.voiceBuffer(forPad: pad) {
                    buffers[pad] = buffer
                }
            }
            return buffers
        }
    }

    /// Builds the launch-time `AppState` with real audio and a real mic: the
    /// pad voices are preloaded into a fresh `AudioPlayback` and started,
    /// `AVMicCapture` becomes the capture backend, and the system permission
    /// provider gates the gesture. The audio session is configured for
    /// play-and-record before the engine starts; if the session refuses or
    /// the engine cannot start (no audio hardware), the state keeps its
    /// default `SilentAudio` — the app stays usable — but the degraded state
    /// is never silent: the failing stage and error are logged, `audioDegraded`
    /// flips for the status area, and a foreground return retries the audio
    /// bring-up. The mic backend
    /// is attached regardless: capture needs microphone access, not the
    /// audio engine.
    ///
    /// Async end to end: the session activation awaits the system's
    /// asynchronous activate API (iOS 27+), so launch never blocks the main
    /// thread on audio hardware; the session-before-engine order is unchanged.
    ///
    /// - Throws: whatever `PadSession.init` throws.
    static func launch(sampleRate: Double = AppState.defaultSampleRate,
                       kitAssignment: [Int: KitSound] = KitAssignment.defaultKit.mapping,
                       kitName: String = KitAssignment.defaultKit.name,
                       appVersion: String = AppVersion.summary(),
                       now: @escaping () -> Double = AppState.defaultClock,
                       audioSession: AudioSessionConfiguring = launchDefaultAudioSessionConfig(),
                       sessionConfigTimeout: TimeInterval = AppState.defaultSessionConfigTimeout,
                       audioInterruptionRecovery: AudioInterruptionRecovering = launchDefaultAudioInterruptionRecovery()) async throws -> AppState {
        let state = try AppState(sampleRate: sampleRate, kitAssignment: kitAssignment, kitName: kitName, appVersion: appVersion, now: now,
                                 permission: SystemMicPermissionProvider(),
                                 bluetooth: SystemBluetoothStatusProvider(),
                                 remapStore: UserDefaultsRemapStore(),
                                 volumeStore: UserDefaultsVolumeStore(),
                                 hapticsStore: UserDefaultsHapticsStore(),
                                 haptics: launchDefaultHaptics(),
                                 announcer: SystemAnnouncer(),
                                 midiDiagnostics: OSLogMIDIDiagnostics())
        do {
            try await state.startEngine(audioSession: audioSession,
                                        sampleRate: sampleRate,
                                        sessionConfigTimeout: sessionConfigTimeout,
                                        interruptionRecovery: audioInterruptionRecovery)
        } catch {
            // No audio hardware (or the engine refused to start): stay
            // silent, but never silently — `startEngine` logged the failing
            // stage and error. Surface the degraded state so the status area
            // can show it, and hold a retry closure so every foreground
            // return can attempt recovery without an app restart.
            state.audioDegraded = true
            state.holdAudioRetry(audioSession: audioSession,
                                 sampleRate: sampleRate,
                                 sessionConfigTimeout: sessionConfigTimeout,
                                 interruptionRecovery: audioInterruptionRecovery)
        }
        // A previous session's crash or force-quit mid-recording orphaned
        // its capture file (its stop() never ran, so its only deletion path
        // never executed): delete those leftovers before attaching the mic,
        // so recorded mic audio never survives a relaunch (the brief's
        // "nothing the user records is ever persisted").
        AVMicCapture.sweepStaleCaptureFiles(in: URL(fileURLWithPath: NSTemporaryDirectory()))
        state.recording.attachMic(AVMicCapture(sampleRate: sampleRate))
        return state
    }

    /// Forwards to `AudioBringUp.startEngine` (the seam owns the body): the
    /// audio bring-up path shared by `launch` and the degraded-state retry
    /// (`retryAudio()`).
    func startEngine(audioSession: AudioSessionConfiguring,
                     sampleRate: Double,
                     sessionConfigTimeout: TimeInterval = AppState.defaultSessionConfigTimeout,
                     interruptionRecovery: AudioInterruptionRecovering) async throws {
        try await bringUp.startEngine(audioSession: audioSession,
                                      sampleRate: sampleRate,
                                      sessionConfigTimeout: sessionConfigTimeout,
                                      interruptionRecovery: interruptionRecovery)
    }

    /// Forwards to `AudioBringUp.holdAudioRetry` (the seam owns the body):
    /// stores the closure `retryAudio()` runs.
    private func holdAudioRetry(audioSession: AudioSessionConfiguring,
                                sampleRate: Double,
                                sessionConfigTimeout: TimeInterval,
                                interruptionRecovery: AudioInterruptionRecovering) {
        bringUp.holdAudioRetry(audioSession: audioSession,
                               sampleRate: sampleRate,
                               sessionConfigTimeout: sessionConfigTimeout,
                               interruptionRecovery: interruptionRecovery)
    }

    /// Forwards to `AudioBringUp.retryAudio` (the seam owns the body):
    /// attempts to recover degraded audio via the held retry closure.
    func retryAudio() async {
        await bringUp.retryAudio()
    }

    /// Forwards to `AudioBringUp.restartAudioIfStopped` (the seam owns the
    /// body): re-arms the audio engine on foreground return.
    func restartAudioIfStopped() {
        bringUp.restartAudioIfStopped()
    }

    /// The current microphone-access state, for the view's pre-prompt
    /// ordering; see `RecordingGesture.permissionStatus`.
    var permissionStatus: MicPermission { recording.permissionStatus }

    /// The current Bluetooth blocker, read live from the seam at render —
    /// the grown-ups sheet's Connection-section blocker row renders only on
    /// a definitive `.denied`/`.poweredOff` and only while no endpoint is
    /// connected. See `BluetoothStatus.swift`.
    var bluetoothBlocker: BluetoothBlocker? { bluetooth.blocker }

    /// Refreshes the published mirrors from the session, assigning only the
    /// properties whose value actually changed. `@Published` notifies on
    /// every assignment, so without this guard each MIDI event (note-offs,
    /// repeat endpoint reports) would re-render the SwiftUI grid with
    /// unchanged values.
    func sync() {
        let mapped = session.isMapped
        if mapped != isMapped {
            isMapped = mapped
            // VoiceOver speaks the real false→true auto-map completion flip
            // exactly once — same guard shape as the connection flip below:
            // this mirror guard is the only place `isMapped` changes outside
            // `init` (which assigns the mirrors directly), so launch and
            // no-op syncs stay silent. The true→false direction never
            // announces: `clearRemap` announces "Remap reset to auto-map"
            // in the same action, and the bank-switch re-map path clears and
            // re-feeds within one event, so a false-direction announcement
            // would either double-read or fire on no real change.
            if mapped {
                announcer.announce(AccessibilityAnnouncement.mappingComplete)
            }
        }
        let stale = session.remapLooksStale
        if stale != remapLooksStale {
            remapLooksStale = stale
        }
        let observed = session.autoMapObservedCount
        if observed != autoMapObservedCount {
            autoMapObservedCount = observed
        }
        let flashing = session.flashingPads
        if flashing != flashingPads {
            flashingPads = flashing
        }
        let status = session.connectionStatus
        if status != connectionStatus {
            connectionStatus = status
            // VoiceOver speaks a real connected ↔ disconnected flip exactly
            // once: the mirror guard above is the only place the status
            // changes, and `init` assigns the mirrors directly (bypassing
            // `sync()`), so launch and no-op syncs stay silent. A
            // re-appeared already-registered endpoint leaves the status
            // unchanged and announces nothing.
            if status == .connected {
                announcer.announce(AccessibilityAnnouncement.controllerConnected(
                    name: session.connectedControllerName))
            } else {
                announcer.announce(AccessibilityAnnouncement.controllerDisconnected)
            }
        }
        let controllerName = session.connectedControllerName
        if controllerName != connectedControllerName {
            connectedControllerName = controllerName
        }
        let volume = session.masterVolume
        if volume != masterVolume {
            masterVolume = volume
        }
        let activity = midiLog.entries
        if activity != midiActivity {
            midiActivity = activity
        }
        let recorded = session.recordedPads()
        if recorded != recordedPads {
            recordedPads = recorded
        }
    }
}
