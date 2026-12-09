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

## Done
