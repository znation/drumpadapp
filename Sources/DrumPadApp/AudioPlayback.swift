// AudioPlayback.swift — The app's audio glue: an AVAudioEngine graph of
// preloaded one-shot voices, one player node per pad, triggered by the
// session outcome's pad and velocity-mapped gain. This file is the only
// `import AVFoundation` in the repo; everything above it stays pure.

import AVFoundation
import DrumPadCore

// MARK: - PadAudio

/// The app's audio seam: plays one pad's one-shot at a linear gain.
///
/// `SilentAudio` is the default conformance so tests and previews need no
/// hardware; `AudioPlayback` is the real AVAudioEngine implementation.
protocol PadAudio {
    func play(pad: Int, gain: Double)
}

/// No-op `PadAudio`: the default backend for tests and previews.
struct SilentAudio: PadAudio {
    func play(pad: Int, gain: Double) {}
}

// MARK: - AudioPlayback

/// AVAudioEngine playback: one `AVAudioPlayerNode` per pad, each with its
/// kit buffer preloaded as an `AVAudioPCMBuffer`, connected to the engine's
/// main mixer. `play(pad:gain:)` sets that node's volume to the gain and
/// schedules the buffer immediately.
///
/// Build with the session's sample rate and the 16 kit buffers from
/// `PadSession.voiceBuffer(forPad:)` (pads with no buffer get no node and
/// play nothing). Call `start()` once at launch; on failure (no audio
/// hardware) the caller degrades to `SilentAudio`.
final class AudioPlayback: PadAudio {
    private let engine = AVAudioEngine()
    private var nodes: [Int: AVAudioPlayerNode] = [:]
    private var pcmBuffers: [Int: AVAudioPCMBuffer] = [:]

    /// Creates the playback graph for the given sample rate and per-pad
    /// buffers. Pads missing from `buffers` (or with an empty buffer) are
    /// skipped: they get no player node and play nothing.
    init(sampleRate: Double, buffers: [Int: [Float]]) {
        let format = AVAudioFormat(
            standardFormatWithSampleRate: sampleRate, channels: 1
        )!
        for (pad, samples) in buffers where !samples.isEmpty {
            guard let frameCount = AVAudioFrameCount(exactly: samples.count) else { continue }
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
            buffer.frameLength = frameCount
            if let channel = buffer.floatChannelData?.pointee {
                samples.withUnsafeBufferPointer { pointer in
                    if let base = pointer.baseAddress {
                        channel.update(from: base, count: samples.count)
                    }
                }
            }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            nodes[pad] = node
            pcmBuffers[pad] = buffer
        }
    }

    /// Starts the audio engine. Throws when the engine cannot start (for
    /// example with no audio hardware); the caller falls back to silence.
    func start() throws {
        try engine.start()
    }

    /// Plays the pad's preloaded buffer at the given linear gain: sets the
    /// node's volume to the gain and schedules the buffer at the current
    /// time. Pads with no node (unassigned or empty buffer) play nothing.
    func play(pad: Int, gain: Double) {
        guard let node = nodes[pad], let buffer = pcmBuffers[pad] else { return }
        node.volume = Float(max(0, min(1, gain)))
        node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
    }
}
