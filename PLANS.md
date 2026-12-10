# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Haptic feedback timing test: trigger fires on mapped strikes only (planned 2026-12-09 by the plan role)
**Needs review 2026-12-09 by feature: plan defect — deliverable already on main.** Commit ee8e8fd ("Add trigger feedback: haptics seam on mapped strikes + animated pad press") landed every acceptance criterion: `AppStateTests.swift` holds `HapticsSpy` plus `testMappedStrikeThroughFeedFiresHapticsOnce` (mapped feed fires trigger exactly once; default kit has no recording override, so criterion 3's no-override strike also covered), `testUnmappedNoteAndNoteOffFireNoHaptics` (criterion 2), plus `testMidiDataFiresHapticsOnlyForMappedStrikes` and `testDefaultHapticsKeepsExistingBehaviorUnchanged`; `docs/invariants.md`'s "Haptics seam" bullet already names all four pinning tests (criterion 4). The named file `Tests/DrumPadAppTests/PadHapticsTimingTests.swift` does not exist because the tests went into the existing `AppStateTests.swift`. Nothing to build — retire or rework.

**Goal.** `Sources/DrumPadApp/PadHaptics.swift` defines the haptics seam
(`PadHaptics` protocol, `SilentHaptics` default). The app triggers haptics on
mapped strikes, but there's no test pinning *when* `trigger()` fires — only the
seam's existence is tested (implicitly through `AppState` tests). A test should
pin the guarantee: haptics fire on a mapped pad strike (with audio), and do not
fire on an unmapped strike (no audio, no haptic). This prevents regressions
where haptics might fire on every MIDI event or never fire at all.

**Approach.** Add a test in `Tests/DrumPadAppTests/AppStateTests.swift` (or a
new `PadHapticsTimingTests.swift` if the existing file is too large) that:

1. Constructs an `AppState` with a fake `PadHaptics` that records `trigger()`
   calls.
2. Feeds a mapped MIDI event (a note that maps to a pad) and asserts
   `trigger()` was called once.
3. Feeds an unmapped MIDI event (a note outside the mapped range) and asserts
   `trigger()` was not called.

The test uses the existing test infrastructure (`AppState` test support, fake
seams) and follows the pattern of other `AppState` behavior tests.

**Files touched.** `Tests/DrumPadAppTests/AppStateTests.swift` or
`Tests/DrumPadAppTests/PadHapticsTimingTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**
1. A mapped strike (note maps to pad 5, for example) calls `trigger()` exactly
   once; the fake haptics seam records the call.
2. An unmapped strike (note outside the mapped range) does not call `trigger()`.
3. A strike on a pad with no audio override (no recording) still triggers
   haptics — haptics are tied to the strike, not to the audio source.
4. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section (or add a new "Haptics" section) with a line pinning "haptics fire
   on mapped strikes only" and naming the pinning test.
5. `swift build` and `swift test` pass with the new tests green.

## Done
