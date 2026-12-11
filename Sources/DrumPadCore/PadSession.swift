// PadSession.swift — Event-routing core joining discovery, mapping, pool,
// flash, the record-gesture lifecycle, and remap persistence.

import Foundation

// MARK: - PadSessionVolumeError

/// Errors thrown when setting the session's master volume.
enum PadSessionVolumeError: Error {
    /// The requested volume is outside `0.0...1.0` (NaN counts as out of range).
    case outOfRange(Double)
}

// MARK: - PadSessionOutcome

/// The result of routing one event through the session: which pad flashed,
/// at what gain, for which note, and whether the pad has a session override.
public struct PadSessionOutcome {
    public let pad: Int
    public let gain: Double
    public let note: Int
    public let voiceIsOverride: Bool
}

// MARK: - PadSession

/// Pure-logic event-routing core: joins discovery (EndpointNoteStore),
/// port selection (PortSelector), mapping (PadMapper), pool (VoicePool),
/// and flash state (GridSessionState) into one "strike → flash" pipeline.
///
/// No AVFoundation, no CoreMIDI, no SwiftUI. The caller injects a clock
/// closure so tests can control time.
public final class PadSession {
    private let store = EndpointNoteStore()
    private let tracker = ConnectionTracker()
    private let mapper: PadMapper
    // Internal (not private) so tests can set session overrides and exercise
    // the outcome's `voiceIsOverride` true branch; App targets cannot see it.
    let pool: VoicePool
    private let grid = GridSessionState()
    private let now: () -> Double
    private let recording = RecordingSession()
    /// Session-level volume multiplier applied to every strike's outcome
    /// gain. Public so the app target can mirror it; set only through
    /// `setMasterVolume(_:)`.
    public private(set) var masterVolume: Double = 1.0

    /// The accepted master-volume range, `0.0...1.0` — the single definition
    /// every volume-boundary check derives from (`setMasterVolume`'s guard,
    /// the app's slider and clamps), the volume analogue of
    /// `VoicePool`'s `minSampleRate`/`maxSampleRate` pair. NaN is outside
    /// every range, so it is out of range here by construction.
    public static let volumeRange: ClosedRange<Double> = 0.0...1.0

    /// Whether the mapper has completed auto-map (all 16 pads assigned).
    public var isMapped: Bool { mapper.isMapped }

    /// The mapper's discovery progress: how many distinct notes auto-map
    /// has observed so far (0–16). DrumPadCore hides the mapper itself,
    /// so `AppState` mirrors this public re-export. `clearRemap()` resets
    /// it along with the rest of the mapper's state.
    public var autoMapObservedCount: Int { mapper.observedNoteCount }

    /// True when one endpoint's strikes keep failing trigger while the mapper
    /// holds manual bindings — the signature of a remap that went stale when
    /// the controller switched preset or bank. Derived state, never a latch:
    /// true exactly while any endpoint's stale-evidence set holds
    /// `PadMapper.padCount` (16) distinct notes; a successful trigger of a
    /// bound note or `clearRemap()` clears it. The manual bindings themselves
    /// are never touched — this only tells the UI to point at "Reset remap".
    public var remapLooksStale: Bool {
        staleRemapEvidence.contains { $0.value.count >= PadMapper.padCount }
    }

    /// True when the session was built with `savedBindings` whose persisted
    /// bindings were rejected (malformed or out-of-range), so the caller
    /// learns the relaunch came up on pure auto-map because its stored
    /// remap was corrupt — and can clear those bytes. False otherwise,
    /// including the common case of no stored bindings at all.
    public private(set) var remapBindingsRejectedAtLaunch: Bool = false

    /// Whether a recording is currently in progress (the recording session's
    /// state is `.recording`), for UI gating.
    public var isRecording: Bool {
        if case .recording = recording.state { return true }
        return false
    }

