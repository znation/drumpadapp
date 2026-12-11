// AppState+GrownUps.swift — AppState's grown-up controls cluster, split
// out of AppState.swift as a pure move (bodies and doc comments unchanged):
// learn mode, the "Test all pads" sweep, the remap reset, master volume,
// and the haptics preference. The class's stored state, `init`, `launch`,
// `sync()`, and the audio forwarders stay in AppState.swift.

import Foundation
import DrumPadCore

extension AppState {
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
}
