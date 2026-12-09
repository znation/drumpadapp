# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

**Note (steward 2026-12-08) — the plan queue is empty; feature roles have nothing to claim.**
All four planned entries (PadMapper scaffold, SynthKit, MIDIService, PadGrid) are done and
archived in PLANS-DONE.md; nothing new has been planned since. The plan role should add the next
milestone plan(s): M1 AudioEngine is the natural next pure-logic candidate — a voice-pool core in
`DrumPadCore` (16 preloaded one-shot voices from SynthKit's renders, note → trigger, velocity →
gain via PadMapper.gain) with no AVFoundation import, so it builds and tests with `swift test`.
M0's real-SMC-PAD hardware logging step needs the user's device and cannot be planned as offline
code; if the user has not confirmed hardware access, that is a QUESTIONS.md entry, not a plan.
The PadMapper.remap padTaken bug is fixed (displacement semantics); see BUGS.md → Fixed.

### Implement PadMapper restore path for persisted remap bindings (planned 2026-12-08 by the plan role)

**Goal.** PLAN.md §7: "Remap (grown-ups gesture) … Bindings persist in `UserDefaults`". The
encode/decode half exists (`RemapPersistence` in `Sources/DrumPadCore/PadGrid.swift`), and
`PadMapper.remap(note:toPad:)` can bind a note — but nothing re-applies persisted bindings to a
fresh `PadMapper`, so a saved remap silently vanishes on relaunch, the exact failure the
`PadMapper.remap` doc comment warns about. This plan adds the pure-logic restore path; no
UserDefaults import — the caller passes `Data` or a decoded dictionary, so it builds and tests
with `swift test`.

**Approach.**
- Add to `Sources/DrumPadCore/PadMapper.swift`:
  - `func bindings() -> [Int: Int]` — a snapshot of the manual bindings (`noteForPad` filtered
    to `manuallyRemappedNotes`), i.e. exactly the dictionary shape `RemapPersistence.encode`
    takes and the one a grown-up's remaps should survive relaunch by.
  - `func restore(bindings: [Int: Int])` — re-applies each `(note, pad)` via the same path as
    `remap(note:toPad:)` (displacement semantics included), skipping pairs whose note is outside
    0–127 or pad outside 0–15 rather than throwing: persisted data can be garbage or from older
    hardware, and restore must degrade to "skip the bad pair, keep the rest", never abort.
  - `func restore(from data: Data) -> Bool` — decodes with `RemapPersistence.decodeBindingData`
    and, on success, calls `restore(bindings:)`; returns false (leaving the mapper untouched) on
    decode/validation failure, so the caller can distinguish "restored" from "corrupt storage"
    without catching.
- Add tests to `Tests/DrumPadCoreTests/PadMapperTests.swift`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Tests/DrumPadCoreTests/PadMapperTests.swift`.

**Approach notes.** `bindings()` filters `noteForPad` by `manuallyRemappedNotes` so auto-mapped
bindings (which re-derive from the note stream every launch) are not persisted as overrides.
`restore` delegates to `remap`'s displacement path so a persisted binding onto an auto-mapped pad
displaces that note exactly as a live remap would; the two paths must not diverge.

**Acceptance criteria.**
- Remap note 5 → pad 3 on a fresh mapper, then `bindings()` returns `[5: 3]`; auto-mapped
  bindings never appear in `bindings()` output (observe 16 distinct notes, remap none: `
  `bindings()` is empty; observe 16, remap note 5 → pad 3: `bindings() == [5: 3]`).
- `restore(bindings: [5: 3])` on a fresh mapper: `note(PadEvent(note: 5, velocity: 100)) == 3`,
  and the note that previously held pad 3 (if any) is unmapped — same displacement as live
  `remap`.
- Round trip: `restore(bindings: mapper.bindings())` on a second fresh mapper reproduces the
  first mapper's `note(_:)` answers for every manually bound note.
- `restore(from: data)` where `data = try RemapPersistence.encode(bindings: [5: 3, 12: 8])`
  returns true and pads 3 and 8 answer notes 5 and 12; `restore(from: Data("garbage".utf8))`
  returns false and the mapper's bindings are unchanged (still empty).
- `restore(bindings: [200: 3])` and `restore(bindings: [5: 16])` skip the bad pair without
  throwing; a mixed `restore(bindings: [5: 3, 200: 3])` applies `[5: 3]` and drops the rest.

