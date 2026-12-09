// MicCapture.swift — App-layer seam for recording microphone audio. Keeps
// AppState's record lifecycle hardware-free: the gesture is driven through
// this protocol, tests inject a fake, and part 2/2 of the recording plan
// replaces the default backend with a real AVFoundation recorder.

import Foundation

// MARK: - MicCaptureError

/// Errors a `MicCapture` backend can throw.
enum MicCaptureError: Error {
    /// The backend cannot record (no microphone permission or hardware).
    case unavailable
}

// MARK: - MicCapture

/// Seam for recording one microphone session.
///
/// `start()` begins capture; `stop()` ends it and returns the recorded mono
/// samples at the session's sample rate, or nil when nothing was recorded.
protocol MicCapture {
    /// Begins capturing. Throws when capture cannot start.
    func start() throws
    /// Ends capture, returning the recorded mono samples (nil for none).
    func stop() throws -> [Float]?
}

// MARK: - UnavailableMicCapture

/// Default `MicCapture` backend: recording is unavailable, so `start()`
/// always throws `.unavailable` and the record gesture ends without
/// committing — the same pattern as `SilentAudio` for playback.
struct UnavailableMicCapture: MicCapture {
    func start() throws { throw MicCaptureError.unavailable }
    func stop() throws -> [Float]? { nil }
}
