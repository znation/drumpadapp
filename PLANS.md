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

_None yet._

### Implement PadSession remap-persistence surface closing the persisted-remap loop (planned 2026-12-08 by the plan role)

**Goal.** PLAN.md §7: "Remap (grown-ups gesture) … Bindings persist in `UserDefaults` (config,
not user content)." Every piece exists — `PadMapper.remap(note:toPad:)` / `bindings()` /
`restore(bindings:)` / `restore(from:)`, and `RemapPersistence.encode` / `decodeBindingData` — but
nothing joins them to the session: `PadSession` builds a bare `PadMapper()` in `init` and exposes
no remap or persistence surface (grep on main: no `remap`/`bindings`/`restore`/`persist` symbol in
`PadSession.swift` or `PadSessionTests.swift`). A grown-up's remap therefore cannot reach a live
session, and a saved remap cannot be re-applied on relaunch — the exact silent vanishing
`PadMapper.remap`'s doc comment warns about. This plan adds the pure-logic glue;
`UserDefaults` storage itself stays app-layer (the caller passes and reads `Data`).

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift` only:

- `func remap(note: Int, toPad pad: Int) throws` — delegates to `mapper.remap(note:toPad:)`,
  propagating `PadMapper.RemapError` unchanged (no new error type).
- `func savedBindings() throws -> Data` — `RemapPersistence.encode(bindings: mapper.bindings())`,
  the exact bytes a grown-up gesture should write to `UserDefaults`.
- `func restoreSavedBindings(from data: Data) -> Bool` — delegates to `mapper.restore(from: data)`
  (which decodes via `RemapPersistence.decodeBindingData` and skips bad pairs without throwing);
  returns false on malformed or out-of-range data, leaving the mapper untouched.
- `init` gains an optional trailing parameter `savedBindings: Data? = nil`; when non-nil the
  mapper restores from it at init (via the same `mapper.restore(from:)` path), so a relaunch with
  saved bytes reconstructs the remapped session. Existing call sites keep compiling via the
  default.

No AVFoundation, no CoreMIDI, no SwiftUI, no `UserDefaults` import: builds and tests with
`swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the existing
"PadSession" section with the guarantees below, per the file's convention).

**Acceptance criteria.** Given a mapped session (notes 1–16 auto-mapped ascending to pads 0–15 via
the existing `makeMappedSession` fixture):

1. `remap(note: 50, toPad: 3)` succeeds; the next strike of note 50 at velocity 100 returns an
   outcome with `pad == 3`.
2. `remap(note: 200, toPad: 3)` throws `PadMapper.RemapError.noteOutOfRange(200)` and
   `remap(note: 50, toPad: 16)` throws `.padOutOfRange(16)`; after both rejections,
   `savedBindings()` still decodes to the bindings from step 1 (rejections change nothing).
3. `savedBindings()` on a session that never remapped round-trips to empty: decoding the returned
   `Data` with `RemapPersistence.decodeBindingData` yields `[:]`.
4. Relaunch: `saved = try session.savedBindings()` from the remapped session; a fresh session
   built with `init(sampleRate:kitAssignment:now:savedBindings: saved)` routes a strike of note 50
   to pad 3 — the remap survived the round trip through `Data`.
5. A fresh session built with `savedBindings: Data("garbage".utf8)` behaves exactly like
   `savedBindings: nil`: auto-map works from the note stream and no strike is remapped.

### Add master-volume surface to PadSession (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md §10 puts "master volume" in the top bar, and §2/PLAN.md §7's velocity rule
("velocity → gain, 0.3–1.0") is the only gain control that exists today: `PadSessionOutcome.gain`
is exactly `PadMapper.gain(for: velocity)`, and there is no session-level volume or mute
(grep on main: no `volume`/`master` symbol in `Sources/DrumPadCore/` or the test tree). The
app layer (whatever target the QUESTIONS.md fork decides) has nothing to hang the grown-ups
volume control on. This adds the pure-logic session-level multiplier; the slider UI stays
app-layer.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift` only:

- `private(set) var masterVolume: Double` starting at `1.0`.
- `func setMasterVolume(_ value: Double) throws` — throws a new
  `enum PadSessionVolumeError: Error { case outOfRange(Double) }` when `value` is not within
  `0.0...1.0` (NaN is out of range by this rule); rejected values leave the current volume
  untouched. No clamping — a caller that wants clamping can clamp before calling.
- In `handle(_:from:)`, the returned `PadSessionOutcome.gain` becomes
  `trigger.gain * masterVolume`. Flashing is unaffected: a strike at volume 0 still flashes
  the pad and still returns an outcome (with `gain == 0.0`) — the app layer reads gain 0 as
  silence. `VoicePool` and `PadMapper` are untouched: per-pad `PadMapper.gain(for:)` keeps its
  existing meaning (velocity curve, floor 0.3 at velocity 0 per its current behavior), and the
  master volume is applied once, at the session outcome.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (new bullet under the
existing "PadSession (event-routing core)" section, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture (notes 1–16
auto-mapped ascending to pads 0–15):

1. A fresh session's `masterVolume == 1.0`, and a strike of a mapped note returns the same
   `gain` as the same strike on a session whose volume was never set — the default changes
   nothing observable in `handle`.
2. After `setMasterVolume(0.5)`, the next strike of the same note returns
   `gain == <unmuted gain> * 0.5` (exactly, e.g. velocity 127 at 1.0 gives 1.0, then
   0.5); the pad still flashes and `voiceIsOverride` is unchanged.
3. After `setMasterVolume(0.0)`, a strike still returns a non-nil outcome whose
   `gain == 0.0`, and the pad still appears in `flashingPads`.
4. `setMasterVolume(1.5)`, `setMasterVolume(-0.1)`, and `setMasterVolume(Double.nan)` each
   throw `PadSessionVolumeError.outOfRange(...)` and `masterVolume` keeps its previous value.
5. The master volume survives an unmapped-note event and a velocity-0 release unchanged
   (they return nil and do not touch it).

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

## Done
