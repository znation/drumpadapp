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

### Validate PadSession init inputs and reject invalid ones (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `swift test` builds every session at sample rate 48000; nothing in
`Sources/DrumPadCore/PadSession.swift` rejects bad init inputs (the file's only
range guard is master volume's `PadSessionVolumeError.outOfRange`). The sibling
validations already exist and are never reached: `VoicePool.swift` defines
`VoicePoolError.sampleRateOutOfRange(Double)` and `KitAssignment.swift` defines
`KitAssignmentError.padOutOfRange(Int)` / `.incomplete(count: Int)`, and
`RemapPersistence.decodeBindingData`'s doc comment shows this project's bar — bad
input must be "thrown … so the caller can tell 'no persisted bindings yet' from
'persisted bindings are corrupt'." An app target wiring `PadSession(sampleRate:kitAssignment:now:)`
can therefore construct a session whose sample rate or kit makes every later voice
render wrong, with no error at the point of the mistake.

**Approach.** `PadSession`'s `init` throws before building any state:

1. Sample rate: reject when not finite or outside the range `VoicePool` accepts
   (mirror the pool's own bound — check the `sampleRateOutOfRange` guard in
   `VoicePool.swift` and use the same numbers, so a rate the pool can render is
   exactly the rate init accepts).
2. Kit mapping: reject when `KitAssignment.defaultKit.mapping`-shaped input is
   invalid — pad index outside 0–15 (`KitAssignmentError.padOutOfRange`) or fewer
   than 16 entries (`KitAssignmentError.incomplete(count:)`). Reuse the existing
   error cases; no new error enum.
3. Doc comment: the init throws for a sample rate the voice pool cannot render
   or an incomplete/out-of-range kit mapping; nothing is constructed on failure.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the
"PadSession (event-routing core)" section with the init-validation guarantee).

**Acceptance criteria.** Given a session built through the existing fixtures:

1. `try PadSession(sampleRate: 0, kitAssignment: KitAssignment.defaultKit.mapping,
   now: { 0 })` throws the pool's sample-rate error; so does a NaN rate and a
   rate outside the pool's accepted range.
2. A kit mapping with a pad index of 16 throws
   `KitAssignmentError.padOutOfRange(16)`; a mapping with 15 entries throws
   `KitAssignmentError.incomplete(count: 15)`. (Construct such mappings in the
   test directly — they cannot come from `KitAssignment.defaultKit`.)
3. A session constructed with a valid rate and a complete 0–15 mapping still
   behaves exactly as before: the `makeMappedSession` flow — 16 ascending notes
   mapped, strike of note 5 returns `pad == 4` with `gain > 0.3` — passes
   unchanged.

### Stop triggering an endpoint once it stops striking the controller (planned 2026-12-09 by the plan role)

**Goal.** A struck note keeps triggering from its endpoint forever after the
controller disconnects or changes bank. `handle` in
`Sources/DrumPadCore/PadSession.swift` gates strikes on `PortSelector.select`'
connections merged over ALL history: `EndpointNoteStore`
(Sources/DrumPadCore/DiscoveryState.swift, renamed from NoteCollector.swift 2026-12-09) never removes notes and `NoteCollector.observe` accumulates them, so after
`endpointDisappeared` the vanished endpoint's notes still fill the gate set and
a strike carrying those notes from a fresh endpoint routes (verified in code:
`handle` step 2 builds `mappedNotes` from `selected.flatMap { $0.notes }`, and
`endpointDisappeared` only drops the id from `tracker`/`registry`, not the
store). The brief: "a child mashing pads cannot break … anything" and the exact
hardware match — pads the controller no longer plays must not make sound. The
session must track which endpoints are live and gate strikes on them, without
re-arming discovery on reconnect (the merged endpoint-lifecycle guarantee: "a
transient disconnect does not lose the mapping").

**Approach.**

1. `EndpointNoteStore` (DiscoveryState.swift, renamed from NoteCollector.swift 2026-12-09): add a live-endpoint view.
   `func liveConnections() -> [MIDIConnection]` returns the stored connections
   for endpoint ids currently live (input: the live ids, in store order);
   `func setLive(ids: Set<String>)` (or an equivalent minimal API) marks which
   collector ids are live. Notes are kept per collector as today; a collector
   whose id is not live is excluded from `liveConnections()` but still
   accumulates — a reappearance re-arms without re-discovery. The existing
   `connections()` stays unchanged for `PortSelector`'s merged-fallback input
   (reconnect-keeps-mapping flows keep working).
2. `PadSession`: maintain the live set. `endpointAppeared(_:)` adds the id;
   `endpointDisappeared(id:)` removes it. `handle`'s step 2 selects from
   `store.liveConnections()` instead of `store.connections()` — events from an
   endpoint whose id was never registered stay excluded (today's unknown-endpoint
   behavior, unchanged). When the live set empties (the flip to disconnected,
   already handled with `grid.unflashAll()`), the gate empties with it; new
   strikes from any endpoint that hasn't been re-registered return nil, and
   re-registering via `endpointAppeared` restores triggering of that endpoint's
   stored notes without feeding the mapper.
3. Doc comments: `handle` step 2 states the gate is built from live endpoints'
   notes only; `endpointDisappeared`'s comment keeps its "transient disconnect
   does not lose the mapping" sentence and adds that triggering stays off until
   the endpoint reappears.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/DiscoveryState.swift` (holds `EndpointNoteStore`; renamed from NoteCollector.swift 2026-12-09),
`Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the
"PadSession (event-routing core)" section's gate bullet with the live-endpoint
rule).

