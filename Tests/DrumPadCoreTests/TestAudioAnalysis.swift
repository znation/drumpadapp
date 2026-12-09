// TestAudioAnalysis.swift — Shared signal-analysis helpers for DrumPadCore tests.

import Foundation

/// Shared signal-analysis helpers for DrumPadCore tests.
///
/// Used by SynthKitTests and SynthPrimitivesTests to estimate the dominant
/// frequency of a rendered buffer segment.

/// Counts zero crossings (negative-to-positive or positive-to-negative
/// transitions) in `buffer[start..<end]`.
func zeroCrossings(_ buffer: [Float], from start: Int, to end: Int) -> Int {
    var crossings = 0
    for i in (start + 1)..<end {
        if (buffer[i] >= 0 && buffer[i-1] < 0) || (buffer[i] < 0 && buffer[i-1] >= 0) {
            crossings += 1
        }
    }
    return crossings
}

/// Estimates the dominant frequency of a buffer segment via zero-crossing
/// counting: crossings / (2 * duration). Valid for a single dominant tone.
func estimatedFrequency(_ buffer: [Float], from start: Int, to end: Int, sampleRate: Double) -> Double {
    let crossings = zeroCrossings(buffer, from: start, to: end)
    let duration = Double(end - start) / sampleRate
    return Double(crossings) / (2.0 * duration)
}
