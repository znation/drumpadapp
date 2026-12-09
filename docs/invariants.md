# Invariants

Pinned guarantees per subsystem, with the tests that hold each one. Update this file in the same
commit when a merge changes a guarantee.

## RecordingSession (record-gesture state machine)

- The session only ever holds pad indices 0–15. `padDown` ignores (returns `nil` for) any press
  outside 0–15 without changing state — no candidate starts, and an ongoing recording is not
  stopped — matching `VoicePool`'s pad-range contract (`VoicePoolError.padOutOfRange`).
  Pinned by: `testPadDownWithOutOfRangePadIsIgnored`, `testPadDownWithNegativePadIsIgnored`,
  `testInvalidPadDuringRecordingDoesNotStopIt` (Tests/DrumPadCoreTests/RecordingSessionTests.swift).

## PadMapper (note → pad mapping)

- A manual binding only ever holds a MIDI note (0–127) and a pad index 0–15. `remap(note:toPad:)`
  throws `RemapError.noteOutOfRange` / `RemapError.padOutOfRange` for anything outside those ranges,
  leaving existing bindings untouched. The note guard is what keeps a manual binding loadable:
  `RemapPersistence.decodeBindingData` rejects any persisted binding whose note is outside 0–127,
  so an accepted out-of-range note would make the whole saved mapping unloadable on relaunch.
  Pinned by: `testRemapThrowsForNoteOutsideMIDIRange`, `testRemapThrowsForOutOfRangePad`,
  `testRemapAcceptsMIDIRangeEndpoints`, `testRejectedRemapLeavesExistingBindingInPlace`
  (Tests/DrumPadCoreTests/PadMapperTests.swift).
