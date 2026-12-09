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

## Done
