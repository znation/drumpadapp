import Foundation

// MARK: - Drum render functions

func renderKick(sampleRate: Double) -> [Float] {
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

func renderSnare(sampleRate: Double) -> [Float] {
    let count = Int(0.2 * sampleRate)
    var buffer = renderNoise(
        sampleRate: sampleRate, duration: 0.2,
        decayRate: 20.0, amplitude: 0.7, seed: 23456
    )

    // 180 Hz tone
    let tone = renderTone(
        sampleRate: sampleRate, duration: 0.2,
        frequency: 180.0, decayRate: 15.0, amplitude: 0.3
    )
    for i in 0..<count {
        buffer[i] += tone[i]
    }

    applyFadeOut(&buffer, sampleRate: sampleRate)
    return buffer
}

func renderClosedHat(sampleRate: Double) -> [Float] {
    // High-passed noise (simulated with fast decay)
    return finish(
        renderNoise(
            sampleRate: sampleRate, duration: 0.05,
            decayRate: 60.0, amplitude: 0.8, seed: 34567
        ),
        sampleRate: sampleRate
    )
}

func renderOpenHat(sampleRate: Double) -> [Float] {
    // Longer noise burst with slower decay
    return finish(
        renderNoise(
            sampleRate: sampleRate, duration: 0.6,
            decayRate: 5.0, amplitude: 0.7, seed: 45678
        ),
        sampleRate: sampleRate
    )
}

func renderClap(sampleRate: Double) -> [Float] {
    let count = Int(0.3 * sampleRate)
    var buffer = [Float](repeating: 0, count: count)
    var rng = SplitMix64(seed: 56789)

    // 3 noise bursts of 20 ms at 0, 30ms, 60ms (20 ms burst + 10 ms gap)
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

func renderTomLow(sampleRate: Double) -> [Float] {
    // Sine sweep 100→60 Hz
    return finish(
        renderSweep(
            sampleRate: sampleRate, duration: 0.3,
            startFreq: 100.0, endFreq: 60.0, sweepDuration: 0.1, decayRate: 10.0
        ),
        sampleRate: sampleRate
    )
}

func renderTomHigh(sampleRate: Double) -> [Float] {
    // Sine sweep 200→120 Hz
    return finish(
        renderSweep(
            sampleRate: sampleRate, duration: 0.25,
            startFreq: 200.0, endFreq: 120.0, sweepDuration: 0.08, decayRate: 12.0
        ),
        sampleRate: sampleRate
    )
}

func renderRim(sampleRate: Double) -> [Float] {
    // Short click with high-frequency tone
    return finish(
        renderTone(
            sampleRate: sampleRate, duration: 0.05,
            frequency: 800.0, decayRate: 80.0, amplitude: 0.9
        ),
        sampleRate: sampleRate
    )
}
