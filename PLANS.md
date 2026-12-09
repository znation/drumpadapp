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

### Add disconnect panic to PadSession stopping all flashes (planned 2026-12-09 by the plan role)

**Goal.** The README brief's "Done looks like" is a child playing with the SMC-PAD connected;
Bluetooth drops are the product's normal failure mode. Today a disconnect leaves the grid frozen:
`PadSession.endpointDisappeared(id:)` documents that `flashingPads` is untouched, flash expiry is
solely time-driven (`GridSessionState.advance(to:)`), and the existing lifecycle test
`testDiscoveryHistorySurvivesTransientDisconnect` only covers mapping preservation — no panic
clears the grid, so pads can keep flashing after the controller is gone. This adds the pure-logic
panic surface; the UI's visual reaction stays app-layer.

**Approach.** Two small edits, independent of the in-flight entries (which do not touch
`GridSessionState.swift`):

- `Sources/DrumPadCore/GridSessionState.swift`: add `func unflashAll()` that unflashes every pad
  and drops every expiry record (`flashingPads` empty, `flashExpiry` empty; a no-op when already
  empty). Reuse `unflash(pad:)`; do not change any existing flash behavior.
- `Sources/DrumPadCore/PadSession.swift`: in `endpointDisappeared(id:)`, when the tracker flips
  the status to disconnected (the existing `changed` return covers exactly that transition), call
  `grid.unflashAll()`. The method's current doc comment sentence claiming `flashingPads` is
  untouched is updated to describe the panic. `endpointAppeared` and `advance(now:)` are
  unchanged — a reconnect does not re-flash, and the empty grid simply stays quiet until new
  strikes.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/GridSessionState.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Tests/DrumPadCoreTests/GridSessionStateTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the "PadSession
endpoint lifecycle" section with the panic guarantee, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture and a registered second
endpoint (so the first disappearance does not disconnect):

1. With pads 0 and 3 flashing (strike notes 1 and 4), `endpointDisappeared(id:)` for the *last*
   registered endpoint returns `true` (status `.disconnected`) and immediately afterward
   `session.flashingPads` is empty and `session.isFlashing(pad:)` is false for every pad — the
   panic takes effect at the disconnect, without waiting for `advance(now:)`.
2. After that panic, `endpointAppeared(_:)` for a new endpoint returns its status change but the
   grid stays empty; the next struck mapped note flashes only its own pad.
3. In the two-endpoint setup, disappearing the *first* endpoint returns `false` and
   `session.flashingPads` still contains pads 0 and 3 — the panic fires only on the flip to
   disconnected.
4. `testDiscoveryHistorySurvivesTransientDisconnect` still passes: the mapping-reconnect guarantee
   it pins is unchanged (re-appearance still restores routing; only the flash grid is cleared).
5. `GridSessionState.unflashAll()` on a state with one flashing pad empties `allFlashing()`, and a
   subsequent `advance(to:)` with a far-future clock is a no-op (no stale expiry can re-flash or
   crash).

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