    /// The pad currently being recorded, or nil when no recording is in
    /// progress. Exposed so the app layer can republish its `recordingPad`
    /// mirror after an asynchronous step (a late commit landing while a
    /// newer recording is armed).
    public var recordingPad: Int? {
        if case .recording(let pad) = recording.state { return pad }
        return nil
    }

    /// The pad of a long-press held below the 0.6 s threshold — pending, not
    /// yet armed — or nil when no gesture is in flight. Delegates to
    /// `RecordingSession.pendingPad`; the app layer refuses to start a "Test
    /// all pads" sweep under a press that is about to arm.
    public var pendingRecordPad: Int? { recording.pendingPad }

    /// Seconds left before the 8 s recording auto-cap stops the recording,
    /// or nil when no recording is running. The countdown read-out for the
    /// UI (PLAN.md §8); delegates to `RecordingSession.recordingRemaining(now:)`.
    ///
    /// - Parameter now: The current elapsed time in seconds.
    public func recordingRemainingSeconds(now: Double) -> Double? {
        recording.recordingRemaining(now: now)
    }

    /// Creates a PadSession with the given sample rate, kit assignment, and
    /// clock closure.
    ///
    /// - Throws: `KitAssignmentError.padOutOfRange` when a mapping key is
    ///   outside 0–15, or `.incomplete(count:)` when the mapping has fewer
    ///   than 16 entries; `VoicePoolError.sampleRateOutOfRange` when the
    ///   sample rate is not finite or outside the pool's accepted range
    ///   (`VoicePool.minSampleRate`…`maxSampleRate`). Nothing is constructed
    ///   on failure: the mapping is validated before the pool is built, so a
    ///   bad input never leaves a half-built session behind.
    ///
    /// When `savedBindings` is non-nil the mapper restores from those bytes
    /// (via `PadMapper.restore(from:)`), so a relaunch with persisted remap
    /// data reconstructs the remapped session. Malformed or out-of-range data
    /// is silently skipped (the mapper stays on its default auto-map).
    public init(sampleRate: Double, kitAssignment: [Int: KitSound], now: @escaping () -> Double,
                savedBindings: Data? = nil) throws {
        // Validate the kit mapping first (out-of-range keys and missing pads)
        // so the session never exists with a partial or invalid kit; the
        // pool's own range guard is the second line of defense.
        _ = try KitAssignment(validating: kitAssignment)
        self.pool = try VoicePool(sampleRate: sampleRate, kitAssignment: kitAssignment)
        self.mapper = PadMapper()
        if let savedBindings {
            // Keep the result: a rejected restore means the persisted remap
            // was corrupt, and the app layer uses the flag to clear the
            // garbage so the next relaunch does not re-decode it.
            remapBindingsRejectedAtLaunch = !mapper.restore(from: savedBindings)
        }
        self.now = now
    }

