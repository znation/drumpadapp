// PadErrors.swift — human-readable descriptions for DrumPadCore's error enums.

import Foundation

// MARK: - LocalizedError conformance

/// Inclusive rendering of `PadLayout.padRange` for error text ("0...15"): the
/// range is half-open (`0..<16`), but the messages' pinned wording names the
/// last valid index. Derived from the single definition, never a fresh literal.
/// Internal (not file-private) so throw sites outside this file — e.g.
/// `RemapPersistence.decodeBindingData`'s `invalidBindings` reasons — render
/// the same bound from the same single definition.
var padRangeText: String {
    "\(PadLayout.padRange.lowerBound)...\(PadLayout.padRange.upperBound - 1)"
}

/// The identical "Pad N is outside 0...15." wording shared by the three
/// pad-range error cases (`KitAssignmentError.padOutOfRange`,
/// `VoicePoolError.padOutOfRange`, `PadMapper.RemapError.padOutOfRange`): the
/// sentence lives here once so an edit cannot desynchronize the enums. The
/// wording is pinned by `PadErrorDescriptionTests`. File-private — the error
/// descriptions are the only consumers. `PadGridError.indexOutOfRange` renders
/// a distinct "Pad index N …" sentence and deliberately does not use this.
private func padOutOfRangeText(_ pad: Int) -> String {
    "Pad \(pad) is outside \(padRangeText)."
}

/// The identical sample-rate sentence shared by `VoicePoolError` and
/// `SynthRenderError`'s `sampleRateOutOfRange` cases, for the same reason:
/// the wording lives here once. Pinned by `PadErrorDescriptionTests`.
private func sampleRateOutOfRangeText(_ rate: Double) -> String {
    "Sample rate \(rate) is outside \(VoicePool.minSampleRate)...\(VoicePool.maxSampleRate) or not finite."
}

// Each error enum conforms to `LocalizedError` so a thrown error renders a
// single-line description naming the offending value and the accepted range.
// Range endpoints are interpolated from the single-definition boundary
// constants (`PadSession.volumeRange`, `PadLayout.padRange`, `MIDINote.range`,
// `VoicePool.minSampleRate`/`maxSampleRate`) so a message can never drift from
// the boundary it names. The enums themselves are unchanged; the descriptions
// live here, one file per responsibility (the error contracts).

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
            return padOutOfRangeText(pad)
        case .incomplete(let count):
            return "Kit assignment is incomplete: \(count) of \(PadLayout.padRange.count) pads mapped."
        }
    }
}

extension VoicePoolError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .padOutOfRange(let pad):
            return padOutOfRangeText(pad)
        case .emptyBuffer:
            return "The supplied buffer contained no samples."
        case .nonFiniteSample(let index):
            return "Sample \(index) of the supplied buffer is not finite (NaN or infinity)."
        case .bufferTooLong(let samples, let cap):
            return "Buffer of \(samples) samples exceeds the \(cap)-sample cap for this pool's sample rate."
        case .quietRecording(let peak):
            return "Recording peak \(peak) is below the quiet threshold \(VoicePool.quietPeakThreshold) — the capture is near-silent."
        case .sampleRateOutOfRange(let rate):
            return sampleRateOutOfRangeText(rate)
        }
    }
}

extension PadGridError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .indexOutOfRange(let index):
            return "Pad index \(index) is outside \(padRangeText)."
        case .invalidBindings(let reason):
            return "Persisted bindings are invalid: \(reason)."
        }
    }
}

extension SynthRenderError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .sampleRateOutOfRange(let rate):
            return sampleRateOutOfRangeText(rate)
        }
    }
}

extension PadMapper.RemapError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .noteOutOfRange(let note):
            return "Note \(note) is outside the MIDI note range \(MIDINote.range)."
        case .padOutOfRange(let pad):
            return padOutOfRangeText(pad)
        }
    }
}
