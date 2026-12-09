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

### Implement per-endpoint note-collector core for auto-map discovery (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic collector that turns a stream of raw MIDI events per endpoint into
`MIDIConnection` values the existing discovery machinery can consume (PLAN.md §7 auto-map:
"collect the first 16 distinct pad note numbers from the device's note stream"; multi-port
"prefer the port that emits pad notes, else merge all"). `EndpointRegistry`, `PortSelector`, and
`MIDIFilter` already exist (`Sources/DrumPadCore/MIDIService.swift`) but nothing accumulates
observed notes per endpoint or feeds them to `PortSelector` — grep confirms no
`NoteCollector`/`EndpointNoteStore` symbol exists in Sources, Tests, PLANS.md, or PLANS-DONE.md.
No CoreMIDI import: builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/NoteCollector.swift`:
  - `final class NoteCollector` — observes events from one endpoint, keeping a deduplicated,
    ascending note set (exactly the `notes` field shape of `MIDIConnection`).
    - `init(endpoint: MIDIEndpointInfo)`.
    - `func observe(_ event: PadEvent)` — releases (velocity 0) are ignored; otherwise the note
      is added if not already present. Unbounded: the collector records every distinct struck
      note it sees — no 16-cap here (qualification at 16 notes is `PortSelector`'s rule, not the
      collector's).
    - `func connection() -> MIDIConnection` — a snapshot: the endpoint and its current notes.
  - `final class EndpointNoteStore` — one collector per endpoint id, in first-seen order.
    - `func observe(_ event: PadEvent, from info: MIDIEndpointInfo)` — lazily creates the
      collector for `info.id` on its first event and records the event; a reappearing id updates
      that collector's endpoint info in place, keeping its position.
    - `func connections() -> [MIDIConnection]` — snapshots in first-seen endpoint order.
- Add `Tests/DrumPadCoreTests/NoteCollectorTests.swift`.

**Files touched.** `Sources/DrumPadCore/NoteCollector.swift` (new),
`Tests/DrumPadCoreTests/NoteCollectorTests.swift` (new).

**Approach notes.** The store's output is `PortSelector.select(from:)`'s exact input type
(`[MIDIConnection]`), so the later app milestone wires `store.connections()` straight into
`PortSelector` and `PadMapper.observe` with no glue. `EndpointRegistry` (identity bookkeeping)
and the note store (event bookkeeping) stay separate; neither existing file is modified here.

**Acceptance criteria.**
- `NoteCollector(endpoint: info)` observing `PadEvent(note: 30, velocity: 100)` then
  `PadEvent(note: 12, velocity: 100)` gives `connection().notes == [12, 30]` (ascending, not
  arrival order).
- Observing the same note twice (any velocities) keeps one entry; observing a velocity-0 event
  changes nothing — `connection()` reflects only struck notes.
- `EndpointNoteStore`: events from endpoint A then B give
  `connections().map(\.endpoint.id) == ["A", "B"]` (first-seen order), each connection carrying
  only its own endpoint's notes.
- An event from A after B was added updates A's collector in place: A stays first, its endpoint
  info reflects the latest snapshot passed for that id, and B's notes are untouched.
- End-to-end with the existing machinery: a store fed 16 distinct notes from endpoint A and 3
  from endpoint B returns, through `PortSelector.select(from: store.connections())`, only A's
  connection; fed 5 and 7 distinct notes, both connections come back (merged fallback).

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

## Done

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


**Goal.** The pure-logic core of M1 (PLAN.md §6 audio graph, §11): a 16-pad voice pool that
resolves a `PadEvent` to "play pad N's sound at gain G", with session-only per-pad sound
overrides (PLAN.md §6 "session sample model", R5). No AVFoundation import — the pool works on
`[Float]` buffers from `SynthKit.render`, so it builds and tests with `swift test` on any
machine. The later AVFoundation `AudioEngine` milestone will feed real `AVAudioPlayerNode`s
from this logic; nothing here touches hardware.

**Approach.**
- Add `Sources/DrumPadCore/VoicePool.swift`:
  - `struct PadVoice` — one pad's current sound: the pad index and the mono `[Float]` buffer to
    play. Value type.
  - `final class VoicePool` — initialized with a sample rate and a kit assignment
    `[Int: KitSound]` (pad index → kit sound, 0–15). Preloads all 16 voices at init by calling
    `SynthKit.render(_:sampleRate:)` once per assigned sound (PLAN.md §6 "preloaded at launch").
    - `func voice(forPad index: Int) -> PadVoice?` — the pad's current voice: its session
      override if one is set, else the kit default. `nil` for an index outside 0–15 or a pad
      with no kit assignment.
    - `func setOverride(_ buffer: [Float], forPad index: Int) throws` — replaces the pad's sound
      for the session (PLAN.md §8: mono, peak-normalized to 1.0, capped at 8 s at the pool's
      sample rate). Throws `VoicePoolError` for an out-of-range pad, an empty buffer, or a
      buffer longer than the cap. The override is memory-only: a fresh `VoicePool` never sees it.
    - `func clearOverrides()` — restores every pad to its kit default (models relaunch).
    - `enum VoicePoolError: Error` — `padOutOfRange(Int)`, `emptyBuffer`, `bufferTooLong(samples: Int, cap: Int)`.
  - `struct Trigger` — the pool's output decision: `pad: Int` and `gain: Double`.
  - `func trigger(_ event: PadEvent, using mapper: PadMapper) -> Trigger?` — resolves an event:
    `nil` when the mapper returns no pad (unmapped note or velocity-0 release); otherwise
    `Trigger(pad: <pad>, gain: mapper.gain(for: event.velocity))`. The pool itself is not
    consulted for the gain — `PadMapper.gain(for:)` is the single velocity→gain mapping
    (PLAN.md §7).
- Add `Tests/DrumPadCoreTests/VoicePoolTests.swift`.

**Files touched.** `Sources/DrumPadCore/VoicePool.swift` (new),
`Tests/DrumPadCoreTests/VoicePoolTests.swift` (new).

**Acceptance criteria.**
- A `VoicePool` built at 48000 Hz with every pad assigned a distinct `KitSound` has, for each
  pad 0–15, a `voice(forPad:)` whose buffer equals `SynthKit.render(thatSound, sampleRate:
  48000.0)` element-for-element (preload verified without re-rendering by the caller).
- `voice(forPad:)` returns `nil` for indices −1 and 16, and for a pad the kit assignment does
  not cover.
- After `setOverride(buffer, forPad: 3)`, `voice(forPad: 3)` returns exactly that buffer while
  every other pad still returns its kit default; after `clearOverrides()`, pad 3 returns its kit
  default again.
- `setOverride` throws `padOutOfRange` for pad 16, `emptyBuffer` for `[]`, and
  `bufferTooLong` for a buffer of 8 s + 1 samples at the pool's sample rate; a buffer of exactly
  8 s is accepted.
- A successful `setOverride` peak-normalizes: the override's maximum absolute sample is 1.0
  (or within 1e-6), and no sample exceeds 1.0 in absolute value.
- `trigger(PadEvent(note: 7, velocity: 127), using: mapper)` with a mapper auto-mapped from
  notes 1–16 returns `Trigger(pad: 6, gain: 1.0)`; velocity 64 returns a gain in (0.3, 1.0);
  velocity 0 or an unmapped note returns `nil`.
- Overrides are session-only: a second `VoicePool` over the same kit assignment never observes
  the first pool's override.
