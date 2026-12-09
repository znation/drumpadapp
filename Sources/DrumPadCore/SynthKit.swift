// SynthKit.swift — Procedural drum kit sound renderer.

// MARK: - SynthKit

/// Renders procedural drum kit sounds as mono Float buffers.
///
/// The catalog of sounds is `KitSound` (`KitSound.swift`); each sound's
/// render function lives in `SynthKitDrums.swift` or `SynthKitFun.swift` and
/// is built from the shared primitives in `SynthPrimitives.swift`.
enum SynthKit {
    /// Renders the given sound at the given sample rate.
    /// Returns a mono buffer of samples in -1...1.
    /// Deterministic: rendering the same sound twice returns byte-identical arrays.
    ///
    /// Throws `SynthRenderError.sampleRateOutOfRange` when `sampleRate` is not
    /// finite and within `VoicePool.minSampleRate`…`VoicePool.maxSampleRate`:
    /// every render function converts durations to sample counts with
    /// `Int(...)`, which traps on a non-finite rate.
    static func render(_ sound: KitSound, sampleRate: Double) throws -> [Float] {
        try validateSampleRate(sampleRate)
        return try sound.spec.render(sampleRate)
    }
}
