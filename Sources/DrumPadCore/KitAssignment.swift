// KitAssignment.swift — Pad→sound mapping with default layout and validation.

// MARK: - KitAssignmentError

/// Validation errors for a kit assignment.
enum KitAssignmentError: Error {
    case padOutOfRange(Int)
    case incomplete(count: Int)
}

// MARK: - KitAssignment

/// A complete pad-to-sound mapping for all 16 pads (0–15).
///
/// A valid assignment covers every pad exactly once. The default layout
/// assigns `KitSound.allCases` in declaration order (pad 0 = kick … pad 15 = animalBlip).
public struct KitAssignment: Sendable {
    /// The pad→sound mapping. Keys are 0–15; values are kit sounds.
    public let mapping: [Int: KitSound]
    /// The kit's display name — shown in the app's top bar and in the
    /// grown-ups sheet's About section. Does not affect validation.
    public let name: String

    /// The default 16-sound layout from PLAN.md §9.
    ///
    /// Pads 0–15 get `KitSound.allCases` in declaration order:
    /// kick, snare, closedHat, openHat, clap, tomLow, tomHigh, rim,
    /// xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip.
    ///
    /// Built once, lazily, on first access (Swift's `static let` guarantee):
    /// repeated reads reuse the same assignment instead of rebuilding the
    /// 16-entry dictionary each time.
    public static let defaultKit: KitAssignment = {
        let cases = KitSound.allCases
        var mapping = [Int: KitSound]()
        for (index, sound) in cases.enumerated() {
            mapping[index] = sound
        }
        return KitAssignment(mapping)!
    }()

    /// Creates a validated assignment from a pad→sound mapping, with a display name.
    ///
    /// Returns `nil` when the mapping is invalid (missing pads, out-of-range
    /// keys) — the name is never a reason for failure. Callers that pass only
    /// a mapping keep compiling via the defaulted name.
    public init?(_ mapping: [Int: KitSound], name: String = "DrumPad Kit") {
        guard Self.validationError(for: mapping) == nil else { return nil }
        self.mapping = mapping
        self.name = name
    }

    /// Creates a validated assignment from a pad→sound mapping, throwing on failure.
    ///
    /// Throws `.padOutOfRange(Int)` when a key is outside 0–15.
    /// Throws `.incomplete(count: Int)` when the mapping has fewer than 16 entries.
    ///
    /// Note: out-of-range check runs even when the mapping has 16 entries,
    /// so a full mapping with one bad key still throws `.padOutOfRange`.
    init(validating mapping: [Int: KitSound], name: String = "DrumPad Kit") throws {
        if let error = Self.validationError(for: mapping) {
            throw error
        }
        self.mapping = mapping
        self.name = name
    }

    /// The single-source validation both initializers share: reports the first
    /// out-of-range key (if any), then a missing-pad count (if any), else nil.
    /// "Complete" means one entry per pad in `PadLayout.padRange` — the same
    /// single definition the range guard uses, so the two cannot drift.
    /// Key order of the dictionary is arbitrary, so "first bad key" means the
    /// first one this iteration reaches — the same as before the factoring.
    private static func validationError(
        for mapping: [Int: KitSound]
    ) -> KitAssignmentError? {
        for key in mapping.keys {
            if !PadLayout.isValid(key) {
                return .padOutOfRange(key)
            }
        }
        if mapping.count != PadLayout.padRange.count {
            return .incomplete(count: mapping.count)
        }
        return nil
    }

    /// Returns the sound assigned to the given pad.
    ///
    /// Returns `nil` if the pad index is outside 0–15. A valid assignment
    /// covers all 16 pads, so this only returns `nil` for defensive checks.
    func sound(forPad index: Int) -> KitSound? {
        guard PadLayout.isValid(index) else {
            return nil
        }
        return mapping[index]
    }

    /// Returns a new assignment with the given entries applied on top of this one.
    ///
    /// The receiver is untouched. Returns `nil` if the result would be invalid
    /// (e.g., out-of-range keys). This models a kit selector or CC0 pack override.
    func remapped(_ overrides: [Int: KitSound]) -> KitAssignment? {
        var newMapping = mapping
        for (key, value) in overrides {
            newMapping[key] = value
        }
        return KitAssignment(newMapping)
    }
}