    /// Routes one raw hardware event. Returns nil when nothing happens
    /// (unmapped note, release, or non-pad note after mapping), else
    /// returns the outcome of flashing the triggered pad.
    ///
    /// On each event:
    /// 1. Records the event in the note store and re-runs port selection and
    ///    auto-map feeding. Only strikes with notes in the MIDI note range
    ///    0–127 are recorded or collected; out-of-range notes are ignored at
    ///    the collector and mapper, and never enter the gate set.
    /// 2. Once mapped, checks if the event is a pad note in the freshly
    ///    computed selection's note set (rebuilt per strike — at most 16
    ///    distinct notes per endpoint, so a caching layer would be
    ///    sub-microsecond and risks stale gates when the selection changes).
    ///    The gate is built from live endpoints' notes only: an endpoint whose
    ///    disappearance was reported is dormant (excluded from the gate, but
    ///    still accumulating) until `endpointAppeared` re-arms it, so a pad
    ///    the controller no longer plays never makes sound.
    /// 3. Triggers the voice pool and flashes the grid. A trigger failure on
    ///    a note that passed the gate (the mapper holds no binding for it)
    ///    accumulates that note as bank-switch evidence for the endpoint; once
    ///    16 distinct unmapped in-range notes accumulate from one endpoint, the
    ///    map rebuilds itself from them (evidence-based bank-switch re-arm).
    ///    A session holding manual bindings never re-maps; its failed strikes
    ///    instead raise `remapLooksStale` once 16 distinct notes accumulate.
    ///
    /// The result is deliberately optional and often discarded (discovery
    /// strikes, releases, and out-of-gate notes all yield nil), so the method
    /// is `@discardableResult`; bind it only when asserting the outcome.
    @discardableResult
    public func handle(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        // Step 1: Record in store, re-select ports, feed mapper until mapped.
        let wasMapped = mapper.isMapped
        store.observe(event, from: endpoint)
        feedMapperUntilMapped()

        // If mapper was not mapped before this event, the event is part of
        // discovery — return nil regardless (the acceptance criteria say the
        // *next* event after mapping triggers).
        guard wasMapped else { return nil }

        // Step 2: Check the event's note against the mapped notes. Releases
        // are dropped first so ordinary note-ups never do any selection work.
        guard event.velocity > 0 else { return nil }
        let selected = PortSelector.select(from: store.liveConnections())
        let mappedNotes = Set(selected.flatMap { $0.notes })
        guard MIDIFilter.isPadNote(event, mappedNotes: mappedNotes) else {
            return nil
        }

        // Step 3: Trigger the voice pool. A trigger failure on a note that
        // passed the gate means the mapper holds no binding for it — the
        // bank-switch signature. Below the 16-distinct threshold, stray notes
        // are indistinguishable from discovery and must not touch a working
        // map, so the note only accumulates as evidence; a successful trigger
        // clears the endpoint's evidence (an old-bank note sounding is
        // evidence against a switch).
        guard let trigger = pool.trigger(event, using: mapper) else {
            return accumulateBankSwitchEvidence(event, from: endpoint)
        }
        bankSwitchEvidence.removeValue(forKey: endpoint.id)
        // An old-bound note sounding is evidence against a stale remap, the
        // same reading bank-switch evidence gets above.
        staleRemapEvidence.removeValue(forKey: endpoint.id)

        // Step 3b: While a pad is being recorded, strikes of that pad are the
        // record gesture itself — suppress the outcome (so no flash and no
        // voice) and return nil so the gesture does not double as a trigger.
        if case .recording(pad: let recordingPad) = recording.state,
           trigger.pad == recordingPad {
            return nil
        }

        // Step 4: Flash the pad and return outcome.
        let currentTime = now()
        grid.flash(pad: trigger.pad, at: currentTime)
        let isOverride = pool.hasOverride(pad: trigger.pad)
        return PadSessionOutcome(
            pad: trigger.pad,
            gain: trigger.gain * masterVolume,
            note: event.note,
            voiceIsOverride: isOverride
        )
    }

    /// Strikes a pad directly, bypassing the hardware event pipeline: no note
    /// is observed, no mapper gate applies, and nothing enters the note store
    /// or the controller-activity log. The on-screen tap seam uses this so the
    /// GUI makes sound with or without a controller — including before
    /// auto-map completes, which discovery feeds never do.
    ///
    /// Returns nil for an out-of-range pad, a release (velocity 0), or a
    /// strike of the pad currently being recorded (the record gesture is the
    /// strike itself — the same suppression `handle` applies). The outcome's
    /// `note` is the pad's currently bound hardware note, or -1 when none is
    /// bound: a direct strike implies no note.
    public func strike(pad: Int, velocity: Int) -> PadSessionOutcome? {
        guard PadLayout.isValid(pad), velocity > 0 else { return nil }
        if case .recording(pad: let recordingPad) = recording.state,
           recordingPad == pad {
            return nil
        }
        grid.flash(pad: pad, at: now())
        return PadSessionOutcome(
            pad: pad,
            gain: mapper.gain(for: velocity) * masterVolume,
            note: mapper.noteForPad[pad] ?? -1,
            voiceIsOverride: pool.hasOverride(pad: pad)
        )
    }