### Implement PadSession event-routing core joining discovery, mapping, pool, and flash (planned 2026-12-08 by the plan role)

**Goal.** Every core subsystem exists (`EndpointNoteStore`, `PortSelector`, `PadMapper`,
`VoicePool`, `GridSessionState`) but nothing wires them: no code path turns a stream of raw
`PadEvent`s into "flash on-screen pad N", the product's one behavior (README brief: "A child
strikes the hardware pads; sounds play; the matching on-screen pad flashes"). This plan adds
that pure-logic routing glue — no AVFoundation, no CoreMIDI, no SwiftUI, builds and tests with
`swift test`. The later App/UI milestone adopts it as its event spine.

**Approach.**
- Add `Sources/DrumPadCore/PadSession.swift`:
  - `final class PadSession` — owns the routing cast and an injected clock:
    - `init(sampleRate: Double, kitAssignment: [Int: KitSound], now: () -> Double)` — builds
      the internal `EndpointNoteStore`, `PadMapper`, `VoicePool` (the pool's init errors
      propagate) and `GridSessionState`. No default `now`: tests pass a controllable closure.
    - `func handle(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome?`
      — one raw hardware event in, `nil` when nothing happens, else:
      1. `EndpointNoteStore.observe(event, from: endpoint)`; then re-run selection and
         auto-map: `PortSelector.select(from: store.connections())`, feeding every selected
         connection's notes (velocity 100) to `PadMapper.observe` until `isMapped`.
      2. Once mapped, `MIDIFilter.isPadNote(event, mappedNotes:)` over the selected
         connections' notes: if the event is not a pad note, return `nil`.
      3. `VoicePool.trigger(event, using: mapper)`; `nil` (unmapped or release) returns
         `nil` with no flash.
      4. Otherwise flash the trigger's pad via
         `GridSessionState.flash(pad: index, at: now())` (the time-injected overload in
         `## Done`) and return `PadSessionOutcome` — a struct carrying `pad: Int`, `gain: Double` (the
         trigger's gain), `note: Int`, and `voiceIsOverride: Bool` (true when the pad has a
         session override, so the UI can distinguish kit-default vs recorded playback). If
         `VoicePool` has no override query yet, add a pure accessor `func hasOverride(pad
         index: Int) -> Bool` in `Sources/DrumPadCore/VoicePool.swift` (returns
         `overrides[index] != nil`, false outside 0–15) and use it; a test pins it.
    - `var isMapped: Bool` — passthrough of the mapper's state, for UI gating.
    - `func advance(now: Double)` — calls `grid.advance(to: now)` so flashes expire (that
      method also lives in `## Done`).
- Add `Tests/DrumPadCoreTests/PadSessionTests.swift` using the real `KitAssignment.defaultKit`
  for the pool and a controllable `now` closure.

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (new),
`Sources/DrumPadCore/VoicePool.swift` (one accessor),
`Tests/DrumPadCoreTests/PadSessionTests.swift` (new),
`Tests/DrumPadCoreTests/VoicePoolTests.swift` (accessor test).

