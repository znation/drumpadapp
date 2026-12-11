// PadErrors.swift — human-readable descriptions for DrumPadCore's error enums.

import Foundation

// MARK: - LocalizedError conformance

// Each error enum conforms to `LocalizedError` so a thrown error renders a
// single-line description naming the offending value and the accepted range.
// The enums themselves are unchanged; the descriptions live here, one file
// per responsibility (the error contracts).

extension PadSessionVolumeError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .outOfRange(let value):
            return "Volume \(value) is outside \(PadSession.volumeRange) (NaN is out of range)."
        }
    }
}

extension KitAssignmentError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .padOutOfRange(let pad):
            return "Pad \(pad) is outside 0...15."
        case .incomplete(let count):
            return "Kit assignment is incomplete: \(count) of 16 pads mapped."
        }
    }
}

extension VoicePoolError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .padOutOfRange(let pad):
            return "Pad \(pad) is outside 0...15."
        case .emptyBuffer:
            return "The supplied buffer contained no samples."
        case .nonFiniteSample(let index):
            return "Sample \(index) of the supplied buffer is not finite (NaN or infinity)."
        case .bufferTooLong(let samples, let cap):
            return "Buffer of \(samples) samples exceeds the \(cap)-sample cap for this pool's sample rate."
        case .sampleRateOutOfRange(let rate):
            return "Sample rate \(rate) is outside \(VoicePool.minSampleRate)...\(VoicePool.maxSampleRate) or not finite."
        }
    }
}

extension PadGridError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .indexOutOfRange(let index):
            return "Pad index \(index) is outside 0...15."
        case .invalidBindings(let reason):
            return "Persisted bindings are invalid: \(reason)."
        }
    }
}

extension SynthRenderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .sampleRateOutOfRange(let rate):
            return "Sample rate \(rate) is outside \(VoicePool.minSampleRate)...\(VoicePool.maxSampleRate) or not finite."
        }
    }
}

extension PadMapper.RemapError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .noteOutOfRange(let note):
            return "Note \(note) is outside the MIDI note range 0...127."
        case .padOutOfRange(let pad):
            return "Pad \(pad) is outside 0...15."
        }
    }
}
