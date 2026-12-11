// RemapPersistence.swift — Remap binding persistence (JSON encode/decode for
// UserDefaults).
//
// Grid layout lives in `PadLayout.swift`; the flash state lives in
// `GridSessionState.swift`.

import Foundation

// MARK: - RemapPersistence

/// Encodes and decodes remap bindings (note→pad dictionary) for UserDefaults storage.
enum RemapPersistence {
    /// JSON-encodes a note→pad dictionary.
    static func encode(bindings: [Int: Int]) throws -> Data {
        try JSONEncoder().encode(bindings)
    }

    /// Decodes a note→pad dictionary from JSON data. Returns nil for malformed data.
    static func decode(_ data: Data) -> [Int: Int]? {
        try? JSONDecoder().decode([Int: Int].self, from: data)
    }

    /// Decodes persisted bindings and validates them: note numbers must be in
    /// 0–127 (the MIDI note range) and pad indices in 0–15.
    ///
    /// Throws `nil`-returning decode failures as a thrown error (so the caller
    /// can tell "no persisted bindings yet" from "persisted bindings are corrupt");
    /// throws `PadGridError.invalidBindings` when the decoded values are
    /// garbage. `JSONDecoder`'s `[Int: Int]` otherwise accepts any JSON
    /// object — including objects whose values exceed the pad count or whose
    /// keys are negative — and that garbage would silently masquerade as the
    /// user's remaps on relaunch.
    static func decodeBindingData(_ data: Data) throws -> [Int: Int] {
        let decoded = try JSONDecoder().decode([Int: Int].self, from: data)
        for (note, pad) in decoded {
            guard MIDINote.isValid(note) else {
                throw PadGridError.invalidBindings("note \(note) outside \(MIDINote.range)")
            }
            guard PadLayout.isValid(pad) else {
                throw PadGridError.invalidBindings("pad \(pad) outside \(padRangeText)")
            }
        }
        return decoded
    }
}
