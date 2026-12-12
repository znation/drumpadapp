// VoicePool.swift — 16-voice playback pool with kit sounds and session overrides.

import Foundation

// MARK: - PadVoice

/// One pad's current sound: the pad index and the mono buffer to play.
struct PadVoice {
    let pad: Int
    let buffer: [Float]
}

// MARK: - Trigger

/// The pool's output decision: which pad to play and at what gain.
struct Trigger {
    let pad: Int
    let gain: Double
}

// MARK: - VoicePoolError

/// Errors thrown by `VoicePool` operations.
enum VoicePoolError: Error, Equatable {
    /// A pad index was supplied that lies outside the valid range 0–15.
    case padOutOfRange(Int)
    /// The supplied buffer contained no samples.
    case emptyBuffer
    /// The supplied buffer contained a sample that is not finite (NaN or an
    /// infinity) at the given index. Such a buffer — e.g. corrupt mic capture
    /// data — must be rejected: peak-normalization cannot clean it (Swift's
    /// `max` ignores NaN, so an all-NaN buffer reads as "peak 0" and would be
    /// stored as-is, and finite samples scaled by a NaN-aware peak would still
    /// leave NaN samples behind), leaving the pad playing garbage while
    /// reporting `voiceIsOverride == true`.
    case nonFiniteSample(index: Int)
    /// The supplied buffer is longer than the maximum allowed at the pool's
    /// sample rate (`samples` actual, `cap` allowed).
    case bufferTooLong(samples: Int, cap: Int)
    /// The supplied buffer is near-silent: its peak lies below
    /// `VoicePool.quietPeakThreshold` (including an all-zero buffer). A
    /// recording that captured only room tone must be rejected, not
    /// normalized — full-scale normalization would amplify its noise floor
    /// into a loud hiss that replaces the pad's sound.
    case quietRecording(peak: Double)
    /// The supplied sample rate is not finite or lies outside
    /// `minSampleRate`…`maxSampleRate`.
    case sampleRateOutOfRange(Double)
}

// MARK: - VoicePool

/// A 16-pad voice pool that preloads kit sounds and resolves events to triggers.
///
/// Initialized with a sample rate and a kit assignment (pad index → KitSound).
/// Preloads all assigned voices at init by calling `SynthKit.render` once per sound.
/// Supports session-only per-pad sound overrides (memory-only; a fresh pool never
/// sees them).
public final class VoicePool {
    /// Peak level below which a recording is rejected as near-silent
    /// (≈ −40 dBFS): room tone on an iPad mic sits well below it, while a
    /// child's voice or a strike sound at toy distance peaks far above it.
    public static let quietPeakThreshold: Double = 0.01

    /// Maximum override buffer length: the 8-second recording product limit
    /// at the pool's sample rate. Derived from `RecordingSession.autoCapSeconds`
    /// — the single definition of that limit (PLAN.md §8) — so the gesture's
    /// auto-cap and the buffer cap can never drift apart: an auto-cap above
    /// this cap would let the app backend silently truncate the tail of a
    /// recording the gesture still counted as full-length. Public so the app
    /// target's recording backend can truncate captures to the cap the pool
    /// accepts (recording plan part 2/2).
    public static let maxDurationSeconds: Double = RecordingSession.autoCapSeconds

    /// Accepted sample-rate range, in Hz. The init guards against rates
    /// outside it: a NaN or infinite rate would make
    /// `Int(maxDurationSeconds * rate)` trap and every render-loop length
    /// computation poison into `Int.min` or an absurd allocation.
    static let minSampleRate: Double = 1.0
    static let maxSampleRate: Double = 216_000.0

    let sampleRate: Double
    private let kitAssignment: [Int: KitSound]

    /// Preloaded kit-default buffers, keyed by pad index.
    private var kitBuffers: [Int: [Float]] = [:]

    /// Session-only overrides, keyed by pad index.
    private var overrides: [Int: [Float]] = [:]

    /// The maximum buffer length in samples (8 s at the pool's sample rate).
    private let bufferCap: Int

    /// Creates a voice pool at the given sample rate with the given kit assignment.
    ///
    /// Throws `VoicePoolError.sampleRateOutOfRange` when `sampleRate` is not
    /// finite and within `minSampleRate`…`maxSampleRate` — a non-finite rate
    /// would trap the `Int(...)` conversions in the init and render loops.
    /// On iPadOS the only producer is AVAudioEngine's sample rate, which is
    /// always finite and in range, so the throw is defensive.
    ///
    /// Throws `VoicePoolError.padOutOfRange` when any key in `kitAssignment`
    /// lies outside 0–15. Such a key can never match a pad query, so
    /// silently skipping it would build a half-populated pool whose bad pad
    /// is permanently voiceless — a silent missing sound. Failing at init
    /// surfaces the broken assignment at its source instead.
    ///
    /// - Parameters:
    ///   - sampleRate: The sample rate in Hz (e.g. 48000).
    ///   - kitAssignment: A dictionary mapping pad indices (0–15) to KitSound values.
    ///     Pads not present in the dictionary have no kit default.
    init(sampleRate: Double, kitAssignment: [Int: KitSound]) throws {
        guard sampleRate.isFinite && sampleRate >= Self.minSampleRate && sampleRate <= Self.maxSampleRate else {
            throw VoicePoolError.sampleRateOutOfRange(sampleRate)
        }
        self.sampleRate = sampleRate
        self.kitAssignment = kitAssignment
        self.bufferCap = Int(Self.maxDurationSeconds * sampleRate)

        // Reject an out-of-range pad key before rendering anything, so the
        // pool never exists half-built with a permanently silent pad.
        for pad in kitAssignment.keys {
            guard PadLayout.isValid(pad) else {
                throw VoicePoolError.padOutOfRange(pad)
            }
        }

        // Preload all assigned voices.
        for (pad, sound) in kitAssignment {
            kitBuffers[pad] = try SynthKit.render(sound, sampleRate: sampleRate)
        }
    }

