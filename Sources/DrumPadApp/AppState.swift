// AppState.swift — MainActor bridge between the SwiftUI view tree and
// DrumPadCore's PadSession: the injectable clock drives flash expiry;
// learn-mode remap bindings, MIDI endpoint routing, and the haptics trigger
// live here too. The record-gesture state machine (mic capture and
// permission seams) lives in RecordingGesture.swift; AppState forwards to it.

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
    @Published private(set) var hapticsEnabled: Bool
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
    /// connection problem. Set through `noteMIDIStartFailure()` (the hook
    /// `AppStateLaunch` wires into `MIDILink.onStartFailure` before the
    /// launch-time `start()`), named by the grown-ups sheet's Connection
    /// row (`GrownUpsSheet.midiStartFailedRow`), and retried on every
    /// foreground return (`sceneBecameActive` → `retryMIDILink()`). Cleared
    /// when a retry finds the link live again.
    @Published private(set) var midiStartFailed: Bool = false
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
    private let bringUp: AudioBringUp
    /// Seconds left before the 8 s recording auto-cap (nil when no recording
    /// is running), the pad's countdown read-out. Refreshed by
    /// `refreshCountdownMirror()` from the session's recording clock, assigned
    /// only when it differs so idle ticks do not republish.
    @Published private(set) var recordingSecondsRemaining: Double?
    /// The pad whose strike the app is learning (nil when idle). Set by
    /// `startLearning(pad:)`; the next note-on with velocity > 0 and a valid
    /// note binds to this pad instead of triggering, then the mode clears.
    @Published private(set) var learningPad: Int?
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
    @Published private(set) var isTestSweeping: Bool = false

    private let session: PadSession
    /// True when this session's launch found persisted remap bindings in the
    /// store that were rejected (malformed or out-of-range): the session came
    /// up on pure auto-map and the corrupt bytes were cleared. Set once at
    /// init, never mutated.
    let remapBindingsRejectedAtLaunch: Bool
    /// The pad→sound mapping the session was built with, kept for the grid's
    /// per-sound colors (`kitSound(forPad:)`). Same values `PadSession`
    /// validated at init; never mutated.
    private let kitSoundMap: [Int: KitSound]
    private let now: () -> Double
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
    /// `PadSession`'s `RecordingSession`. The record API below forwards to
    /// it; it reports the armed pad and committed overrides back through the
    /// callbacks `init` wires.
    private let recording: RecordingGesture
    /// The Bluetooth-status seam: the grown-ups sheet re-reads `blocker` at
    /// render (`bluetoothBlocker` below), the same live-read-at-render
    /// pattern as `permissionStatus` — no `@Published` mirror, no `sync()`
    /// work. `launch` swaps in the CoreBluetooth-backed provider.
    private let bluetooth: BluetoothStatusProvider
    /// The remap persistence seam: bindings load from it at init (so a
    /// relaunch reconstructs the remapped session) and a successful learn-
    /// mode bind saves to it. `NoRemapStore` is the default so tests and
    /// previews persist nothing; `launch` swaps in `UserDefaultsRemapStore`.
    private let remapStore: RemapStore
    /// The master-volume persistence seam: a stored volume loads (and
    /// clamps into range) at init, and every `setMasterVolume` commit saves.
    /// `NoVolumeStore` is the default so tests and previews persist nothing;
    /// `launch` swaps in `UserDefaultsVolumeStore`.
    private let volumeStore: VolumeStore
    /// The persistence seam for the haptics on/off preference: `init` loads
    /// it (degrading nil to "on", the brief's core experience) and
    /// `setHapticsEnabled` saves the grown-up's choice. `NoHapticsStore` is
    /// the default so tests and previews persist nothing; `launch` swaps in
    /// `UserDefaultsHapticsStore`.
    private let hapticsStore: HapticsStore
    /// The haptics seam every non-nil strike outcome fires beside its audio
    /// playback. Injected so tests can count triggers and haptics-less hosts
    /// stay silent; `launch` swaps in whatever `launchDefaultHaptics()`
    /// supports (or `SilentHaptics` when CoreHaptics is unavailable).
    private let haptics: PadHaptics
    /// The VoiceOver announcement seam grown-up state transitions fire
    /// through. `SilentAnnouncer` is the default so tests, previews, and
    /// hosts without accessibility services stay silent; `launch` swaps in
    /// `SystemAnnouncer`.
    private let announcer: AccessibilityAnnouncer
    /// The diagnostics seam every decoded MIDI event and endpoint
    /// appearance/removal mirrors to the system log (the real-hardware
    /// capture path). Injected so tests can record calls; `launch` swaps in
    /// `OSLogMIDIDiagnostics`.
    private let midiDiagnostics: MIDIDiagnostics
    /// One parser per endpoint id: the MIDI byte stream is per-endpoint,
    /// and CoreMIDI interleaves sources, so one endpoint's partial message
    /// must never be completed by another endpoint's bytes (a stray data
    /// byte from endpoint B would otherwise finish endpoint A's open note
    /// with B's velocity, flashing A's pad with corrupted data — or B's
    /// status byte would drop A's partial message on the floor). Bounded
    /// like the note store: one entry per endpoint id ever seen, and
    /// `midiEndpointDisappeared` drops the entry.
    private var parsers: [String: MIDIPacketParser] = [:]
    /// The controller-activity log backing `midiActivity`: every event
    /// routed through `routeStrike` is appended; `sync()` mirrors it.
    private var midiLog = MIDIActivityLog()
    /// The dual-transport echo guard: drops the second copy of a strike that
    /// arrives over both the Bluetooth and USB-C endpoints (see
    /// `DualTransportEchoGuard`). `routeStrike` consults it before routing.
    private var echoGuard = DualTransportEchoGuard()
    /// The in-flight "Test all pads" sweep's task (nil when idle). Cancelled
    /// by `toggleTestSweep` / `stopTestSweep` and by the sheet's dismissal;
    /// `runTestSweep`'s defer clears `isTestSweeping` when it ends.
    private var testSweepTask: Task<Void, Never>?
    /// Seconds between two pads of a "Test all pads" sweep (an init-seam
    /// parameter so tests inject a short interval instead of the 0.3 s
    /// real-time default).
    private let testSweepInterval: Double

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
        // so `masterVolume` comes up at the stored value. NaN restores the
        // `1.0` default; other values clamp into 0.0...1.0. The session
        // setter only accepts in-range values, so it cannot throw here.
        if let stored = volumeStore.load() {
            let restored: Double
            if stored.isNaN {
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

    /// Reports a refused `MIDILink.start()` attempt: raises
    /// `midiStartFailed` (idempotent — the hook fires on every failed
    /// attempt, including retries).
    func noteMIDIStartFailure() {
        midiStartFailed = true
    }

    /// Retries a failed MIDI link start on foreground return: a no-op
    /// unless the flag is set; when the held retry closure reports the link
    /// live again, the flag clears (the sheet's row disappears). A retry
    /// that is refused again keeps the flag for the next transition.
    func retryMIDILink() {
        guard midiStartFailed, let retry = midiRetry else { return }
        if retry() {
            midiStartFailed = false
        }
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
        // Live play wins over the grown-ups diagnostic: a strike ends any
        // in-flight "Test all pads" sweep (a no-op when idle — the same call
        // `recordPress` makes), so the sweep never competes with real play.
        stopTestSweep()
        let endpoint = MIDIEndpointInfo(id: "simulated", name: "Simulated SMC-PAD", isSource: true)
        session.endpointAppeared(endpoint)
        let outcome = routeStrike(PadEvent(note: note, velocity: velocity), from: endpoint)
        playStrike(outcome)
        sync()
        return outcome
    }

    /// Direct pad strike for on-screen taps: plays and flashes the pad
    /// without routing through the hardware pipeline, so the GUI makes sound
    /// with or without a controller. Not a controller event: nothing lands in
    /// the activity log and discovery is untouched.
    @discardableResult
    func strike(pad: Int, velocity: Int) -> PadSessionOutcome? {
        // Live play wins over the diagnostic: an on-screen tap ends any
        // in-flight sweep, same seam as `feed(note:velocity:)`.
        stopTestSweep()
        let outcome = session.strike(pad: pad, velocity: velocity)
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
        announcer.announce(AccessibilityAnnouncement.learnArmed(pad: pad))
    }

    /// Disarms learn mode; strikes after this trigger normally. Announces
    /// only a real disarm — an already-disarmed stop announces nothing.
    func stopLearning() {
        guard learningPad != nil else { return }
        learningPad = nil
        announcer.announce(AccessibilityAnnouncement.learnStopped)
    }

    // MARK: - Test sweep

    /// Plays every pad once, in reading order, at the session master volume
    /// — the grown-ups "Test all pads" sweep: each pad flashes as its
    /// sound plays, so a grown-up hears the whole kit (or this session's
    /// recorded overrides, which ride the same loaded buffers) in one
    /// gesture. `masterVolume` is the strike-equivalent gain: a strike at
    /// velocity 127 goes through `PadMapper.gain`, which is 1.0, so the
    /// sweep plays each pad exactly as a full-velocity strike would at the
    /// slider's volume.
    ///
    /// The sleep precedes the cancel-check, so cancellation lands between
    /// pads, never mid-sequence, and the defer clears the published flag
    /// however the sweep ends — completion, cancellation, or a zero-pad
    /// range.
    func runTestSweep() async {
        // A Task cancelled before its first line (a strike or a replacing
        // toggle landing between the Task's creation and its body) must be
        // a complete no-op: without this guard the body still ran — the
        // flag went up, the start announced, and pad 0 sounded — leaking
        // diagnostic output into the play it was meant to yield to.
        guard !Task.isCancelled else { return }
        isTestSweeping = true
        announcer.announce(AccessibilityAnnouncement.testSweepStarted)
        defer {
            isTestSweeping = false
            announcer.announce(AccessibilityAnnouncement.testSweepEnded)
        }
        for pad in PadLayout.padRange {
            audio.play(pad: pad, gain: masterVolume)
            session.flash(pad: pad)
            try? await Task.sleep(nanoseconds: UInt64(testSweepInterval * 1_000_000_000))
            if Task.isCancelled { break }
        }
    }

    /// Toggles the sweep from the grown-ups sheet's Sounds row: cancels the
    /// in-flight sweep, or — when a record gesture is armed or pending (a
    /// held long-press below the threshold) — does nothing (a sweep must
    /// never bleed into a child's recording), otherwise starts one. Starting
    /// replaces any held Task first: a previous Task whose body has not run
    /// yet (`isTestSweeping` still false) would otherwise keep running
    /// uncancelled — two concurrent sweeps, and a handle lost to any later
    /// `stopTestSweep()`. Cancelling it first makes it a no-op (the
    /// cancelled-before-start guard in `runTestSweep`).
    func toggleTestSweep() {
        if isTestSweeping {
            testSweepTask?.cancel()
            return
        }
        guard recordingPad == nil, session.pendingRecordPad == nil else { return }
        testSweepTask?.cancel()
        testSweepTask = Task { await self.runTestSweep() }
    }

    /// Cancels any in-flight sweep; idempotent and safe when idle (the
    /// sheet's dismissal calls it beside `stopLearning()`).
    func stopTestSweep() {
        testSweepTask?.cancel()
    }

    /// Erases every manual remap binding — the grown-ups "reset to
    /// auto-map": clears the session's bindings (re-deriving auto-map from
    /// the collected note stream) and persists the now-empty bindings
    /// through the same `RemapStore.save` path learn-mode uses, so a
    /// relaunch comes up on pure auto-map. Then refreshes the published
    /// mirrors (the status line returns to "Listening for pads…" when the
    /// note store holds too few notes to re-complete auto-map).
    func clearRemap() {
        // A reset supersedes any armed learn gesture: leaving the mode armed
        // would let the next strike bind instead of triggering, undoing the
        // reset. Same disarm seam `stopLearning()` uses.
        learningPad = nil
        session.clearRemap()
        // Encoded from a valid `[Int: Int]` (empty after the clear), so the
        // throw path is unreachable — same reasoning as `setMasterVolume`.
        // Safe to unwrap: JSONEncoder always encodes an empty dictionary.
        try! remapStore.save(session.savedBindings())
        announcer.announce(AccessibilityAnnouncement.remapReset)
        sync()
    }

    /// Empties the controller-activity log (the grown-ups "Clear" row) and
    /// refreshes the published mirrors. The log is in-memory only, so this
    /// persists nothing and changes no routing state.
    func clearMIDIActivity() {
        midiLog.clear()
        sync()
    }

    /// Routes one strike event and records it in the controller-activity
    /// log: while learning, a note-on with velocity > 0 and a valid note
    /// binds to `learningPad` (persisting the bindings, announcing the bind
    /// through the announcer seam, and consuming the strike — nil outcome,
    /// no playback, no flash) instead of triggering; a
    /// velocity-0 release, an out-of-range note, or a remap throw leaves learn
    /// mode armed and plays nothing. Otherwise the event goes through the
    /// session normally. A dual-transport echo — a note-on whose note number's
    /// last accepted note-on came from a different endpoint within
    /// `DualTransportEchoGuard.windowSeconds` — skips routing entirely (nil outcome)
    /// but is still logged with a nil pad. Either way the event is appended to `midiLog` with
    /// the pad its outcome routed to (nil when it mapped to no pad), and the
    /// recording changes no routing or playback behavior.
    private func routeStrike(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        // Dual-transport echo guard: see `DualTransportEchoGuard`. The guard
        // runs BEFORE learn-mode handling, so an echo can never bind to
        // `learningPad` after the first copy already did. The echo skips
        // routing (nil outcome — no playback, no flash) but still lands in
        // `midiLog` and the diagnostics mirror with `pad: nil`, so the
        // every-decoded-event-mirrored guarantee holds.
        let isEcho = echoGuard.observe(note: event.note, velocity: event.velocity,
                                       endpointID: endpoint.id, time: now())
        let outcome = isEcho ? nil : routedOutcome(event, from: endpoint)
        midiLog.append(MIDIActivityEntry(endpointName: endpoint.name, note: event.note,
                                          velocity: event.velocity, pad: outcome?.pad))
        midiDiagnostics.logEvent(endpointName: endpoint.name, note: event.note,
                                 velocity: event.velocity, pad: outcome?.pad)
        return outcome
    }

    /// The routing half of `routeStrike`: session handling, or a learn-mode
    /// bind that announces and consumes the strike.
    private func routedOutcome(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        guard let pad = learningPad else {
            return session.handle(event, from: endpoint)
        }
        guard event.velocity > 0, MIDINote.isValid(event.note) else { return nil }
        do {
            try session.remap(note: event.note, toPad: pad)
            remapStore.save(try session.savedBindings())
            learningPad = nil
            // Announce the bind only after both the remap and the save
            // succeeded: the `catch` path below (refused bind: stays armed,
            // plays nothing) and the pre-remap guards (velocity-0 release,
            // invalid note) stay silent, and `routeStrike`'s dual-transport
            // echo guard runs before this, so an echo copy never announces.
            announcer.announce(AccessibilityAnnouncement.learnBound(pad: pad))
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

    /// Starts (or manually stops) the record gesture on a pad; the lifecycle
    /// state machine lives in `RecordingGesture`. Async: a manual stop awaits
    /// the mic backend's finalization, which suspends instead of blocking the
    /// caller. No-op while microphone access is not granted, and no-op while
    /// remap learn mode is armed (`learningPad != nil`): a long-press then is
    /// refused, leaving the gesture slot free and learn mode untouched.
    /// A record press ends an in-flight "Test all pads" sweep:
    /// `stopTestSweep()` runs before the press so the sweep's remaining pads
    /// never sound into the mic — the counterpart of `toggleTestSweep`'s
    /// armed-recording guard, with the child's long-press (explicit intent)
    /// winning over the grown-up's diagnostic. The `learningPad` guard stays
    /// first: a press refused in learn mode never touches the sweep.
    func recordPress(pad: Int) async {
        guard learningPad == nil else { return }
        stopTestSweep()
        await recording.press(pad: pad)
    }

    /// Ends the in-flight record gesture on the held pad; see
    /// `RecordingGesture.release()`. Async for the same reason as
    /// `recordPress`.
    func recordRelease() async {
        await recording.release()
    }

    /// Advances the record gesture's state machine to the injected clock;
    /// see `RecordingGesture.tick()`. Async for the same reason as
    /// `recordPress`.
    func tickRecordGesture() async {
        await recording.tick()
        refreshCountdownMirror()
    }

    /// Aborts the in-flight record gesture without committing — the app is
    /// going to the background, or the MIDI session has just dropped to
    /// `.disconnected` (the pad's release note never arrives, so the
    /// auto-cap would commit the severed stream's last seconds), so a
    /// recording the child never chose to finish must not commit what the
    /// mic captured meanwhile (see
    /// `RecordingGesture.abort()`). Async for the same reason as
    /// `recordPress`.
    ///
    /// Announces `recordAborted` ("Recording Pad N stopped — not saved")
    /// through the accessibility seam when a real armed capture is
    /// discarded — the `recordingPad` mirror is non-nil only while the
    /// capture is armed, so idle aborts, pending-candidate aborts, and
    /// too-short discards (which never reach here through this path) stay
    /// silent. The pad is captured before the abort so the announcement
    /// names the pad whose capture was discarded.
    func abortRecordGesture() async {
        let abortedPad = recordingPad
        await recording.abort()
        refreshCountdownMirror()
        if let abortedPad {
            announcer.announce(AccessibilityAnnouncement.recordAborted(pad: abortedPad))
        }
    }

    /// Refreshes the `recordingSecondsRemaining` mirror from the session's
    /// recording clock, assigning only when the value differs so idle updates
    /// (no recording, mirror already nil) do not republish. After a stop or
    /// auto-cap the session reports nil, so the countdown clears.
    private func refreshCountdownMirror() {
        let remaining = session.recordingRemainingSeconds(now: now())
        if remaining != recordingSecondsRemaining {
            recordingSecondsRemaining = remaining
        }
    }

    /// Requests microphone access through the permission seam and reports
    /// whether it was granted; see `RecordingGesture.requestPermission`.
    func requestMicPermission(completion: @escaping (Bool) -> Void) {
        recording.requestPermission(completion: completion)
    }

    /// The current microphone-access state, for the view's pre-prompt
    /// ordering; see `RecordingGesture.permissionStatus`.
    var permissionStatus: MicPermission { recording.permissionStatus }

    /// The current Bluetooth blocker, read live from the seam at render —
    /// the grown-ups sheet's Connection-section blocker row renders only on
    /// a definitive `.denied`/`.poweredOff` and only while no endpoint is
    /// connected. See `BluetoothStatus.swift`.
    var bluetoothBlocker: BluetoothBlocker? { bluetooth.blocker }

    /// Restores every pad to its kit sound for this session — the grown-ups
    /// "restore pad sounds": discards this session's recorded overrides via
    /// `PadSession.resetOverrides()`, the app-layer model of the brief's
    /// "recordings vanish when the app restarts". Nothing is persisted (there
    /// is nothing to persist) and no published state beyond the existing
    /// mirrors changes; the reset is observable per strike through
    /// `PadSessionOutcome.voiceIsOverride`. Remap bindings, master volume,
    /// and flash state are untouched.
    ///
    /// Announces `recordingsRestored` through the accessibility seam when the
    /// reset reverts at least one recording; a no-recordings restore (and any
    /// repeat restore) stays silent, per the no-op-paths-announce-nothing
    /// contract.
    func restorePadSounds() {
        let hadRecordings = !session.recordedPads().isEmpty
        session.resetOverrides()
        if hadRecordings {
            announcer.announce(AccessibilityAnnouncement.recordingsRestored)
        }
        sync()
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
            // Live play wins over the grown-ups diagnostic: a hardware
            // strike (this is the real CoreMIDI seam — `MIDILink.deliver`
            // feeds it, `feed` is only the simulated stand-in) ends any
            // in-flight "Test all pads" sweep, the same call the other play
            // paths make and a no-op when idle.
            stopTestSweep()
            playStrike(routeStrike(event, from: endpoint))
        }
        sync()
    }

    /// Reports a CoreMIDI endpoint appearance to the session and refreshes
    /// the published mirrors.
    func midiEndpointAppeared(id: String, name: String) {
        session.endpointAppeared(MIDIEndpointInfo(id: id, name: name, isSource: true))
        midiDiagnostics.logEndpointAppeared(id: id, name: name)
        sync()
    }

    /// Reports a CoreMIDI endpoint removal to the session (panicking the
    /// grid when it was the last endpoint) and refreshes the published
    /// mirrors.
    ///
    /// Returns the task that ends the record gesture when the removal drops
    /// the session to `.disconnected` with a gesture armed — see the abort
    /// comment below. Callers that must observe the abort's effects (tests)
    /// await the returned task; production call sites discard it.
    @discardableResult
    func midiEndpointDisappeared(id: String) -> Task<Void, Never> {
        session.endpointDisappeared(id: id)
        midiDiagnostics.logEndpointDisappeared(id: id)
        // A severed stream's partial message must not be completed by a
        // later reappearance's bytes: drop the endpoint's parser state so
        // a reconnect starts a fresh parse.
        parsers.removeValue(forKey: id)
        // Disconnect abort: when the last endpoint leaves, the pad's release
        // note never arrives, so the 8 s auto-cap would commit whatever the
        // mic captured in the severed stream's last seconds — room noise, or
        // silence-shaped garbage — as the pad's sound. The status check keeps
        // a multi-endpoint loss inert (the session stays `.connected`), and
        // the `recordingPad` guard keeps the idle case untouched (no gesture
        // to end, and idle `abortRecordGesture()` is a pinned no-op anyway).
        // The abort awaits the mic's stop, so it runs as a task the caller
        // can await; the mirrors and parsers are already updated synchronously
        // by the time the task starts.
        let abortTask: Task<Void, Never>
        if session.connectionStatus == .disconnected, recordingPad != nil {
            abortTask = Task { await abortRecordGesture() }
        } else {
            abortTask = Task {}
        }
        sync()
        return abortTask
    }

    /// Sets the session's master volume from the UI: clamps the value into
    /// `0.0...1.0` (NaN to 0.0) so the throwing core setter can never reject
    /// it, forwards, and refreshes the published mirrors.
    func setMasterVolume(_ value: Double) {
        let clamped: Double
        if value.isNaN {
            clamped = 0.0
        } else {
            clamped = min(max(value, PadSession.volumeRange.lowerBound), PadSession.volumeRange.upperBound)
        }
        // Safe: `clamped` is within the core setter's accepted range by
        // construction, so the throw path is unreachable.
        try! session.setMasterVolume(clamped)
        // Persist once per slider commit (the slider binds through this
        // method), never per frame.
        volumeStore.save(clamped)
        sync()
    }

    /// Sets the haptics on/off preference from the UI: assigns the published
    /// flag and persists the grown-up's choice through the store seam.
    func setHapticsEnabled(_ enabled: Bool) {
        hapticsEnabled = enabled
        hapticsStore.save(enabled)
    }

    /// Plays audio and fires haptics for a non-nil strike outcome. A nil
    /// outcome (discovery phase, unmapped note, learn-mode bind) is silent.
    private func playStrike(_ outcome: PadSessionOutcome?) {
        guard let outcome else { return }
        audio.play(pad: outcome.pad, gain: outcome.gain)
        if hapticsEnabled { haptics.trigger() }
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
