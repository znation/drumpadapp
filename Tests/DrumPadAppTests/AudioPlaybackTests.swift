// AudioPlaybackTests.swift — Edge-contract tests for the real playback
// backend's documented skip/no-op rules. The engine's nodes and PCM buffers
// are private, so these tests pin the observable contract: the calls the doc
// comments promise are no-ops must complete without trapping (the buffer
// builder force-unwraps a nonzero frame count, so a dropped guard is a
// crash, not a wrong value). The happy-path smoke test lives in
// AppStateTests (testAudioPlaybackPreloadsAndPlaysWithoutHardware).
//
// The restart seam (`isRunning` / `restartIfStopped`, pinned in
// docs/invariants-appstate.md's interruption-recovery section) is tested against the
// REAL engine here — the AudioInterruptionRecoveryTests pin the same contract
// only through a fake playback, so a broken real conformance (e.g. a restart
// that never starts, the exact bug recovery exists for) would go unnoticed.

import XCTest
@testable import DrumPadApp

final class AudioPlaybackTests: XCTestCase {

    /// "`isRunning` guard means a stopped engine reports no latency": a
    /// freshly built playback has not started its engine, so it must report
    /// nil instead of the engine's (possibly stale or zero) latency. A
    /// missing guard would show a number for a stopped engine.
    func testOutputLatencyMillisecondsIsNilBeforeStart() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5]])
        XCTAssertNil(playback.outputLatencyMilliseconds,
                     "a playback whose start() was never called must report no latency")
    }

    /// "`SilentAudio` … reports no latency": the default protocol extension
    /// yields nil, so previews, tests, and the degraded-launch fallback
    /// render no latency row.
    func testSilentAudioReportsNoOutputLatency() {
        XCTAssertNil(SilentAudio().outputLatencyMilliseconds)
    }

    /// "Pads missing from `buffers` (or with an empty buffer) are skipped:
    /// they get no player node and play nothing." A skipped pad must never
    /// reach the frame-count force-unwrap with zero frames.
    func testInitSkipsEmptyBufferPadsSoPlayAndReplaceAreNoOps() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [], 1: [0.5, -0.5]])
        // Pad 0 was skipped for its empty buffer: both routes are no-ops.
        playback.play(pad: 0, gain: 1.0)
        playback.replace(pad: 0, samples: [0.25])
        // The pad that kept its buffer still plays.
        playback.play(pad: 1, gain: 0.5)
    }

    /// An empty `buffers` dictionary builds an empty graph: every pad is
    /// unassigned, so play and replace are no-ops everywhere.
    func testInitWithNoBuffersMakesEveryPadANoOp() {
        let playback = AudioPlayback(sampleRate: 44_100, buffers: [:])
        playback.play(pad: 0, gain: 0.8)
        playback.replace(pad: 0, samples: [0.1, 0.2])
        playback.play(pad: 15, gain: 0.0)
    }

    /// `replace` "Swaps the pad's preloaded PCM buffer for one rebuilt from
    /// the given samples" — the rebuild path must survive a real buffer,
    /// and the swapped buffer must still play (a rebuild bug here would
    /// trap in `makeBuffer` or leave the pad unplayable).
    func testReplaceOnAssignedPadSwapsBufferAndPadStillPlays() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [3: [0.5, -0.5, 0.25]])
        playback.replace(pad: 3, samples: [0.9, -0.9, 0.4, 0.1, -0.2, 0.3])
        playback.play(pad: 3, gain: 0.7)
    }

    /// "`isRunning` (read-through to `engine.isRunning`)": a freshly built
    /// playback has not started its engine, so it must report false. A
    /// hardcoded-true read-through would silently break the restart guard's
    /// premise ("restart only when stopped").
    func testIsRunningIsFalseBeforeStart() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5]])
        XCTAssertFalse(playback.isRunning,
                       "a playback whose start() was never called must report not-running")
    }

    /// "Restarts the engine only when it is stopped (after an interruption or
    /// a route change); a no-op while it is running": `restartIfStopped()` on
    /// the stopped engine brings it up (`isRunning` flips to true), and a
    /// redundant second call leaves it running. This is the real-backend half
    /// of the interruption-recovery guarantee — without it the pads stay
    /// silent for the rest of the session after an iOS interruption.
    /// Requires a host whose audio hardware accepts `engine.start()` (the
    /// project's test host does; a start failure throws to the caller —
    /// which logs and flags the degraded state — leaving the engine stopped).
    func testRestartIfStoppedStartsTheStoppedEngineAndIsNoOpWhileRunning() throws {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5]])
        XCTAssertFalse(playback.isRunning)
        try playback.restartIfStopped()
        XCTAssertTrue(playback.isRunning,
                      "restartIfStopped must start the stopped engine")
        // A second call is the documented no-op: still running, no trap.
        try playback.restartIfStopped()
        XCTAssertTrue(playback.isRunning)
    }

    /// "Pads with no node (unassigned or empty buffer) are a no-op" for
    /// `replace`, and an empty sample list is skipped "like `init` does":
    /// `makeBuffer` returns nil for a zero frame count instead of
    /// force-unwrapping an empty `AVAudioPCMBuffer`.
    func testReplaceOnUnassignedPadOrWithEmptySamplesIsNoOp() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [2: [0.5]])
        // Out-of-range and unassigned pad indices never index an array.
        playback.replace(pad: -1, samples: [0.5])
        playback.replace(pad: 16, samples: [0.5])
        playback.replace(pad: 99, samples: [0.5])
        // Empty samples on a real pad: nil rebuild, pad unchanged.
        playback.replace(pad: 2, samples: [])
        // The pad must still play its original buffer afterwards.
        playback.play(pad: 2, gain: 1.0)
    }

    /// A child mashing one pad: rapid re-hits schedule with `.interrupts`,
    /// so each strike chokes the pad's playing buffer instead of queueing
    /// behind it. The choke semantics are render-bound (the test host cannot
    /// audition the engine's output), so this pins the real-backend edge
    /// contract: repeated `play`/`replace` calls on one pad — including
    /// `replace` mid-storm, which swaps the buffer a later strike will
    /// schedule — complete without trapping and leave the pad playable.
    /// The guarantee is pinned in docs/invariants-appstate.md's Audio seam section
    /// with its real-run audition gap named there.
    func testRapidRetriggerHammerOnOnePadNeverTrapsAndPadStaysPlayable() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [5: [0.5, -0.5, 0.25]])
        for i in 0..<32 {
            // Alternate gains the clamp accepts (0...1) across the storm.
            playback.play(pad: 5, gain: i % 2 == 0 ? 1.0 : 0.3)
            // Swap the buffer mid-storm, as a committed recording would:
            // the next strike must schedule the rebuilt buffer fine.
            if i % 8 == 7 {
                playback.replace(pad: 5, samples: [Float(i) * 0.01, -0.1, 0.05, 0.02])
            }
        }
        // A strike after the storm still plays: interrupts did not leave the
        // node in a broken state.
        playback.play(pad: 5, gain: 0.8)
    }

    /// "`AudioPlayback.isOutputMuted` flips true then false across
    /// `setOutputMuted` without the engine started" (host-safe like
    /// `testIsRunningIsFalseBeforeStart`), and the protocol defaults keep
    /// `SilentAudio` a no-op with `isOutputMuted == false`.
    func testSetOutputMutedFlipsIsOutputMutedBeforeStart() {
        let playback = AudioPlayback(sampleRate: 48_000, buffers: [0: [0.5, -0.5]])
        XCTAssertFalse(playback.isOutputMuted)
        playback.setOutputMuted(true)
        XCTAssertTrue(playback.isOutputMuted,
                      "setOutputMuted(true) must flip the flag")
        playback.setOutputMuted(false)
        XCTAssertFalse(playback.isOutputMuted,
                       "setOutputMuted(false) must flip the flag back")
        // The protocol defaults: silent backends neither mute nor report muted.
        let silent = SilentAudio()
        silent.setOutputMuted(true)
        XCTAssertFalse(silent.isOutputMuted,
                       "the default no-op keeps SilentAudio un-muted")
    }
}
