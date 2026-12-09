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
(Sources/DrumPadCore/NoteCollector.swift) never removes notes and `NoteCollector.observe` accumulates them, so after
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

1. `EndpointNoteStore` (NoteCollector.swift): add a live-endpoint view.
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

**Files touched.** `Sources/DrumPadCore/NoteCollector.swift`,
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

## Done
