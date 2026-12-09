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

### Expose session reset on PadSession restoring every pad to its kit default (planned 2026-12-09 by the plan role)

**Goal.** The brief: "Replacements live in memory only and vanish when the app restarts; nothing
the user records is ever persisted." `VoicePool.clearOverrides()` already models that reset
("restores every pad to its kit default"), but `PadSession` exposes no way to reach it: the pool
property is internal "so tests can set session overrides" ("App targets cannot see it"), and grep
on main shows no `clearOverrides` call or reset symbol in `PadSession.swift`. An app-layer caller
therefore cannot restore kit defaults on the session it owns. This plan adds the public reset
surface; it stays pure Foundation and testable with `swift test`.

**Approach.** One small addition to `Sources/DrumPadCore/PadSession.swift` only:

- `func resetOverrides()` — delegates to `pool.clearOverrides()`. Doc comment: restores every pad
  to its kit default, the session-level model of the brief's "vanish when the app restarts";
  recording state, mapping, master volume, and flash state are untouched.
- No new type, no storage: the method is a one-line delegation. `pool` stays as-is (not widened).

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the "PadSession
record integration" section with the reset guarantee, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture and the internal `pool`
(tests reach it the way `testHasOverrideAccessor` does):

1. Commit an override on pad 2 (`try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)`);
   a strike of the pad's mapped note (note 3) returns an outcome with `voiceIsOverride == true`.
   After `session.resetOverrides()`, the next strike of note 3 returns an outcome with
   `pad == 2` and `voiceIsOverride == false` — the kit default is back.
2. `resetOverrides()` on a session that never recorded changes nothing observable: subsequent
   strikes of every mapped note still return the same `pad`/`gain`/`note`/`voiceIsOverride`
   outcome as before the call, and `session.pool.hasOverride(pad:)` is false for all pads.
3. `resetOverrides()` leaves unrelated session state intact: after a committed override on pad 2,
   a pending record gesture started with `record(pad: 3, at:)` and released with `release()` still
   returns `.cancelled`, and `session.masterVolume` keeps its current value.

## Done
