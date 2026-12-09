import Foundation

// MARK: - Fun/melodic render functions

func renderXylophone(sampleRate: Double) -> [Float] {
    // Pentatonic note (C5 = 523.25 Hz)
    return finish(
        renderTone(
            sampleRate: sampleRate, duration: 0.5,
            frequency: 523.25, decayRate: 6.0
        ),
        sampleRate: sampleRate
    )
}

func renderBubblePop(sampleRate: Double) -> [Float] {
    // Fast upward sweep
    return finish(
        renderSweep(
            sampleRate: sampleRate, duration: 0.15,
            startFreq: 200.0, endFreq: 800.0, sweepDuration: 0.15, decayRate: 20.0
        ),
        sampleRate: sampleRate
    )
}

func renderLaser(sampleRate: Double) -> [Float] {
    // Downward sweep 1000→100 Hz
    return finish(
        renderSweep(
            sampleRate: sampleRate, duration: 0.3,
            startFreq: 1000.0, endFreq: 100.0, sweepDuration: 0.3, decayRate: 8.0
        ),
        sampleRate: sampleRate
    )
}

func renderShaker(sampleRate: Double) -> [Float] {
    // Short noise burst
    return finish(
        renderNoise(
            sampleRate: sampleRate, duration: 0.1,
            decayRate: 30.0, amplitude: 0.7, seed: 67890
        ),
        sampleRate: sampleRate
    )
}

func renderToyPiano(sampleRate: Double) -> [Float] {
    // Simple tone (A4 = 440 Hz)
    return finish(
        renderTone(
            sampleRate: sampleRate, duration: 0.6,
            frequency: 440.0, decayRate: 4.0
        ),
        sampleRate: sampleRate
    )
}

func renderMarimba(sampleRate: Double) -> [Float] {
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

func renderThunder(sampleRate: Double) -> [Float] {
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

func renderAnimalBlip(sampleRate: Double) -> [Float] {
    // Quick upward blip
    return finish(
        renderSweep(
            sampleRate: sampleRate, duration: 0.2,
            startFreq: 400.0, endFreq: 1200.0, sweepDuration: 0.2, decayRate: 15.0
        ),
        sampleRate: sampleRate
    )
}
