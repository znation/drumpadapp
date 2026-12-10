// AudioPlaybackTests.swift — Edge-contract tests for the real playback
// backend's documented skip/no-op rules. The engine's nodes and PCM buffers
// are private, so these tests pin the observable contract: the calls the doc
// comments promise are no-ops must complete without trapping (the buffer
// builder force-unwraps a nonzero frame count, so a dropped guard is a
// crash, not a wrong value). The happy-path smoke test lives in
// AppStateTests (testAudioPlaybackPreloadsAndPlaysWithoutHardware).

import XCTest
@testable import DrumPadApp

final class AudioPlaybackTests: XCTestCase {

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
}