    /// Returns the pad's current voice: its session override if one is set,
    /// else the kit default. Returns `nil` for an index outside 0–15 or a pad
    /// with no kit assignment and no override.
    func voice(forPad index: Int) -> PadVoice? {
        guard PadLayout.isValid(index) else { return nil }
        let buffer = overrides[index] ?? kitBuffers[index]
        guard let buffer = buffer else { return nil }
        return PadVoice(pad: index, buffer: buffer)
    }

    /// Replaces the pad's sound for the session. The buffer is peak-normalized
    /// to 1.0. Throws `VoicePoolError` for an out-of-range pad, an empty buffer,
    /// a buffer longer than 8 seconds at the pool's sample rate, or any
    /// non-finite sample (`.nonFiniteSample(index:)` naming the first one),
    /// or a buffer whose peak is below `quietPeakThreshold` — a near-silent
    /// capture, rejected so its noise floor cannot be normalized into a loud
    /// hiss that replaces the pad's sound.
    ///
    /// The non-finite guard is what keeps a corrupt recording (e.g. mic capture
    /// returning NaN) from being normalized into garbage: Swift's `max` ignores
    /// NaN, so an all-NaN buffer reads as "peak 0" and would otherwise slip
    /// through to the quiet guard, and a mixed buffer's NaN samples would
    /// survive scaling by any finite peak — the pad would play noise while
    /// reporting `voiceIsOverride == true`. Peaks below the quiet threshold
    /// (including peak 0, an all-zero buffer) are rejected next. A rejected
    /// buffer leaves the pad's previous voice untouched.
    ///
    /// The override is memory-only: a fresh `VoicePool` never sees it.
    func setOverride(_ buffer: [Float], forPad index: Int) throws {
        guard PadLayout.isValid(index) else {
            throw VoicePoolError.padOutOfRange(index)
        }
        guard !buffer.isEmpty else {
            throw VoicePoolError.emptyBuffer
        }
        guard buffer.count <= bufferCap else {
            throw VoicePoolError.bufferTooLong(samples: buffer.count, cap: bufferCap)
        }
        // Reject non-finite samples before any normalization math: NaN and
        // ±inf cannot be scaled into a playable signal, and peak-normalization
        // would silently pass them through (see the doc comment).
        for (sampleIndex, sample) in buffer.enumerated() {
            guard sample.isFinite else {
                throw VoicePoolError.nonFiniteSample(index: sampleIndex)
            }
        }

        // Peak-normalize: find the maximum absolute sample, then scale.
        // Single pass: reduce with max avoids materializing a full copy of
        // the buffer (up to 8 s of Floats, ~1.5 MB at 48 kHz) just to take
        // its max.
        let peak = buffer.reduce(0.0) { max($0, abs($1)) }
        // Compare in the Float domain: a buffer whose peak is the Float
        // literal 0.01 is AT the threshold and must be accepted — the
        // boundary is `<`, not `<=`. (Comparing Double(peak) against the
        // Double threshold would reject Float(0.01), whose exact value is
        // 0.00999999977… — below the Double 0.01.)
        guard peak >= Float(VoicePool.quietPeakThreshold) else {
            // Near-silent capture (or all zeros): reject rather than amplify
            // the noise floor to full scale — the pad keeps its current sound
            // and the app layer reports the lost recording. Subsumes the old
            // store-as-is branch for all-zero buffers (peak 0 < threshold).
            throw VoicePoolError.quietRecording(peak: Double(peak))
        }

        // Scale in the Double domain: `Float(1.0 / peak)` would overflow to
        // .infinity for denormal peaks (below ~Float.leastNormalMagnitude),
        // turning every sample into ±inf or NaN (0 * inf) — the quiet guard
        // above now rejects such peaks first, but the Double-domain scaling
        // stays correct for every accepted buffer regardless.
        let scale = 1.0 / Double(peak)
        let normalized = buffer.map { Float(Double($0) * scale) }
        overrides[index] = normalized
    }

    /// Restores every pad to its kit default (models relaunch).
    func clearOverrides() {
        overrides.removeAll()
    }

    /// Whether the given pad has a session override set.
    /// Returns false for indices outside 0–15.
    func hasOverride(pad index: Int) -> Bool {
        guard PadLayout.isValid(index) else { return false }
        return overrides[index] != nil
    }

    /// Resolves a `PadEvent` to a `Trigger` using the given mapper.
    ///
    /// Returns `nil` when the mapper returns no pad (unmapped note or velocity-0
    /// release); otherwise returns `Trigger(pad: <pad>, gain: mapper.gain(for: event.velocity))`.
    func trigger(_ event: PadEvent, using mapper: PadMapper) -> Trigger? {
        guard let pad = mapper.note(event) else { return nil }
        let gain = mapper.gain(for: event.velocity)
        return Trigger(pad: pad, gain: gain)
    }
}
