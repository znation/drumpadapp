// AppState+Routing.swift — AppState's MIDI routing and strike-lifecycle
// cluster, split out of AppState.swift as a pure move (bodies and doc
// comments unchanged): strike simulation and on-screen taps, endpoint
// registration and removal, the controller-activity log, the MIDI
// start-failure flag, and the strike playback/haptics seam. The class's
// stored state, `init`, `launch`, `sync()`, and the audio forwarders stay
// in AppState.swift.

import Foundation
import DrumPadCore

extension AppState {
    /// Reports a refused `MIDILink.start()` attempt: raises
    /// `midiStartFailed` (idempotent — the hook fires on every failed
    /// attempt, including retries), and mirrors the refused call's
    /// `OSStatus` to the diagnostics seam so a capture session can name the
    /// cause of the inert link.
    func noteMIDIStartFailure(status: Int) {
        midiStartFailed = true
        midiDiagnostics.logStartFailure(status: status)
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

    /// Plays audio and fires haptics for a non-nil strike outcome. A nil
    /// outcome (discovery phase, unmapped note, learn-mode bind) is silent.
    private func playStrike(_ outcome: PadSessionOutcome?) {
        guard let outcome else { return }
        audio.play(pad: outcome.pad, gain: outcome.gain)
        if hapticsEnabled { haptics.trigger() }
    }
}
