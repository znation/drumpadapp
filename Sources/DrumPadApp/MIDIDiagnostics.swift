// MIDIDiagnostics.swift — the app-layer MIDI diagnostics seam: mirrors every
// decoded MIDI event, every endpoint appearance/removal, and every refused
// MIDI startup to the system log (os_log), so a real-hardware capture session
// (Console.app, Xcode devices, `log collect`) can record the full event
// history the sheet's capped, in-memory Controller activity monitor cannot
// hold. The default
// `SilentMIDIDiagnostics` keeps tests, previews, and non-capturing hosts
// silent, following the `SilentHaptics`/`SilentAudio` precedent. The seam is
// non-throwing and never touches routing, playback, or the activity log.

import Foundation
import os

/// Every decoded MIDI event, every endpoint lifecycle change, and every
/// refused MIDI startup, mirrored to the capture path. Call sites:
/// `AppState.routeStrike` (the same event set the activity monitor records),
/// `AppState.midiEndpointAppeared`, `AppState.midiEndpointDisappeared`, and
/// `AppState.noteMIDIStartFailure(status:)`.
protocol MIDIDiagnostics {
    /// Mirrors one decoded event: the endpoint it arrived from, its note and
    /// velocity, and the pad its outcome routed to (`nil` when it mapped to
    /// no pad).
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?)
    /// Mirrors one endpoint appearance.
    func logEndpointAppeared(id: String, name: String)
    /// Mirrors one endpoint removal.
    func logEndpointDisappeared(id: String)
    /// Mirrors one refused MIDI startup with the refused call's `OSStatus`
    /// (client or input-port creation), so a capture session can name the
    /// cause of an inert link instead of only the app's generic zero-signal
    /// state.
    func logStartFailure(status: Int)
}

/// No-op `MIDIDiagnostics`: the default backend for tests and previews.
struct SilentMIDIDiagnostics: MIDIDiagnostics {
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?) {}
    func logEndpointAppeared(id: String, name: String) {}
    func logEndpointDisappeared(id: String) {}
    func logStartFailure(status: Int) {}
}

/// Runs `body` with the MIDI-category `Logger` on hosts at or above the
/// os.Logger availability floor (macOS 14 / iOS 17 — the floor every log
/// call in this file guards on, kept so `swift build` stays green on older
/// hosts); below the floor `body` never runs, so nothing is logged — the
/// same no-log behavior the per-method guards had before this helper.
private func withMIDILog(_ body: (Logger) -> Void) {
    if #available(macOS 14, iOS 17, *) {
        body(Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI"))
    }
}

/// `MIDIDiagnostics` backed by `os.Logger` (subsystem `com.drumpad.DrumPadApp`,
/// category `MIDI`): decoded events log at `.debug`, endpoint changes at
/// `.info`, refused MIDI startups at `.error`, with every field marked
/// `privacy: .public` (note numbers and
/// endpoint names are not user content — the same subsystem the audio-failure
/// log uses, so "Data Not Collected" still holds). `os.Logger` needs macOS
/// 14 / iOS 17; below that floor nothing is logged, exactly like
/// `AudioBringUp.logAudioFailure` (the same availability floor keeps
/// `swift build` green on older hosts). Every method logs through
/// `withMIDILog(_:)`, which owns the floor check and the Logger construction.
struct OSLogMIDIDiagnostics: MIDIDiagnostics {
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?) {
        withMIDILog { logger in
            logger.debug("midi event endpoint=\(endpointName, privacy: .public) note=\(note, privacy: .public) velocity=\(velocity, privacy: .public) pad=\(pad.map(String.init) ?? "nil", privacy: .public)")
        }
    }

    func logEndpointAppeared(id: String, name: String) {
        withMIDILog { logger in
            logger.info("endpoint appeared id=\(id, privacy: .public) name=\(name, privacy: .public)")
        }
    }

    func logEndpointDisappeared(id: String) {
        withMIDILog { logger in
            logger.info("endpoint disappeared id=\(id, privacy: .public)")
        }
    }

    func logStartFailure(status: Int) {
        withMIDILog { logger in
            logger.error("midi start refused status=\(status, privacy: .public)")
        }
    }
}
