// SynthPrimitives.swift — Shared waveform and envelope primitives for kit renders.

import Foundation

// MARK: - Fade-out helper

/// Applies a short fade-out to the last ~5 ms of the buffer to prevent clicks.
/// Ensures the final sample is exactly 0 and the ramp reaches |sample| ≤ 0.01 before the end.
func applyFadeOut(_ buffer: inout [Float], sampleRate: Double) {
    let fadeSamples = Int(0.005 * sampleRate) // 5 ms
    let startFade = max(0, buffer.count - fadeSamples)
    let fadeLength = buffer.count - startFade
    guard fadeLength > 0 else { return }
    for i in 0..<fadeLength {
        let idx = startFade + i
        // Ramp from 1.0 to 0.0 using a linear fade
        let t = Double(i) / Double(fadeLength)
        let envelope = 1.0 - t
        buffer[idx] *= Float(envelope)
    }
    // Force the last sample to exactly 0
    buffer[buffer.count - 1] = 0.0
}

// MARK: - Shared render helpers

/// Applies the fade-out to a finished buffer and returns it.
/// Used by kit sounds that are a single tone/sweep layer (no extra transient
/// or mixing), so the fade is the only post-processing step.
func finish(_ buffer: [Float], sampleRate: Double) -> [Float] {
    var buffer = buffer
    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

/// Renders a seeded noise burst with an exponential decay envelope:
/// `noise * exp(-t * decayRate) * amplitude` per sample. Used by the noise-based
/// kit sounds (snare's noise layer, closed/open hats, shaker).
func renderNoise(
    sampleRate: Double,
    duration: Double,
    decayRate: Double,
    amplitude: Double,
    seed: UInt64
) -> [Float] {
    let count = Int(duration * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: seed)
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let decay = exp(-t * decayRate)
        buffer[i] = Float(noise * decay * amplitude)
    }
    return buffer
}

/// Renders a constant-frequency sine tone with an exponential decay envelope.
/// Used by the pure-tone kit sounds (rim, xylophone, toy piano) and the snare's tone layer.
func renderTone(
    sampleRate: Double,
    duration: Double,
    frequency: Double,
    decayRate: Double,
    amplitude: Double = 1.0
) -> [Float] {
    let count = Int(duration * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase = 2.0 * .pi * frequency * t
        let tone = sin(phase)
        let decay = exp(-t * decayRate)
        buffer[i] = Float(tone * decay * amplitude)
    }
    return buffer
}

/// Renders a sine tone whose frequency sweeps linearly from `startFreq` to
/// `endFreq` over `sweepDuration` seconds, then holds `endFreq`, with an
/// exponential decay envelope. Used by the sweep-style kit sounds (kick,
/// bubble pop, laser, animal blip, toms).
func renderSweep(
    sampleRate: Double,
    duration: Double,
    startFreq: Double,
    endFreq: Double,
    sweepDuration: Double,
    decayRate: Double
) -> [Float] {
    let count = Int(duration * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = min(1.0, t / sweepDuration)
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * decayRate)
        buffer[i] = Float(sine * decay)
    }
    return buffer
}
