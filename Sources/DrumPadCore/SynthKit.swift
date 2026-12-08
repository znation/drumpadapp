import Foundation

// MARK: - Seeded PRNG (SplitMix64-style)

/// A deterministic 64-bit PRNG for reproducible noise-based renders.
struct SplitMix64 {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    /// Returns the next pseudo-random UInt64.
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }

    /// Returns a pseudo-random Double in [0, 1).
    mutating func nextDouble() -> Double {
        return Double(next() >> 11) * (1.0 / 9007199254740992.0)
    }

    /// Returns a pseudo-random Double in [-1, 1).
    mutating func nextSigned() -> Double {
        return nextDouble() * 2.0 - 1.0
    }
}

// MARK: - SynthSpec

/// Describes how to render a single sound.
struct SynthSpec {
    let name: String
    let duration: Double
    let render: (Double) -> [Float]
}

// MARK: - KitSound

/// The 16 procedural kit sounds: 8 drums and 8 fun/melodic.
enum KitSound: CaseIterable, Sendable {
    // Drums
    case kick, snare, closedHat, openHat, clap, tomLow, tomHigh, rim
    // Fun/melodic
    case xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip

    /// The sound's spec (name, duration, render closure).
    var spec: SynthSpec {
        switch self {
        case .kick:
            return SynthSpec(name: "Kick", duration: 0.4) { sr in
                renderKick(sampleRate: sr)
            }
        case .snare:
            return SynthSpec(name: "Snare", duration: 0.2) { sr in
                renderSnare(sampleRate: sr)
            }
        case .closedHat:
            return SynthSpec(name: "Closed Hat", duration: 0.05) { sr in
                renderClosedHat(sampleRate: sr)
            }
        case .openHat:
            return SynthSpec(name: "Open Hat", duration: 0.6) { sr in
                renderOpenHat(sampleRate: sr)
            }
        case .clap:
            return SynthSpec(name: "Clap", duration: 0.3) { sr in
                renderClap(sampleRate: sr)
            }
        case .tomLow:
            return SynthSpec(name: "Tom Low", duration: 0.3) { sr in
                renderTomLow(sampleRate: sr)
            }
        case .tomHigh:
            return SynthSpec(name: "Tom High", duration: 0.25) { sr in
                renderTomHigh(sampleRate: sr)
            }
        case .rim:
            return SynthSpec(name: "Rim", duration: 0.05) { sr in
                renderRim(sampleRate: sr)
            }
        case .xylophone:
            return SynthSpec(name: "Xylophone", duration: 0.5) { sr in
                renderXylophone(sampleRate: sr)
            }
        case .bubblePop:
            return SynthSpec(name: "Bubble Pop", duration: 0.15) { sr in
                renderBubblePop(sampleRate: sr)
            }
        case .laser:
            return SynthSpec(name: "Laser", duration: 0.3) { sr in
                renderLaser(sampleRate: sr)
            }
        case .shaker:
            return SynthSpec(name: "Shaker", duration: 0.1) { sr in
                renderShaker(sampleRate: sr)
            }
        case .toyPiano:
            return SynthSpec(name: "Toy Piano", duration: 0.6) { sr in
                renderToyPiano(sampleRate: sr)
            }
        case .marimba:
            return SynthSpec(name: "Marimba", duration: 0.5) { sr in
                renderMarimba(sampleRate: sr)
            }
        case .thunder:
            return SynthSpec(name: "Thunder", duration: 1.5) { sr in
                renderThunder(sampleRate: sr)
            }
        case .animalBlip:
            return SynthSpec(name: "Animal Blip", duration: 0.2) { sr in
                renderAnimalBlip(sampleRate: sr)
            }
        }
    }

    /// The sound's display name.
    var name: String { spec.name }

    /// The sound's duration in seconds.
    var duration: Double { spec.duration }
}

// MARK: - SynthKit

/// Renders procedural drum kit sounds as mono Float buffers.
enum SynthKit {
    /// Renders the given sound at the given sample rate.
    /// Returns a mono buffer of samples in -1...1.
    /// Deterministic: rendering the same sound twice returns byte-identical arrays.
    static func render(_ sound: KitSound, sampleRate: Double) -> [Float] {
        return sound.spec.render(sampleRate)
    }
}

// MARK: - Fade-out helper