**Acceptance criteria.** Given sessions built through the existing fixtures
(endpoint A and B with `MIDIEndpointInfo` ids):

1. Mapped via endpoint A (16 ascending notes each seen once), `endpointDisappeared(id: A)`
   returns true; a strike `PadEvent(note: <A's first note>, velocity: 100)`
   from an endpoint info with the same id returns nil — no outcome, no flash.
2. `endpointAppeared(_:)` for that id again (same id, same or refreshed name),
   then the same strike: it returns an outcome with `pad == 0` and the
   session's `isMapped` never dropped — the reconnect re-arms without
   re-discovery (no nil "event completes mapping" event).
3. With A and B both mapped-in-store and both live, B crossing the 16-distinct-note
   threshold after mapping still routes normally (existing `testEndpointCrossingQualificationAfterMappingJoinsGate`
   keeps passing); strikes from a never-registered endpoint id still return nil
   while others route.
4. The master-volume, record-gesture, and remap-persistence flows keep passing
   unchanged (no regression in `PadSessionTests.swift`).

### Ignore MIDI notes outside 0–127 wherever they enter the core (planned 2026-12-09 by the plan role)

**Goal.** The validation bar the project already holds — "bad input must be rejected or
skipped, never silently masquerade" — is enforced on the remap and persistence paths
(`PadMapper.remap` throws `RemapError.noteOutOfRange` outside 0–127;
`PadMapper.restore` skips bad pairs; `RemapPersistence.decodeBindingData` throws
`PadGridError.invalidBindings`) but not on the live-event paths: `PadMapper.observe`,
`NoteCollector.observe` (`Sources/DrumPadCore/DiscoveryState.swift`), and
`PadSession.handle` accept any `Int` note. A strike whose note is outside the MIDI note
range 0–127 — a malformed or hostile payload, or firmware sending junk — occupies one of
the 16 auto-map slots, can push a genuine pad note out of the mapping, and (post-gate)
routes to a voice. The brief's bar: "a child mashing pads cannot break anything" — the
same must hold for a controller emitting junk. The fix is one rule applied everywhere it
holds: a velocity-127 event whose note is outside 0–127 is not a pad strike — ignore it,
do not record it, do not count it.

**Approach.** Add the range guard at the two points where events enter state, reusing the
existing 0–127 contract (the same range `PadMapper.remap` and
`RemapPersistence.decodeBindingData` enforce — no new error type; these methods return no
error today and gain none):

1. `PadMapper.observe`: after the velocity-0 guard, skip events with
   `!(0...127).contains(event.note)` — the note never enters `observedNotes`, so it can
   never claim an auto-map slot.
2. `NoteCollector.observe` (`Sources/DrumPadCore/DiscoveryState.swift`): same guard — the
   note never enters the collector's set, so it cannot qualify an endpoint under
   `PortSelector.select` (which counts distinct notes) nor fill the gate set in
   `PadSession.handle` step 2.
3. `PadSession.handle` needs no separate guard: with the store and mapper already
   skipping out-of-range notes, step 2's `mappedNotes` membership check drops them
   (they were never recorded). Doc-comment updates only: state the 0–127 contract on
   `observe` and the two doc comments that describe collection (`EndpointNoteStore.observe`,
   `handle` step 1).

Tests today bake in the hole and must change with it (this is the observable flip):
`PadMapperTests.testObservationsAfterMappingAreIgnoredForMapping` and
`PadMapperTests.testReleaseEventsDoNotCountTowardAutoMap` feed `note: 200`; the
`PadSessionTests` qualification-crossing tests (`note: 200` as endpoint B's 16th,
qualifying, distinct note) feed it too. Replace those notes with unused in-range values
(the flows take 1–16 and 100–106; 17–99 is free — pick values that keep the intended
ordering/qualification semantics) and add the new guard tests below.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/DiscoveryState.swift`, `Tests/DrumPadCoreTests/PadMapperTests.swift`,
`Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (extend the PadSession section's discovery/gate guarantees with the
0–127 rule, per the file's convention).

**Acceptance criteria.** Given a fresh `PadMapper` and a fresh `EndpointNoteStore`:

1. `mapper.observe(PadEvent(note: 200, velocity: 127))` and
   `mapper.observe(PadEvent(note: -1, velocity: 127))` change nothing: `isMapped` stays
   false, `note(...)` still returns nil for them, and 16 in-range strikes afterwards
   (e.g. 1...16) still complete auto-map with the same pad assignment as if the
   out-of-range strikes never happened.
2. The store test analogous to `collectorIsUnboundedBeyondPadCount`'s neighbor cases:
   observing note 200 from endpoint A leaves `connections()` for A empty (or without
   that note), and 16 in-range strikes still make A qualify under `PortSelector.select`.
3. In a mapped `PadSession`: `session.handle(PadEvent(note: 200, velocity: 100), from:
   endpoint)` returns nil, and a subsequent in-range strike still routes with the same
   pad/gain as before the junk strike (no gate or mapping residue).
4. Boundary: notes 0 and 127 are valid strikes — observed, collected, and routable when
   mapped; note 128 and note -1 are not.
5. All existing master-volume, record-gesture, remap-persistence, and endpoint-lifecycle
   tests keep passing after the test-note replacements above (no behavior change for
   in-range events).

### Count endpoint qualification from pad-range notes only (planned 2026-12-09 by the plan role)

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
