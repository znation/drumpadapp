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

## Done
