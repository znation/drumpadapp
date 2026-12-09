# Invariants

Pinned guarantees per subsystem, with the tests that hold each one. Update this file in the same
commit when a merge changes a guarantee.

## RecordingSession (record-gesture state machine)

- The session only ever holds pad indices 0–15. `padDown` ignores (returns `nil` for) any press
  outside 0–15 without changing state — no candidate starts, and an ongoing recording is not
  stopped — matching `VoicePool`'s pad-range contract (`VoicePoolError.padOutOfRange`).
  Pinned by: `testPadDownWithOutOfRangePadIsIgnored`, `testPadDownWithNegativePadIsIgnored`,
  `testInvalidPadDuringRecordingDoesNotStopIt` (Tests/DrumPadCoreTests/RecordingSessionTests.swift).
