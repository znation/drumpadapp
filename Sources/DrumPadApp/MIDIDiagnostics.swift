// MIDIDiagnostics.swift — the app-layer MIDI diagnostics seam: mirrors every
// decoded MIDI event and every endpoint appearance/removal to the system log
// (os_log), so a real-hardware capture session (Console.app, Xcode devices,
// `log collect`) can record the full event history the sheet's capped,
// in-memory Controller activity monitor cannot hold. The default
// `SilentMIDIDiagnostics` keeps tests, previews, and non-capturing hosts
// silent, following the `SilentHaptics`/`SilentAudio` precedent. The seam is
// non-throwing and never touches routing, playback, or the activity log.

import Foundation
import os

/// Every decoded MIDI event and every endpoint lifecycle change, mirrored to
/// the capture path. Call sites: `AppState.routeStrike` (the same event set
/// the activity monitor records), `AppState.midiEndpointAppeared`, and
/// `AppState.midiEndpointDisappeared`.
protocol MIDIDiagnostics {
    /// Mirrors one decoded event: the endpoint it arrived from, its note and
    /// velocity, and the pad its outcome routed to (`nil` when it mapped to
    /// no pad).
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?)
    /// Mirrors one endpoint appearance.
    func logEndpointAppeared(id: String, name: String)
    /// Mirrors one endpoint removal.
    func logEndpointDisappeared(id: String)
}

/// No-op `MIDIDiagnostics`: the default backend for tests and previews.
struct SilentMIDIDiagnostics: MIDIDiagnostics {
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?) {}
    func logEndpointAppeared(id: String, name: String) {}
    func logEndpointDisappeared(id: String) {}
}

/// `MIDIDiagnostics` backed by `os.Logger` (subsystem `com.drumpad.DrumPadApp`,
/// category `MIDI`): decoded events log at `.debug`, endpoint changes at
/// `.info`, with every field marked `privacy: .public` (note numbers and
/// endpoint names are not user content — the same subsystem the audio-failure
/// log uses, so "Data Not Collected" still holds). `os.Logger` needs macOS
/// 14 / iOS 17; below that floor nothing is logged, exactly like
/// `AppState.logAudioFailure` (the same availability floor keeps `swift
/// build` green on older hosts).
struct OSLogMIDIDiagnostics: MIDIDiagnostics {
    func logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?) {
        if #available(macOS 14, iOS 17, *) {
            Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")
                .debug("midi event endpoint=\(endpointName, privacy: .public) note=\(note, privacy: .public) velocity=\(velocity, privacy: .public) pad=\(pad.map(String.init) ?? "nil", privacy: .public)")
        }
    }

    func logEndpointAppeared(id: String, name: String) {
        if #available(macOS 14, iOS 17, *) {
            Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")
                .info("endpoint appeared id=\(id, privacy: .public) name=\(name, privacy: .public)")
        }
    }

    func logEndpointDisappeared(id: String) {
        if #available(macOS 14, iOS 17, *) {
            Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")
                .info("endpoint disappeared id=\(id, privacy: .public)")
        }
    }
}
