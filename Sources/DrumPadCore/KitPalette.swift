// KitPalette.swift — Deterministic per-sound hue for the pad grid: the pure
// math behind "one color per sound" (PLAN.md §10).

/// Maps each `KitSound` to a stable color on the pad grid.
///
/// Hue comes from the sound's index in `KitSound.allCases`, evenly spread
/// across `0..<1` (16 sounds → step of 1/16), so every sound gets a
/// maximally separated hue and the mapping never changes between launches.
/// Saturation and brightness are fixed constants the app uses so the grid
/// reads as one family of colors.
public enum KitPalette {
    /// Evenly spread saturation shared by every pad color.
    public static let saturation: Double = 0.75

    /// Evenly spread brightness shared by every pad color.
    public static let brightness: Double = 0.9

    /// The sound's hue in `0..<1`, derived from its position in
    /// `KitSound.allCases`: successive cases advance by `1/allCases.count`
    /// (the last case wraps modulo 1). Deterministic and stable — calling
    /// twice with the same sound returns the same value.
    public static func hue(for sound: KitSound) -> Double {
        let cases = KitSound.allCases
        guard let index = cases.firstIndex(of: sound) else { return 0 }
        return Double(index) / Double(cases.count)
    }
}
