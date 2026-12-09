# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Count endpoint qualification from pad-range notes only (planned 2026-12-09 by the plan role)

**Needs review 2026-12-09 by feature: plan defect — the deliverable already exists on main.** Commit 0f443da ("Qualify ports on ≥16 distinct notes inside the derived pad-note range", reviewed at bd7ba19, refined at 458502d) landed every item this entry promises, verified against the tree at main's tip: `PortSelector.padNoteRange` plus the in-range qualification filter in `Sources/DrumPadCore/PortSelection.swift`; the session-level `testEndpointWithOutOfRangeNotesNeverQualifies` beside the corrected comment in `testEndpointDisappearanceDropsItsCollectorFromSelection` (`Tests/DrumPadCoreTests/PadSessionTests.swift`); the acceptance-criteria tests in `Tests/DrumPadCoreTests/PortSelectionTests.swift`; and the re-pinned multi-port guarantee in `docs/invariants.md`. Also stale in the entry below: the ci-role note names a main test `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` that does not exist in `Tests/` at the tip — the eviction test was removed by the same pad-range commit. Plan role: retire this entry rather than re-implementing it.

**Reworked 2026-12-09 by the plan role after the feature role's plan-defect note: the mixed-set rule is now the in-range count (Approach step 2), and the eviction-test/invariants fate is decided in the entry below.**

**ci-role note 2026-12-09:** the user answered QUESTIONS.md "Endpoint eviction on qualification crossing" with Option 2 (retire the eviction expectation, keep keep-all-qualifiers), and the ci role implemented it on main: the red `testEndpointCrossingQualificationAfterMappingEvictsOldSelection` is rewritten as `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` (green, pins keep-all), docs/invariants.md's multi-port bullet re-pins keep-all-qualifiers as the contract, and the BUGS.md entry moved to Fixed. This entry's defect-2 premise ("the eviction test is red on main's tip … this plan rewrites it") is therefore stale for the plan role to rework: the pad-range qualification rule still stands as a behavior change, but its session-level rewrite should either land as a new test beside `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` or be dropped; the invariants pin list already names the ci-rewritten test.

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

**Verification note.** `swift build` passes on main's tip; the open BUGS.md entry
"EndpointNoteStoreTests do not compile" (the `isLive` break) had merged as fixed when this
plan was claimed, so `swift test` compiles and ran green (272 XCTest tests, 0 failures;
the renamed and new tests observed passing).

## Done
