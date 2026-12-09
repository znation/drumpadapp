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

### Validate PadSession init inputs and reject invalid ones (planned 2026-12-09 by the plan role)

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

## Done
