// SplitMix64.swift — Deterministic 64-bit PRNG for reproducible renders.

// MARK: - Seeded PRNG (SplitMix64-style)

/// A deterministic 64-bit PRNG for reproducible noise-based renders.
struct SplitMix64 {
    private var state: UInt64

    /// Seeds the generator; the same `seed` always yields the same stream.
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
