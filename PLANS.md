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

### Top-bar status read-out: testable status text and connection-dot label, wording pinned (planned 2026-12-09 by the plan role)

**Goal.** The main screen's top bar is the only place a player sees whether the
controller is connected and whether the pads are mapped: a status dot plus a
combined line like "Connected — Ready" / "Disconnected — Listening for pads…",
and an accessibility label on the dot ("Controller connected" /
"Controller disconnected"). Both strings live as private computed properties on
the `RootView` view body (`statusText`, and the inline ternary feeding
`.accessibilityLabel` on the `Circle`), so no host-side test can reach them and
the wording is unpinned — unlike every other read-out in the app, which is a
static pure formatter with a wording test (`GrownUpsSheet.activityRow`,
`GrownUpsSheet.recordedPadsRow`, pinned in
`Tests/DrumPadAppTests/AppStateRecordTests.swift`). A regression that swaps
"Ready"/"Listening for pads…" or drops the dot's accessibility label would ship
silently; VoiceOver users lose the connection announcement entirely.

**Approach.** Follow the `GrownUpsSheet` static-formatter precedent — no new
file, no behavior change, view logic moves out of the view body into
pure statics on `RootView` that tests can call:

1. `Sources/DrumPadApp/RootView.swift` — add two static formatters:
   - `static func statusText(connection: ConnectionStatus, isMapped: Bool) -> String`
     returning the existing combination, built from the same two switches
     ("Connected"/"Disconnected" and "Ready"/"Listening for pads…") joined with
     the existing " — " separator. Replace the private `statusText` computed
     property's body with a call passing `appState.connectionStatus` and
     `appState.isMapped` (or delete the property and call the static inline at
     its one `Text(statusText)` use site).
   - `static func connectionDotLabel(connection: ConnectionStatus) -> String`
     returning "Controller connected" for `.connected` and "Controller
     disconnected" for `.disconnected` — an exhaustive switch, no ternary.
     Replace the inline `.accessibilityLabel(...)` ternary on the dot's
     `Circle` with a call to it.
   `ConnectionStatus` is already imported by `RootView.swift` (the existing
   `connectionDotColor` switch uses it), so no import changes.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift` (new) — pin the exact
   wording of both formatters across all four `(connection, isMapped)`
   combinations and both dot labels, constructing `ConnectionStatus` values
   directly (the enum cases are public; no AppState construction needed).
3. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section: state that the top-bar status line and the dot's accessibility
   label are pure static formatters (`RootView.statusText(connection:isMapped:)`,
   `RootView.connectionDotLabel(connection:)`) and name
   `RootViewStatusTests.swift` as the pinning test.

No change to `ConnectionStatus`, `AppState`, the dot's color, the grid, or any
gesture — this is a pure extraction plus wording tests.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/RootViewStatusTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.statusText(connection: .connected, isMapped: true)` returns
   "Connected — Ready"; `( .connected, false )` returns "Connected —
   Listening for pads…"; `( .disconnected, true )` returns "Disconnected —
   Ready"; `( .disconnected, false )` returns "Disconnected — Listening for
   pads…" (em-dash separator with single spaces on each side, exactly as the
   current property produces).
2. `RootView.connectionDotLabel(connection: .connected)` returns "Controller
   connected"; `.disconnected` returns "Controller disconnected".
3. The top bar renders unchanged: the dot's `.accessibilityLabel` and the
   status `Text` now read through the two statics, and `swift build` succeeds
   with the existing view body otherwise identical (no color, layout, or
   gesture edits).
4. `swift test` passes with `RootViewStatusTests.swift` green and every
   existing test unchanged.

## Done