    /// Advances the grid's flash expiry to the given time.
    public func advance(now: Double) {
        grid.advance(to: now)
    }

    // MARK: - Record gesture

    /// Starts (or manually stops) the record gesture on a pad, delegating to
    /// the owned `RecordingSession`. Returns the gesture's action, or nil for
    /// a pad index outside 0–15.
    public func record(pad index: Int, at time: Double) -> RecordAction? {
        recording.padDown(pad: index, at: time)
    }

    /// Advances the record gesture's state machine to the given time
    /// (arming the recording at the long-press threshold, or stopping it at
    /// the auto-cap). Returns the transition's action, or nil for no change.
    public func recordTick(now: Double) -> RecordAction? {
        recording.tick(now: now)
    }

    /// Commits the current recording as the pad's session override, validating
    /// and normalizing the buffer through the pool's `setOverride`. The
    /// recording ends (whether the commit succeeds or throws) and a successful
    /// commit makes subsequent strikes of the pad report
    /// `voiceIsOverride == true`.
    ///
    /// - Throws: `VoicePoolError` from the pool's validation (pad range, empty
    ///   or too-long buffer, non-finite sample).
    public func commitRecording(_ buffer: [Float], forPad pad: Int) throws {
        try recording.commit(buffer, forPad: pad, to: pool)
    }

    /// Installs a captured buffer as the pad's override through the pool's
    /// validation and normalization WITHOUT touching the record-gesture
    /// state. For commits that arrive after the gesture already ended (its
    /// `.stopped` was handled and the mic's finalization was awaited):
    /// `commitRecording` would end whatever recording is in progress, which
    /// could be a NEWER gesture armed on another pad while this buffer was
    /// settling — that late commit must not destroy it.
    ///
    /// - Throws: `VoicePoolError` from the pool's validation (pad range, empty
    ///   or too-long buffer, non-finite sample).
    public func applyRecordingOverride(_ buffer: [Float], forPad pad: Int) throws {
        try pool.setOverride(buffer, forPad: pad)
    }

    /// Returns the grid's current flashing pads (ascending). Exposed for
    /// testing and UI integration.
    public var flashingPads: [Int] { grid.allFlashing() }

    /// Whether the given pad is currently flashing. Exposed for testing.
    public func isFlashing(pad index: Int) -> Bool { grid.isFlashing(pad: index) }

    /// Flashes the given pad at the current time without striking it: no
    /// sound, no recording side effects. Invalid indices are silently
    /// ignored (no crash, no throw).
    public func flash(pad: Int) {
        guard PadLayout.isValid(pad) else { return }
        grid.flash(pad: pad, at: now())
    }

    /// Returns the pad's current voice buffer (session override if set, else
    /// the kit default), or nil for an index outside 0–15 or a pad with no
    /// sound.
    ///
    /// The caller is the app-layer audio graph (`AudioPlayback`), which
    /// preloads these buffers at launch so a strike can be scheduled without
    /// rendering. `VoicePool` itself stays pure Foundation logic.
    public func voiceBuffer(forPad index: Int) -> [Float]? {
        pool.voice(forPad: index)?.buffer
    }

    // MARK: - Remap persistence

    /// Manually remaps a note to a pad, delegating to `mapper.remap(note:toPad:)`.
    /// Throws `PadMapper.RemapError` when the note is outside 0–127 or the pad
    /// outside 0–15.
    public func remap(note: Int, toPad pad: Int) throws {
        try mapper.remap(note: note, toPad: pad)
    }

    /// Clears every manual binding and returns the session to auto-map:
    /// the mapper is reset to its freshly-constructed state and
    /// `feedMapperUntilMapped()` runs immediately, so a session whose note
    /// store already holds the controller's notes re-completes auto-map on
    /// the spot instead of waiting for new strikes. `savedBindings()`
    /// afterwards decodes to an empty dictionary — the bytes a relaunch
    /// needs to come up on pure auto-map. Public, like `remap(note:toPad:)`.
    public func clearRemap() {
        mapper.clearManualBindings()
        staleRemapEvidence = [:]
        feedMapperUntilMapped()
    }

