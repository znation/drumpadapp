// AudioPlayback.swift — The app's audio glue: an AVAudioEngine graph of
// preloaded one-shot voices, one player node per pad, triggered by the
// session outcome's pad and velocity-mapped gain. The repo's playback-side
// AVFoundation consumer; the capture side lives in `MicCapture.swift`
// (its test, `MicCaptureTests.swift`, imports AVFoundation too). Everything
// above it stays pure.

import AVFoundation
import DrumPadCore

// MARK: - PadAudio

/// The app's audio seam: plays one pad's one-shot at a linear gain.
///
/// `SilentAudio` is the default conformance so tests and previews need no
/// hardware; `AudioPlayback` is the real AVAudioEngine implementation.
protocol PadAudio {
    /// Plays the pad's preloaded one-shot at the given linear gain; a pad
    /// with no loaded buffer (unassigned or empty) plays nothing.
    func play(pad: Int, gain: Double)
    /// Replaces the pad's currently loaded sound with the given samples, so
    /// the next strike plays them (e.g. a committed recording override).
    func replace(pad: Int, samples: [Float])
    /// Silences or restores the playback output while a record gesture is
    /// armed, so strike audio cannot bleed into the mic capture: `true`
    /// mutes every pad's sound, `false` restores it. The commit audition
    /// runs after the un-mute, so a committed recording stays audible.
    func setOutputMuted(_ muted: Bool)
    /// Whether the playback output is currently muted. False for backends
    /// that cannot mute (silent, fakes, previews).
    var isOutputMuted: Bool { get }
    /// The engine's output latency in whole milliseconds, for the grown-ups
    /// sheet's latency read-out (the app-measurable half of strike-to-sound
    /// latency). nil when the backend cannot report one (silent backends,
    /// a stopped engine): the read-out row simply disappears.
    var outputLatencyMilliseconds: Int? { get }
}

extension PadAudio {
    /// Default no-op: silent backends have no loaded buffer to swap.
    func replace(pad: Int, samples: [Float]) {}
    /// Default nil: backends without a measurable engine latency (silent,
    /// fakes, previews) report none, so the read-out renders nothing.
    var outputLatencyMilliseconds: Int? { nil }
    /// Default no-op: silent backends have no output to mute.
    func setOutputMuted(_ muted: Bool) {}
    /// Default false: silent backends never mute.
    var isOutputMuted: Bool { false }
}

/// No-op `PadAudio`: the default backend for tests and previews.
struct SilentAudio: PadAudio {
    func play(pad: Int, gain: Double) {}
}

// MARK: - AudioPlayback

/// AVAudioEngine playback: one `AVAudioPlayerNode` per pad, each with its
/// kit buffer preloaded as an `AVAudioPCMBuffer`, connected to the engine's
/// main mixer. `play(pad:gain:)` sets that node's volume to the gain and
/// schedules the buffer with the `.interrupts` option: a strike on a pad
/// chokes any buffer already playing on that pad's node (standard drum-machine
/// retrigger — the latest hit sounds immediately instead of queueing behind
/// the previous one); strikes on different pads are independent nodes and
/// still sound together.
///
/// Build with the session's sample rate and the 16 kit buffers from
/// `PadSession.voiceBuffer(forPad:)` (pads with no buffer get no node and
/// play nothing). Call `start()` once at launch; on failure (no audio
/// hardware) the caller degrades to `SilentAudio`.
final class AudioPlayback: PadAudio, AudioPlaybackRestarting {
    private let engine = AVAudioEngine()
    private let format: AVAudioFormat
    private var nodes: [Int: AVAudioPlayerNode] = [:]
    private var pcmBuffers: [Int: AVAudioPCMBuffer] = [:]

