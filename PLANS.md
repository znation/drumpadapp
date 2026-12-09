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

**Reworked 2026-12-09 by the plan role after the feature role's plan-defect note: the mixed-set rule is now the in-range count (Approach step 2), and the eviction-test/invariants fate is decided in the entry below.**

**Goal.** PLAN.md §7: "with multiple enumerated ports, prefer the port that emits
pad notes, else merge all" — a port "emits pad notes" only when its notes fall in the
detected pad range. Today `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift)
qualifies a connection on its raw distinct-note count
(`Set($0.notes).count >= PadMapper.padCount`), so noise notes qualify junk endpoints:
each 0–127 guard is per-note, not per-port, and the sibling plan ("Ignore MIDI
notes outside 0–127 wherever they enter the core") closes only that one source. Any
future junk source — a function-button note the controller re-labels into range, a
duplicate endpoint — still qualifies, and `handle` merges the junk endpoint's gate
notes with the pad endpoint's (merged fallback), reintroducing the wrong-route the
qualification exists to prevent. With the per-note 0–127 guard merged (2026-12-09),
out-of-range notes never enter a connection's note set, so the existing count qualifies
everything and this plan's range rule becomes the only active filter — the observable
behavior change is at the port level.

**Approach.** Replace the raw count in `PortSelector.select` with a pad-range count:

1. New pure helper in PortSelection.swift: `static func padNoteRange(
   from connections: [MIDIConnection]) -> Range<Int>?` — the first connection, in
   first-seen order, whose note set holds at least `PadMapper.padCount` (16) distinct
   notes anchors the range: its lowest note through lowest + 15, or nil when no
   connection holds 16 distinct notes. It answers the spec's first clause (the
   single-controller case determines the range; no connection, no range).
2. Qualification becomes: a connection qualifies iff its note set holds at least
   `PadMapper.padCount` (16) distinct notes **inside the derived range**. Junk notes
   mixed into an otherwise valid set do not disqualify the connection — a controller
   emitting pad notes plus an occasional extra note inside 0–127 (e.g. note 17 beside
   1…16) is still the pad port — while a connection whose notes all lie outside the
   range never qualifies. If nothing qualifies the merged fallback returns all
   connections unchanged (today's contract). This is the mixed-set rule the defect
   note asked the plan to pick: the in-range count, not an all-notes-in-range test.
3. `PortSelector` stays the only place the rule lives; `handle` (step-2 gate) and
   `feedMapperUntilMapped` keep calling `select` and passing full note sets. Doc
   comment: state "prefer the port that emits pad notes" as the range rule — a port
   qualifies on ≥16 distinct notes inside the derived range — and that mixed
   pad-plus-extra sets still qualify.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Eviction-test and invariant fate (defect 2).**
`testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
(Tests/DrumPadCoreTests/PadSessionTests.swift) pins a sole-qualifier eviction that has
never existed; it is red on main's tip and owned by the open BUGS.md entry and the open
QUESTIONS.md decision "Endpoint eviction on qualification crossing". This plan rewrites
it — QUESTIONS.md option 2's "rewrite ... for a case the current contract supports" —
as `testEndpointWithOutOfRangeNotesNeverQualifies`, pinning the range rule at the
session level: with A auto-mapped from 1…16 and B accumulating 64…79 (16 distinct,
none inside range 1–16), B never joins the selection — B's note-70 strike returns nil
— while A keeps serving (note 1 routes to pad 0, `connectionStatus == .connected`).
The rewrite does not decide the eviction question: the BUGS.md entry and the
QUESTIONS.md entry stay open and untouched, and if the user later chooses
sole-qualifier eviction, that work revisits this test's A-routes assertion.
docs/invariants.md's multi-port guarantee is re-pinned to the range rule (qualify =
≥16 distinct notes inside the derived range; all qualifiers are kept —
keep-all-qualifiers is unchanged; eviction remains an unimplemented expectation per the
open question) and its pin list names the rewritten test. In PadSessionTests, also
correct `testEndpointDisappearanceDropsItsCollectorFromSelection`'s comment: it claims
the merged fallback keeps both endpoints selected, but A qualifies alone both before
and after this change (B's single note 5 is inside the range but below 16 distinct);
B's note-5 strike routes through A's gate because note 5 is among A's notes.

**Files touched.** `Sources/DrumPadCore/PortSelection.swift`,
`Tests/DrumPadCoreTests/PortSelectionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (the eviction-test rewrite and the one
stale comment), `docs/invariants.md` (re-pin the multi-port-selection guarantee with
the pad-range rule; the spec names §7 filtering).

**Acceptance criteria.** Given connections built from `MIDIEndpointInfo` with note
sets (a fresh `PortSelector` call each time):

1. Single controller 1...16 → `select` returns it. Two controllers on the two
   documented presets — one holding 1...16 and one holding 101...116 — with the
   1...16 connection first-seen: the derived range anchors at 1 (1–16), the
   101...116 set lies outside it, and the selection is {1...16} only — the
   pad-only port wins, which is §7's "prefer the port that emits pad notes".
2. Mixed set: a connection holding 1...16 plus note 17 (17 distinct, 16 inside the
   derived range 1–16) → it qualifies and `select` includes it; a connection of pure
   junk (notes 100...115, all outside 1–16) → excluded from the selection when
   another connection qualifies.
3. No connection holds 16 distinct notes — or none holds 16 distinct notes inside
   the derived range (a scattered 16-note set can anchor a range it does not fill) —
   → merged fallback: `select` returns all connections (existing fallback tests keep
   passing).
4. Session level: the rewritten `testEndpointWithOutOfRangeNotesNeverQualifies` passes
   — B's out-of-range accumulation never joins the selection (B's strikes return nil)
   and A's mapped strikes keep routing.
5. The existing tests keep passing unchanged —
   `testSelectPrefersQualifyingConnectionsInFirstSeenOrder`,
   `testSelectFallsBackToAllWhenNoneQualify`, `testSelectQualifiesOnDistinctNotesNotDuplicates`,
   `testSelectWithEmptyInputReturnsEmpty`, `testMultiPortOnlySelectedTrigger`,
   `testMergedFallbackMultiPort`, `testEndpointCrossingQualificationAfterMappingJoinsGate`,
   `testEndpointDisappearanceDropsItsCollectorFromSelection` — each one's note sets stay
   within their derived range or hold under 16 distinct notes, so the range rule is
   invisible to them.

**Verification note.** `swift build` passes on main's tip; `swift test` cannot compile
the test target until the open BUGS.md entry "EndpointNoteStoreTests do not compile"
(the `isLive` break) is fixed. If that bugfix has not merged when this plan is claimed,
record a plan-defect note rather than verify around a suite that cannot run.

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