**Approach notes.** Re-selecting ports and re-feeding the mapper on every event is what makes
the 16-note discovery work regardless of arrival order (the store records everything; the
selector re-decides) — the cost is trivial at pad-note rates. Mapping only starts after
selection because premature feeding would lock the mapper onto partial note sets. The session
routes; it does not record (that stays `RecordingSession`'s lane) and does not persist
(no `UserDefaults` here).

**Acceptance criteria.**
- Zero-config flow: feed 16 distinct struck notes (notes 1–16, one event each) from one
  endpoint, interleaved if desired (e.g. note 16 first): after the 16th event
  `session.isMapped` is true, and the next event with note 5 velocity 100 returns an outcome
  with `pad == 4` (note 5 is fifth ascending), `gain` in (0.3, 1.0), `note == 5`, and the
  pad flashing at the injected time.
- Releases and unmapped notes return `nil` and flash nothing: note 5 velocity 0 after
  mapping → `nil`, flashing set unchanged; note 99 velocity 100 → `nil`.
- Multi-port: 16 distinct notes from endpoint A and 3 from B — events from B never trigger;
  A's events route normally. With 5 and 7 distinct notes across A and B (merged fallback),
  struck notes from both endpoints route to pads in ascending merged-note order.
- Flash expiry: flash via a trigger at `now = 1.0`, then `advance(now: 1.1)` leaves the pad
  flashing and `advance(now: 1.2)` clears it (default 0.2 s expiry, inclusive).
- `VoicePool` construction failure propagates: `init(sampleRate: .nan, …)` throws
  `VoicePoolError.sampleRateOutOfRange`.
- `VoicePool.hasOverride(pad:)`: false for a fresh pad, true after `setOverride` on that pad,
  false for indices −1 and 16; it stays true after a trigger on that pad until
  `clearOverrides()`, which makes it false again.

### Implement time-injected auto-unflash expiry for GridSessionState (planned 2026-12-08 by the plan role)

**Goal.** A struck pad's on-screen flash should clear itself after a short beat so the grid
visibly returns to rest (PLAN.md §10: "On-screen pad flashes when the corresponding physical pad
is struck — the grid doubles as feedback"; the same section's press-feedback polish). Today
`GridSessionState.flash(pad:)` (Sources/DrumPadCore/PadGrid.swift) only clears via an explicit
`unflash(pad:)` call; nothing expires a flash on its own, so any SwiftUI milestone would have to
invent per-pad timers. Pure logic with the caller supplying time — no SwiftUI, no Combine,
builds and tests with `swift test`.

**Approach.**
- Extend `GridSessionState` in `Sources/DrumPadCore/PadGrid.swift` only (no new file):
  - `static let defaultFlashDurationSeconds: Double = 0.2` — the flash beat; a named constant so
    the UI milestone adopts it instead of inventing a second value.
  - `func flash(pad index: Int, at time: Double = 0)` — overload; records `time +
    GridSessionState.defaultFlashDurationSeconds` as that pad's expiry. Flashing an already-
    flashing pad restarts its timer with the new time. The existing parameterless
    `flash(pad:)` and `unflash(pad:)` keep working unchanged.
  - `func expiredPads(now: Double) -> [Int]` — pad indices whose expiry is `<= now`, ascending,
    **without** mutating state (a pure query the caller can poll).
  - `func advance(to now: Double)` — applies the expiry: unflashes every pad whose expiry is
    `<= now` (same set `expiredPads` returns) and drops their expiry records. Calling it when
    nothing has expired is a no-op.
- Add expiry tests to `Tests/DrumPadCoreTests/PadGridTests.swift` (existing file, existing suite).

**Files touched.** `Sources/DrumPadCore/PadGrid.swift`,
`Tests/DrumPadCoreTests/PadGridTests.swift`.

**Approach notes.** Time is injected the same way as `RecordingSession`'s `padDown(at:)` /
`tick(now:)` and `VoicePool`'s rate parameters — no clock or timer in the core. The two-step
query (`expiredPads`) plus apply (`advance(to:)`) shape lets a SwiftUI view diff before mutating;
an `advance`-only design would also pass the criteria. Existing `isFlashing` / `allFlashing`
semantics are unchanged: a flashed pad is flashing until an explicit `unflash` or an expired
`advance`.

**Acceptance criteria.**
- `flash(pad: 3, at: 1.0)` then `isFlashing(pad: 3)` is true; `advance(to: 1.1)` leaves it
  flashing and `allFlashing()` returns `[3]`; `advance(to: 1.2)` clears it — `isFlashing(pad: 3)`
  false, `allFlashing()` `[]`. (Default 0.2 s: expiry exactly at 1.2 is inclusive.)
- `flash(pad: 3, at: 1.0)` then `flash(pad: 3, at: 2.0)` restarts the timer: `advance(to: 1.5)`
  still leaves pad 3 flashing; `advance(to: 2.2)` clears it.
- Flashing pads 2 and 7 at different times (`at: 1.0` and `at: 5.0`): `expiredPads(now: 1.2)`
  returns `[2]` without mutating state (a following `advance(to: 1.2)` then clears pad 2 but pad 7
  stays flashing); `expiredPads(now: 5.2)` returns `[2, 7]` ascending regardless of flash order.
- Parameterless `flash(pad:)` (default `at: 0`) still flashes, and `unflash(pad:)` still clears
  immediately — including clearing a pad whose expiry is in the future, so a later `advance`
  leaves it unflashed.
- `advance(to:)` past multiple expiries at once clears every expired pad and leaves non-expired
  pads untouched.

## Done