    /// Returns the current manual bindings as JSON-encoded `Data` — the exact
    /// bytes a grown-up gesture should write to `UserDefaults`. Auto-mapped
    /// bindings are excluded (they re-derive from the note stream).
    public func savedBindings() throws -> Data {
        try RemapPersistence.encode(bindings: mapper.bindings())
    }

    /// Re-applies persisted bindings from JSON `Data`. Returns false — leaving
    /// the mapper untouched — when the data is malformed or holds out-of-range
    /// bindings.
    @discardableResult
    func restoreSavedBindings(from data: Data) -> Bool {
        mapper.restore(from: data)
    }

    // MARK: - Reset

    /// Restores every pad to its kit default — the session-level model of the
    /// brief's "vanish when the app restarts". Recording state, mapping, master
    /// volume, and flash state are untouched. Public so the app target's
    /// grown-ups "restore pad sounds" control can call it.
    public func resetOverrides() {
        pool.clearOverrides()
    }

    /// The pads that currently hold a recording override, ascending — the
    /// read-only answer to "which pads did this session record?". An override
    /// swaps the voice buffer without touching the `KitSound`, so nothing else
    /// exposes this: the grid's colors never change when a pad is recorded.
    /// Public so the app target's grown-ups sheet can list the session's
    /// recorded pads in-memory; empty on a fresh session and after
    /// `resetOverrides()`. Nothing is persisted.
    public func recordedPads() -> [Int] {
        PadLayout.padRange.filter { pool.hasOverride(pad: $0) }
    }

    // MARK: - Endpoint lifecycle

    /// Registers a discovered endpoint with the connection tracker, and
    /// marks its collector live in the note store so its stored notes
    /// rejoin the strike gate. Returns whether the connection status
    /// changed as a result (only the first endpoint flips disconnected →
    /// connected).
    @discardableResult
    public func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool {
        let changed = tracker.endpointAppeared(info)
        // Re-arm triggering: a reappearance clears any dormant mark, so the
        // endpoint's accumulated notes rejoin the gate without feeding the
        // mapper again (the mapping is untouched by disconnects).
        store.markLive(id: info.id)
        return changed
    }

    /// Removes a disappeared endpoint from the connection tracker, and
    /// marks its collector dormant in the note store.
    /// Returns whether the connection status changed as a result (only the
    /// last endpoint flips connected → disconnected).
    ///
    /// The disappeared endpoint's collector keeps its notes but leaves the
    /// strike gate: a transient disconnect does not lose the mapping, and
    /// triggering stays off for that endpoint until it reappears via
    /// `endpointAppeared` — the pads the controller no longer plays never
    /// make sound. When the flip to disconnected happens (the last registered
    /// endpoint disappears), the grid panics: every flash is cleared at once
    /// via `GridSessionState.unflashAll()`, so no pad keeps flashing after
    /// the controller is gone. A reconnect does not re-flash; the empty grid
    /// stays quiet until new strikes.
    ///
    /// Public so app-layer CoreMIDI glue can report endpoint-removal
    /// notifications (no behavior change from the previous internal
    /// visibility).
    @discardableResult
    public func endpointDisappeared(id: String) -> Bool {
        let changed = tracker.endpointDisappeared(id: id)
        // Go dormant: the collector's notes leave the strike gate but are
        // kept, so a reappearance re-arms without re-discovery.
        store.markDisappeared(id: id)
        if changed {
            grid.unflashAll()
        }
        return changed
    }

    /// The connection status for the status dot: `connected` while at least
    /// one endpoint is registered, `disconnected` when none are.
    public var connectionStatus: ConnectionStatus { tracker.status }

    /// The name of the first-registered controller endpoint (`nil` when no
    /// endpoint is registered), the read-out behind the grown-ups sheet's
    /// "Connected controller" row.
    public var connectedControllerName: String? { tracker.connectedControllerName }

    // MARK: - Record gesture release

