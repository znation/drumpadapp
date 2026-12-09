// SynthSampleRate.swift — Sample-rate validation for kit sound rendering.

import Foundation

// MARK: - SynthRenderError

/// Errors thrown by the SynthKit render entry points.
enum SynthRenderError: Error, Equatable {
    /// The supplied sample rate is not finite or lies outside
    /// `VoicePool.minSampleRate`…`VoicePool.maxSampleRate`.
    case sampleRateOutOfRange(Double)
}

/// Validates a sample rate before any `Int(duration * sampleRate)`
/// conversion.
///
/// Every SynthKit render function converts durations to sample counts with
/// `Int(...)`; a non-finite rate traps the conversion (fatal error), and an
/// absurd rate turns it into a huge allocation. The accepted range matches
/// `VoicePool`'s so the two boundaries cannot drift.
func validateSampleRate(_ sampleRate: Double) throws {
    guard sampleRate.isFinite
        && sampleRate >= VoicePool.minSampleRate
        && sampleRate <= VoicePool.maxSampleRate else {
        throw SynthRenderError.sampleRateOutOfRange(sampleRate)
    }
}
