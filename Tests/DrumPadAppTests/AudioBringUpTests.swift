// AudioBringUpTests.swift — direct tests for the audio bring-up seam
// (Sources/DrumPadApp/AudioBringUp.swift), which AppState reaches through
// one-line forwarders. The AppState-level tests pin the coordinator-visible
// half of the degraded contract; this file pins the seam's own contracts the
// forwarders cannot isolate: the bring-up stage order (session configuration
// fails before any engine exists), the held-retry guard (`retryAudio()` is a
// no-op when degraded but no retry was ever held), the success-path wiring
// (the started engine and the recovery are handed to the coordinator), and
// the inertness of an unwired seam (every callback defaults to a safe no-op,
// so a missed wiring degrades to silence instead of trapping).

import XCTest
@testable import DrumPadApp

// MARK: - Test doubles

/// Session configuration that always refuses: the injected bring-up failure
/// the seam must throw before it builds or starts any engine.
///
/// Deliberately NOT `@MainActor`: `AudioSessionConfiguring` is a nonisolated
/// protocol (the real backends conform nonisolated), so a main-actor fake's
/// conformance would cross into main-actor-isolated code — a data-race warning
/// that is an error in Swift 6 mode. The tests only call it from their own
/// `@MainActor` context.
private struct ThrowingAudioSessionConfig: AudioSessionConfiguring {
    struct Refused: Error {}
    func configureForPlayRecord() async throws { throw Refused() }
}

/// Recovery double that records the playback it was told to observe: pins
/// both that `startEngine` hands the started engine to the observer and that
/// the seam retains the recovery it wired (identity, via `===`).
///
/// Deliberately NOT `@MainActor`, for the same protocol-conformance reason
/// as `ThrowingAudioSessionConfig` above.
private final class RecordingAudioInterruptionRecovery: AudioInterruptionRecovering {
    /// Stored as `AnyObject?` so tests can pin identity with `===` (a class
    /// instance's conversion to `AnyObject` preserves identity).
    private(set) var observingPlayback: AnyObject?
    func startObserving(on playback: AudioPlaybackRestarting) {
        observingPlayback = playback as AnyObject
    }
}

@MainActor
final class AudioBringUpTests: XCTestCase {

    /// The stage order is the contract: `startEngine` configures the session
    /// FIRST, and only a successful configuration gathers the voice buffers
    /// and builds the engine. A session that refuses must throw its error to
    /// the caller and hand nothing over — no buffer gather, no engine — so a
    /// degraded launch cannot leave a half-built graph behind.
    func testStartEngineSessionFailureThrowsBeforeAnyEngineStarts() async throws {
        let seam = AudioBringUp()
        var handedOverEngines = 0
        var bufferGatherCalls = 0
        seam.onEngineStarted = { _ in handedOverEngines += 1 }
        seam.voiceBuffers = { bufferGatherCalls += 1; return [:] }

        do {
            try await seam.startEngine(audioSession: ThrowingAudioSessionConfig(),
                                       sampleRate: 48_000,
                                       sessionConfigTimeout: 5,
                                       interruptionRecovery: NoAudioInterruptionRecovery())
            XCTFail("a refusing session configuration must throw, not start an engine")
        } catch is ThrowingAudioSessionConfig.Refused {
            // The seam rethrows the session's own error: the coordinator's
            // degrade contract depends on the failure reaching `launch`'s catch.
        }

        XCTAssertEqual(handedOverEngines, 0,
                       "a failed session configuration must never hand an engine to the coordinator")
        XCTAssertEqual(bufferGatherCalls, 0,
                       "the buffer gather runs only after a successful configuration")
    }

    /// The held-retry guard: `retryAudio()` re-runs a held bring-up closure
    /// and clears the degraded flag only on success — but when the state is
    /// degraded and NO retry was ever held (no successful bring-up and no
    /// launch-catch hold), the call must be a quiet no-op: nothing re-run,
    /// nothing reported. Clearing the flag here would tell the status area
    /// the audio is live when no engine was ever started.
    func testRetryAudioWithNoHeldRetryIsNoOpEvenWhenDegraded() async {
        let seam = AudioBringUp()
        var degradedChanges: [Bool] = []
        seam.isDegraded = { true }
        seam.onDegradedChanged = { degradedChanges.append($0) }
        // Deliberately no `holdAudioRetry`: the retry closure stays nil.

        await seam.retryAudio()

        XCTAssertTrue(degradedChanges.isEmpty,
                      "a degraded state with no held retry must not report a change — the flag only clears on a successful re-run")
    }

    /// The success-path wiring: a successful bring-up hands the coordinator
    /// the started engine (`onEngineStarted`) and retains the interruption
    /// recovery (`onRecoveryRetained`) for the life of the state. A missed
    /// callback here would silently no-op the engine assignment or drop the
    /// recovery's retain — the failure mode the extraction's risk note names.
    func testStartEngineSuccessHandsOverStartedEngineAndRetainsRecovery() async throws {
        let seam = AudioBringUp()
        var handedOver: PadAudio?
        var retainedRecovery: AnyObject?
        seam.onEngineStarted = { handedOver = $0 }
        seam.onRecoveryRetained = { retainedRecovery = $0 as AnyObject }
        // One pad's buffer: the real bring-up always gathers the kit's
        // buffers before building the graph (an empty graph is not the
        // production shape this seam builds).
        seam.voiceBuffers = { [0: [0.5, -0.5]] }

        let recovery = RecordingAudioInterruptionRecovery()
        try await seam.startEngine(audioSession: NoAudioSessionConfig(),
                                   sampleRate: 48_000,
                                   sessionConfigTimeout: 5,
                                   interruptionRecovery: recovery)

        let engine = try XCTUnwrap(handedOver as? AudioPlayback,
                                   "a successful bring-up must hand over the started engine")
        XCTAssertTrue(engine.isRunning,
                      "the handed-over engine must be started, not merely built")
        XCTAssertTrue(retainedRecovery === recovery,
                      "the seam must retain the recovery it wired for the life of the state")
        XCTAssertTrue(recovery.observingPlayback === engine,
                      "the started engine must be the playback the recovery observes")
    }

    /// An unwired seam is inert: every callback defaults to a safe no-op, so
    /// a seam the coordinator never wired cannot trap or report — the same
    /// default-backend precedent as `NoAudioSessionConfig` and `SilentAudio`
    /// (pinned for `restartAudioIfStopped` at the AppState level in
    /// `testRestartAudioIfStoppedIsSafeNoOpOnSilentBackend`; the default
    /// `isDegraded` half is pinned here).
    func testUnwiredSeamIsInertWithDefaultCallbacks() async {
        let seam = AudioBringUp()
        // A recorder on the reporting channel so "cannot report" is pinned,
        // not merely unobservable: the defaults under test (`isDegraded`,
        // `currentEngine`) stay unwired.
        var degradedChanges: [Bool] = []
        seam.onDegradedChanged = { degradedChanges.append($0) }
        // Default `isDegraded` reports false: `retryAudio()` must be a no-op
        // without ever touching the (nil) retry closure.
        await seam.retryAudio()
        // Default `currentEngine` returns `SilentAudio`, which does not
        // conform to `AudioPlaybackRestarting`: the conditional cast fails
        // and the call is a safe no-op.
        seam.restartAudioIfStopped()
        XCTAssertTrue(degradedChanges.isEmpty,
                      "an inert seam must report nothing — a default that flipped the flag would tell the status area audio is live when it is not")
    }
}