/// Applies a short fade-out to the last ~5 ms of the buffer to prevent clicks.
/// Ensures the final sample is exactly 0 and the ramp reaches |sample| ≤ 0.01 before the end.
private func applyFadeOut(_ buffer: inout [Float], sampleRate: Double) {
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

// MARK: - Render functions

private func renderKick(sampleRate: Double) -> [Float] {
    let count = Int(0.4 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 12345)

    // Sine sweep 120→50 Hz
    let startFreq = 120.0
    let endFreq = 50.0
    let sweepDuration = 0.15
    let sweepSamples = Int(sweepDuration * sampleRate)

    for i in 0..<count {
        let t = Double(i) / sampleRate
        var freq: Double
        if i < sweepSamples {
            // Linear sweep from startFreq to endFreq
            let progress = Double(i) / Double(sweepSamples)
            freq = startFreq + (endFreq - startFreq) * progress
        } else {
            freq = endFreq
        }
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        // Exponential decay envelope
        let decay = exp(-t * 8.0)
        buffer[i] = Float(sine * decay)
    }

    // Add click transient in first 5 ms (reduced amplitude to stay in range)
    let clickSamples = Int(0.005 * sampleRate)
    for i in 0..<min(clickSamples, count) {
        let noise = rng.nextSigned()
        buffer[i] += Float(noise * 0.3)
    }

    // Clamp to [-1, 1] before fade-out
    for i in 0..<count {
        buffer[i] = max(-1.0, min(1.0, buffer[i]))
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderSnare(sampleRate: Double) -> [Float] {
    let count = Int(0.2 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 23456)

    // Noise burst
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let decay = exp(-t * 20.0)
        buffer[i] = Float(noise * decay * 0.7)
    }

    // 180 Hz tone
    let toneFreq = 180.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase = 2.0 * .pi * toneFreq * t
        let tone = sin(phase)
        let decay = exp(-t * 15.0)
        buffer[i] += Float(tone * decay * 0.3)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderClosedHat(sampleRate: Double) -> [Float] {
    let count = Int(0.05 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 34567)

    // High-passed noise (simulated with fast decay)
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let decay = exp(-t * 60.0)
        buffer[i] = Float(noise * decay * 0.8)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderOpenHat(sampleRate: Double) -> [Float] {
    let count = Int(0.6 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 45678)

    // Longer noise burst with slower decay
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let decay = exp(-t * 5.0)
        buffer[i] = Float(noise * decay * 0.7)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderClap(sampleRate: Double) -> [Float] {
    let count = Int(0.3 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 56789)

    // 3 noise bursts at 0, 10ms, 20ms
    let burstDuration = 0.02
    let burstSamples = Int(burstDuration * sampleRate)
    let burstGap = 0.01
    let gapSamples = Int(burstGap * sampleRate)

    for burst in 0..<3 {
        let burstStart = burst * (burstSamples + gapSamples)
        for i in 0..<burstSamples {
            let idx = burstStart + i
            guard idx < count else { break }
            let t = Double(i) / sampleRate
            let noise = rng.nextSigned()
            let decay = exp(-t * 40.0)
            buffer[idx] += Float(noise * decay * 0.6)
        }
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderTomLow(sampleRate: Double) -> [Float] {
    let count = Int(0.3 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Sine sweep 100→60 Hz
    let startFreq = 100.0
    let endFreq = 60.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = min(1.0, t / 0.1)
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * 10.0)
        buffer[i] = Float(sine * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderTomHigh(sampleRate: Double) -> [Float] {
    let count = Int(0.25 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Sine sweep 200→120 Hz
    let startFreq = 200.0
    let endFreq = 120.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = min(1.0, t / 0.08)
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * 12.0)
        buffer[i] = Float(sine * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderRim(sampleRate: Double) -> [Float] {
    let count = Int(0.05 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Short click with high-frequency tone
    let toneFreq = 800.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase = 2.0 * .pi * toneFreq * t
        let tone = sin(phase)
        let decay = exp(-t * 80.0)
        buffer[i] = Float(tone * decay * 0.9)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderXylophone(sampleRate: Double) -> [Float] {
    let count = Int(0.5 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Pentatonic note (C5 = 523.25 Hz)
    let freq = 523.25
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase = 2.0 * .pi * freq * t
        let tone = sin(phase)
        let decay = exp(-t * 6.0)
        buffer[i] = Float(tone * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderBubblePop(sampleRate: Double) -> [Float] {
    let count = Int(0.15 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Fast upward sweep
    let startFreq = 200.0
    let endFreq = 800.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = t / 0.15
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * 20.0)
        buffer[i] = Float(sine * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderLaser(sampleRate: Double) -> [Float] {
    let count = Int(0.3 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Downward sweep 1000→100 Hz
    let startFreq = 1000.0
    let endFreq = 100.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = t / 0.3
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * 8.0)
        buffer[i] = Float(sine * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderShaker(sampleRate: Double) -> [Float] {
    let count = Int(0.1 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 67890)

    // Short noise burst
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let decay = exp(-t * 30.0)
        buffer[i] = Float(noise * decay * 0.7)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderToyPiano(sampleRate: Double) -> [Float] {
    let count = Int(0.6 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Simple tone (A4 = 440 Hz)
    let freq = 440.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase = 2.0 * .pi * freq * t
        let tone = sin(phase)
        let decay = exp(-t * 4.0)
        buffer[i] = Float(tone * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderMarimba(sampleRate: Double) -> [Float] {
    let count = Int(0.5 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Marimba-ish: fundamental + harmonics
    let fundamental = 261.63 // C4
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let phase1 = 2.0 * .pi * fundamental * t
        let phase2 = 2.0 * .pi * fundamental * 2 * t
        let phase3 = 2.0 * .pi * fundamental * 3 * t
        let tone = sin(phase1) + 0.5 * sin(phase2) + 0.3 * sin(phase3)
        let decay = exp(-t * 8.0)
        buffer[i] = Float(tone * decay * 0.4)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderThunder(sampleRate: Double) -> [Float] {
    let count = Int(1.5 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 78901)

    // Low-frequency rumble with noise
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let noise = rng.nextSigned()
        let rumble = sin(2.0 * .pi * 40.0 * t) * 0.3
        let decay = exp(-t * 2.0)
        buffer[i] = Float((noise * 0.5 + rumble) * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

private func renderAnimalBlip(sampleRate: Double) -> [Float] {
    let count = Int(0.2 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)

    // Quick upward blip
    let startFreq = 400.0
    let endFreq = 1200.0
    for i in 0..<count {
        let t = Double(i) / sampleRate
        let progress = t / 0.2
        let freq = startFreq + (endFreq - startFreq) * progress
        let phase = 2.0 * .pi * freq * t
        let sine = sin(phase)
        let decay = exp(-t * 15.0)
        buffer[i] = Float(sine * decay)
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}
