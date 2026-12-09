# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

**Note (steward 2026-12-08, third run) — queue depth is 1 behind the in-flight entries; plan the next pure-logic candidate now.**
Both Planned entries (PadSession record-gesture and endpoint-lifecycle integrations) are claimed
by feature roles and touch the same file (`PadSession.swift`), so no feature can claim behind them;
BUGS.md ## Open is empty. The plan role should add the next milestone plan rather than let the
queue idle once these merge: the M1 AudioEngine shell (PLAN.md §11 — 16 preloaded voices, note →
trigger, velocity → gain) is the natural pure-logic candidate. `VoicePool` (trigger/setOverride),
`KitAssignment`, `SynthKit.render` and `PadMapper.gain(for:)` all exist as pure Foundation and are
the symbols it can cite; the AVAudioEngine wiring itself is app-layer. M0's real-SMC-PAD logging
step still needs the user's device — if hardware access is unconfirmed, that is a QUESTIONS.md
entry (director's lane), not a plan.

### Count endpoint qualification from pad-range notes only (planned 2026-12-09 by the plan role)

**Needs review 2026-12-09 by feature: plan defect — Approach step 2 and acceptance criterion 2 specify opposite rules for mixed pad-plus-junk connections, and either resolution breaks a guarantee and a test the entry does not cover.** (1) Step 2: "A connection with junk mixed into an otherwise valid set (pad notes plus out-of-range notes) is disqualified"; criterion 2: "a connection holding 1...16 plus note 200 → it still qualifies". No rule can satisfy both. (2) PadSessionTests.`testEndpointCrossingQualificationAfterMappingEvictsOldSelection` (Tests/DrumPadCoreTests/PadSessionTests.swift, ~line 244) has endpoint B accumulate 16 distinct notes (64...79) alongside A's 1...16: under any pad-range rule the range anchors at 1...16, B falls entirely outside it and is excluded, so B's note-70 strike — expected non-nil at pad 5 — returns nil at the `mappedNotes` gate, and the docs/invariants.md guarantee "when both endpoints hold ≥16 distinct notes, PortSelector keeps both" (~line 123) is overturned. Neither PadSessionTests.swift nor the eviction/keeps-both invariant is in the entry's files-touched list or anticipated by its criteria; the plan needs to pick the mixed-set rule and decide the eviction-test/invariants fate before this can be built.

**Goal.** PLAN.md §7: "with multiple enumerated ports, prefer the port that emits
pad notes, else merge all" — a port "emits pad notes" only when its notes fall in the
detected pad range. Today `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift)
qualifies a connection on its raw distinct-note count
(`Set($0.notes).count >= PadMapper.padCount`), so noise notes qualify junk endpoints:
each 0–127 guard is per-note, not per-port, and the sibling in-flight plan ("Ignore MIDI
notes outside 0–127 wherever they enter the core") closes only that one source. Any
future junk source — a function-button note the controller re-labels into range, a
duplicate endpoint — still qualifies, and `handle` merges the junk endpoint's gate
notes with the pad endpoint's (merged fallback), reintroducing the wrong-route the
qualification exists to prevent. With the planned per-note guard merged, all observed
notes are 0–127, so the existing count qualifies everything and this plan's range rule
becomes the only active filter — the observable behavior change is at the port level.

**Approach.** Replace the raw count in `PortSelector.select` with a pad-range count:

1. New pure helper in PortSelection.swift: `static func padNoteRange(
   from connections: [MIDIConnection]) -> Range<Int>?` — pick the lowest note of
   each connection whose note set holds at least `PadMapper.padCount` (16) distinct
   notes; the range is that lowest note through lowest + 15, or nil when no connection
   holds 16 notes. It answers the spec's first clause (the single-controller case
   determines the range; no connection, no range).
2. Qualification becomes: a connection qualifies iff **every** one of its notes lies
   in that range. A connection with junk mixed into an otherwise valid set (pad notes
   plus out-of-range notes) is disqualified — it is not a pad port — and if nothing
   qualifies the merged fallback returns all connections unchanged (today's contract).
3. `PortSelector` stays the only place the rule lives; `handle` and the store keep
   passing full note sets. Doc comment: state "prefer the port that emits pad notes"
   as the range rule and that mixed pad-plus-junk sets do not qualify.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PortSelection.swift`,
`Tests/DrumPadCoreTests/PortSelectionTests.swift`, `docs/invariants.md` (extend the
multi-port-selection guarantee with the pad-range rule; the spec names §7 filtering).

**Acceptance criteria.** Given connections built from `MIDIEndpointInfo` with note
sets (a fresh `PortSelector` call each time):

1. Single controller 1...16 → `select` returns it. Two controllers on the two
   documented presets — one holding 1...16 and one holding 101...116 — with the
   1...16 connection first-seen: the derived range anchors at 1 (1–16), the
   101...116 set lies outside it, and the selection is {1...16} only — the
   pad-only port wins, which is §7's "prefer the port that emits pad notes".
2. Junk mixed into one set: a connection holding 1...16 plus note 200 → it still
   qualifies (the range anchors at its 16-note minimum, 1–16, and the gate is built
   from mapped notes, so the junk never routes); a connection of pure junk
   (e.g. notes 100...115, all outside 1–16) → excluded from the selection.
3. No connection holds 16 distinct notes → merged fallback: `select` returns all
   connections (existing fallback tests keep passing).
4. Two controllers whose note sets both fit one derived range qualify both; the
   existing `PortSelectionTests` cases whose note sets stay within their derived
   ranges keep passing unchanged (the change is invisible to in-range-only inputs).

### Add the DrumPadApp executable target: app entry, session-backed AppState, and a status + flash view (planned 2026-12-09 by the plan role — part 1/5 of the app-target series)

**Goal.** The user answered the QUESTIONS.md app-target fork on 2026-12-09 with
Option 1 — "build an iPadOS app target here" — starting PLAN.md §11's app
milestones inside this repo. This part stands the target up with the thinnest
playable scaffold: a SwiftUI app that owns a `PadSession` built on
`KitAssignment.defaultKit`, exposes its mapping/flash/connection state, and
renders a status line plus a 4×4 grid of pads that light when struck. Hardware
(CoreMIDI), sound (AVAudioEngine), grid polish, and recording are sibling parts
planned in later runs (each `requires part 1/5 landed`); this part must keep
`swift build`/`swift test` green on the host and make the app-state logic
unit-testable.

**Approach.**

1. `Package.swift`: add `.iOS(.v17)` next to `.macOS(.v13)`; add executable
   target `DrumPadApp` (path `Sources/DrumPadApp`, dependency `DrumPadCore`)
   and test target `DrumPadAppTests` (dependency `DrumPadApp`). A test target
   may depend on an executable target with this toolchain — verified in a
   scratch package: `swift test` compiled and ran the dependent tests.
2. Make the app-facing DrumPadCore surface `public` — visibility-only, no
   behavior change; everything else stays internal: `KitSound`; `KitAssignment`
   (with `defaultKit` and `mapping`); `PadEvent` and `MIDIEndpointInfo` (each
   gains an explicit `public init` — a public struct's memberwise init is
   internal, and the app constructs both); `PadSessionOutcome` (public fields);
   `ConnectionStatus`; and on `PadSession`: `init(sampleRate:kitAssignment:now:savedBindings:)`,
   `handle(_:from:)`, `endpointAppeared(_:)`, `connectionStatus`, `isMapped`,
   `flashingPads`, `isFlashing(pad:)`, `advance(now:)`.
3. `Sources/DrumPadApp/DrumPadApp.swift`: `@main struct DrumPadApp: App` whose
   `WindowGroup` hosts `RootView`; it builds an `AppState` (48_000 Hz,
   `KitAssignment.defaultKit.mapping`, wall-clock closure) through a throwing
   factory and, on failure, shows a plain text error view instead of trapping
   at launch.
4. `Sources/DrumPadApp/AppState.swift`: `@MainActor final class AppState:
   ObservableObject` owning the `PadSession`; `@Published` mirrors of `isMapped`,
   `flashingPads`, `connectionStatus`; the clock is an injectable
   `now: @escaping () -> Double` (default wall-clock) so tests control flash
   expiry. Two seams: `feed(note: Int, velocity: Int) -> PadSessionOutcome?`
   builds `MIDIEndpointInfo(id: "simulated", name: "Simulated SMC-PAD",
   isSource: true)`, calls `session.endpointAppeared(_:)` then
   `session.handle(_:from:)`; `tickFlashExpiry()` calls
   `session.advance(now:)`.
5. `Sources/DrumPadApp/RootView.swift`: status text (connected/disconnected
   from `connectionStatus`; "Ready" vs "Listening for pads…" from `isMapped`)
   and a 4×4 `LazyVGrid` of 16 rounded pads in reading order (pad index 0–15,
   row-major), each highlighted while `flashingPads` contains it. No haptics,
   per-sound colors, master volume, or grown-ups sheet — siblings own those.

**Files touched.** `Package.swift`; new `Sources/DrumPadApp/DrumPadApp.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`; visibility-only edits to
`Sources/DrumPadCore/PadSession.swift` (`PadSession`, `PadSessionOutcome`),
`KitAssignment.swift`, `KitSound.swift`, `PadMapper.swift` (`PadEvent`),
`MIDIService.swift` (`MIDIEndpointInfo`), `ConnectionTracker.swift`
(`ConnectionStatus`); `docs/invariants.md` (new "AppState (app-target state
bridge)" section pinning the feed → map → flash guarantees).

**Acceptance criteria.**

1. `swift build` succeeds and produces the `DrumPadApp` executable, and
   `swift test` passes with the new `DrumPadAppTests` and every existing
   `DrumPadCoreTests` unchanged (the visibility edits alter no behavior).
2. Given a fresh `AppState` with a controllable clock and no feeds, its
   published state reports `.disconnected` and not-mapped.
3. Feeding 16 distinct notes (1…16 at velocity 100) through
   `feed(note:velocity:)` returns nil for every discovery feed, ends with
   `isMapped` true and `connectionStatus` `.connected`; a following strike of
   an already-mapped note (note 1) returns an outcome with `pad == 0`.
4. After mapping, `feed(note: 5, velocity: 100)` returns an outcome with
   `pad == 4` (ascending sort: note 5 is the fifth distinct note) and pad 4
   appears in `flashingPads`; after `tickFlashExpiry()` past
   `GridSessionState.defaultFlashDurationSeconds` (0.2 s) pad 4 is no longer
   flashing.
5. Constructing the app state with an out-of-range sample rate (e.g. 0 —
   outside `VoicePool.minSampleRate`…`maxSampleRate`) surfaces an error to the
   caller instead of trapping: a test pins that the throwing initializer throws
   and the entry point's error-view path is the fallback.

## Done