    /// Creates the playback graph for the given sample rate and per-pad
    /// buffers. Pads missing from `buffers` (or with an empty buffer) are
    /// skipped: they get no player node and play nothing.
    init(sampleRate: Double, buffers: [Int: [Float]]) {
        format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate, channels: 1
        )!
        for (pad, samples) in buffers where !samples.isEmpty {
            guard let buffer = makeBuffer(from: samples) else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            nodes[pad] = node
            pcmBuffers[pad] = buffer
        }
    }

    /// Builds one pad's PCM buffer from mono samples with the graph's format.
    /// Returns nil when the sample count is not a valid frame count (an empty
    /// buffer, which the graph skips like `init` does).
    private func makeBuffer(from samples: [Float]) -> AVAudioPCMBuffer? {
        guard let frameCount = AVAudioFrameCount(exactly: samples.count),
              frameCount > 0 else { return nil }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount
        if let channel = buffer.floatChannelData?.pointee {
            samples.withUnsafeBufferPointer { pointer in
                if let base = pointer.baseAddress {
                    channel.update(from: base, count: samples.count)
                }
            }
        }
        return buffer
    }

    /// Whether the playback output is currently muted by the record gesture.
    private(set) var isOutputMuted = false

    /// Mutes the engine's main mixer (`true`) or restores it to full volume
    /// (`false`). The mixer is the only place the output level is set —
    /// `play` sets per-node gains, never the mixer's — so one flip silences
    /// every pad at once. Safe before `start()`: the flag flips and the
    /// mixer volume is set on the stopped graph.
    func setOutputMuted(_ muted: Bool) {
        isOutputMuted = muted
        engine.mainMixerNode.volume = muted ? 0 : 1
    }

    /// Starts the audio engine. Throws when the engine cannot start (for
    /// example with no audio hardware); the caller falls back to silence.
    func start() throws {
        try engine.start()
    }

    /// Whether the engine is currently running. An iOS audio interruption
    /// (or a route change) stops the engine and clears this flag; the
    /// preloaded graph survives, so `restartIfStopped()` can bring it back.
    var isRunning: Bool { engine.isRunning }

    /// The engine's output latency in whole milliseconds (rounded), or nil
    /// when the engine is stopped or reports no positive latency: a stopped
    /// engine (interruption, backgrounding, degraded launch) must not show a
    /// stale number, so the grown-ups sheet's row disappears instead.
    /// iOS-only: the latency API is `AVAudioSession.outputLatency`
    /// (`API_UNAVAILABLE(macos)` — `AVAudioEngine` has no latency member on
    /// any SDK), so other platforms keep the protocol's nil default (the
    /// product is an iPad).
#if os(iOS)
    var outputLatencyMilliseconds: Int? {
        guard isRunning else { return nil }
        let latency = AVAudioSession.sharedInstance().outputLatency
        guard latency > 0 else { return nil }
        return Int((latency * 1000).rounded())
    }
#endif

    /// Restarts the engine only when it is stopped (after an interruption or
    /// a route change); a no-op while it is running, so a redundant call can
    /// never double-start. Throws when the restart fails (no audio hardware,
    /// the session refuses): the engine stays stopped, and the caller reports
    /// the failure — a swallowed restart failure would leave the pads silent
    /// with zero signal, the same swallow the launch path rejects.
    func restartIfStopped() throws {
        guard !engine.isRunning else { return }
        try engine.start()
    }

    /// Plays the pad's preloaded buffer at the given linear gain: sets the
    /// node's volume to the gain and schedules the buffer at the current
    /// time with `.interrupts`, so a rapid re-hit of the same pad chokes
    /// whatever that pad was still playing and sounds immediately instead of
    /// queueing behind it. Pads with no node (unassigned or empty buffer)
    /// play nothing; other pads' nodes are untouched and keep playing.
    func play(pad: Int, gain: Double) {
        guard let node = nodes[pad], let buffer = pcmBuffers[pad] else { return }
        node.volume = Float(max(0, min(1, gain)))
        node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
    }

    /// Swaps the pad's preloaded PCM buffer for one rebuilt from the given
    /// samples, so the next `play` schedules the new sound (PLAN.md §8: a
    /// committed recording override plays immediately from that pad). Pads
    /// with no node (unassigned or empty buffer) are a no-op.
    func replace(pad: Int, samples: [Float]) {
        guard nodes[pad] != nil, let buffer = makeBuffer(from: samples) else { return }
        pcmBuffers[pad] = buffer
    }
}