    /// Ends the in-flight record gesture held on a pad, delegating to the
    /// owned `RecordingSession.padUp(at:)` (which tracks the candidate pad
    /// internally, so no pad argument is needed). Returns `.cancelled` for a
    /// pending long-press candidate, `.stopped(pad:, reason: .manual)` for an
    /// ongoing recording at least `minimumRecordingDuration` after arming,
    /// `.stopped(pad:, reason: .tooShort)` for an accidental micro-recording
    /// released too soon, or nil when there was no gesture.
    public func release(at time: Double) -> RecordAction? {
        recording.padUp(at: time)
    }

    // MARK: - Master volume

    /// Sets the session-level volume multiplier applied to every strike's
    /// outcome gain (`0.0...1.0`, no clamping — callers that want clamping can
    /// clamp before calling). A rejected value leaves the current volume
    /// untouched. Flashing is unaffected: a strike at volume 0 still flashes
    /// the pad and returns an outcome with `gain == 0.0`.
    ///
    /// - Throws: `PadSessionVolumeError.outOfRange` when `value` is not within
    ///   `0.0...1.0` (NaN is out of range by this rule).
    public func setMasterVolume(_ value: Double) throws {
        guard Self.volumeRange.contains(value) else {
            throw PadSessionVolumeError.outOfRange(value)
        }
        masterVolume = value
    }

    // MARK: - Private

    /// Per-endpoint sets of distinct unmapped in-range notes whose trigger
    /// failed. Reaching `PadMapper.padCount` (16) distinct notes is the
    /// bank-switch signature: the whole grid went silent, so the map rebuilds
    /// itself from the evidence. Never accumulated while the mapper holds
    /// manual bindings — those strikes feed `staleRemapEvidence` instead, and
    /// a grown-up's remap is kept through a bank switch.
    private var bankSwitchEvidence: [String: Set<Int>] = [:]

    /// Per-endpoint sets of distinct in-range notes whose trigger failed
    /// while the mapper holds manual bindings. Once one endpoint's set reaches
    /// `PadMapper.padCount` (16) distinct notes, `remapLooksStale` reads true
    /// — the read-out that points a grown-up at "Reset remap". Like
    /// `bankSwitchEvidence`, cleared per endpoint by a successful trigger and
    /// wholesale by `clearRemap()`; the manual bindings are never touched.
    private var staleRemapEvidence: [String: Set<Int>] = [:]

    /// Records a trigger failure as bank-switch evidence for `endpoint`. When
    /// the endpoint's evidence set reaches `PadMapper.padCount` distinct
    /// notes, re-maps immediately: clears the mapper (safe — the caller
    /// gated on `!mapper.hasManualBindings`, so no manual bindings exist to
    /// discard) and feeds the evidence notes ascending through `observe`, so
    /// the 16th observation completes auto-map and `isMapped` is true again.
    /// While the mapper holds manual bindings, the strike instead lands in the
    /// endpoint's stale-evidence set (raising `remapLooksStale` at 16 distinct
    /// notes) — the bindings survive, the read-out names the recovery.
    /// The triggering strike stays silent either way (returns nil); the next
    /// strike triggers. Recording state is untouched.
    private func accumulateBankSwitchEvidence(_ event: PadEvent,
                                              from endpoint: MIDIEndpointInfo) -> PadSessionOutcome? {
        if mapper.hasManualBindings {
            var stale = staleRemapEvidence[endpoint.id] ?? []
            stale.insert(event.note)
            staleRemapEvidence[endpoint.id] = stale
            return nil
        }
        var evidence = bankSwitchEvidence[endpoint.id] ?? []
        evidence.insert(event.note)
        guard evidence.count < PadMapper.padCount else {
            mapper.clearManualBindings()
            for note in evidence.sorted() {
                mapper.observe(PadEvent(note: note, velocity: 100))
            }
            bankSwitchEvidence.removeAll()
            return nil
        }
        bankSwitchEvidence[endpoint.id] = evidence
        return nil
    }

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
