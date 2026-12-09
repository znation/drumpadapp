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

### Implement MIDI connection-status tracker as pure logic (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic core of the connection status dot (PLAN.md §7 "Connection UI: status
dot (connected/disconnected)"): a tracker that turns endpoint appear/disappear events into a
connected/disconnected status and reports when the status changes. `EndpointRegistry` already
tracks endpoints (`Sources/DrumPadCore/MIDIService.swift`) but nothing derives a connection
status from it — grep confirms no `ConnectionState`/`isConnected`/`ConnectionStatus` symbol
exists in Sources, Tests, PLANS.md, or PLANS-DONE.md. No CoreMIDI import: the tracker works on
the existing `MIDIEndpointInfo` value type, so it builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/MIDIConnectionState.swift`:
  - `enum ConnectionStatus: Equatable` — `disconnected`, `connected`.
  - `final class ConnectionTracker` — owns an `EndpointRegistry` internally.
    - `var status: ConnectionStatus` — `connected` when at least one endpoint is registered,
      `disconnected` when none are.
    - `func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool` — registers the endpoint and
      returns whether `status` changed as a result (true only on the first endpoint, i.e.
      disconnected → connected).
    - `func endpointDisappeared(id: String) -> Bool` — removes the endpoint and returns whether
      `status` changed (true only when the last endpoint leaves, i.e. connected → disconnected;
      false when other endpoints remain or the id was unknown).
- Add `Tests/DrumPadCoreTests/MIDIConnectionStateTests.swift`.

**Files touched.** `Sources/DrumPadCore/MIDIConnectionState.swift` (new),
`Tests/DrumPadCoreTests/MIDIConnectionStateTests.swift` (new).

**Approach notes.** The tracker delegates endpoint bookkeeping to `EndpointRegistry` (first-seen
order, in-place updates) rather than duplicating it; only the status derivation is new. The
later SwiftUI milestone renders `status` as the dot; nothing here touches UI or CoreMIDI.

**Acceptance criteria.**
- A fresh `ConnectionTracker` has `status == .disconnected`.
- `endpointAppeared(infoA)` returns `true` and `status` becomes `.connected`; a second
  `endpointAppeared(infoB)` returns `false` and status stays `.connected`.
- `endpointDisappeared(id: infoA.id)` returns `false` while infoB is still registered and status
  stays `.connected`; `endpointDisappeared(id: infoB.id)` then returns `true` and status becomes
  `.disconnected`.
- `endpointDisappeared(id: "unknown")` returns `false` and leaves status unchanged, both when
  connected and when disconnected.
- After disconnect, `endpointAppeared(infoA)` again returns `true` and status returns to
  `.connected` (reconnect works).

### Implement RecordingSession pure-logic record-gesture state machine (planned 2026-12-08 by the plan role)

**Goal.** The pure-logic core of M4 (PLAN.md §8 "Recording"): a state machine that turns pad
press/release events into the record lifecycle — long-press (~0.6 s) arms recording (red pulse),
long-press again or the 8 s auto-cap stops it — and commits the captured buffer as a session
override. No AVFoundation: the captured samples arrive as a `[Float]` buffer and the commit
delegates to the existing `VoicePool.setOverride` (`Sources/DrumPadCore/VoicePool.swift`), which
already enforces pad range, empty-buffer and 8 s-cap validation and peak normalization. Grep
confirms no `RecordingSession`/`longPress`/`armed` symbol exists in Sources, Tests, PLANS.md,
PLANS-DONE.md, or BUGS.md, and no planned or done entry covers the gesture state machine
(PLANS-DONE.md mentions M4 only in passing). So it builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/RecordingSession.swift`:
  - `enum RecordState: Equatable` — `idle`, `recording(pad: Int)`. (§8's "recording arms (red
    pulse)" is the recording state itself; the UI renders it as the red pulse.)
  - `final class RecordingSession` — pure time-in logic: the caller supplies elapsed seconds,
    the class owns no timers.
    - `private(set) var state: RecordState` — starts `.idle`.
    - `func padDown(pad: Int, at time: Double) -> RecordAction?` — a press during `idle` starts a
      candidate long-press (remembering the pad and the press time) and returns
      `.pendingLongPress(pad:)`; a press during `recording` stops it (the "long-press again" stop
      gesture of §8 — any press stops, which is the child-proof reading of "no mode toggle to
      forget") and returns `.stopped(pad:, reason: .manual)`. One recording at a time: a press on
      any pad while recording stops the current one rather than starting a new candidate.
    - `func padUp(at time: Double) -> RecordAction?` — a release before the 0.6 s
      long-press threshold cancels the candidate and returns `.cancelled` (a short tap must never
      start recording — the child-proofing of §8); with no candidate, no-op (`nil`).
    - `func tick(now: Double) -> RecordAction?` — called with the current elapsed time; returns
      `.recordingStarted(pad:)` once the candidate long-press has been held for `longPressThreshold`
      (0.6 s from the press time) and state becomes `.recording(pad)`; once recording, returns
      `.stopped(pad:, reason: .autoCap)` and state returns to `.idle` when the recording reaches
      `autoCapSeconds` (8 s) past its start; otherwise `nil`.
    - `func commit(_ buffer: [Float], forPad pad: Int, to pool: VoicePool) throws` — ends the
      current recording (state back to `.idle`) and calls `pool.setOverride(buffer, forPad: pad)`,
      propagating its `VoicePoolError` (pad range, empty buffer, 8 s cap). The recording ends even
      when the commit throws.
    - `enum RecordAction: Equatable` — `pendingLongPress(pad: Int)`, `recordingStarted(pad: Int)`,
      `cancelled`, `stopped(pad: Int, reason: StopReason)`; `enum StopReason: Equatable` —
      `manual`, `autoCap`.
  - Constants `longPressThreshold: Double = 0.6` and `autoCapSeconds: Double = 8.0` as static
    lets on `RecordingSession`, matching PLAN.md §8.
- Add `Tests/DrumPadCoreTests/RecordingSessionTests.swift`.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift` (new),
`Tests/DrumPadCoreTests/RecordingSessionTests.swift` (new).

**Approach notes.** The session holds no `VoicePool` of its own — `commit` receives the pool as a
parameter so validation and normalization stay in `VoicePool.setOverride` (one home for the 8 s
contract). Timing is injected via `at:`/`now:` arguments so tests are deterministic with no
sleeps. The later AVFoundation milestone drives these same transitions from `UILongPressGesture`
and an `AVAudioEngine` input tap; nothing here touches UI or hardware.

**Acceptance criteria.**
- A fresh `RecordingSession` has `state == .idle`.
- `padDown(pad: 3, at: 0)` returns `.pendingLongPress(pad: 3)`; `padUp(at: 0.3)` returns
  `.cancelled` and `state` stays `.idle` (a short tap never starts recording); `padUp` with no
  candidate returns `nil`.
- `padDown(pad: 3, at: 0)` then `tick(now: 0.59)` returns `nil` and `state` stays `.idle`;
  `tick(now: 0.6)` returns `.recordingStarted(pad: 3)` and `state` becomes `.recording(pad: 3)`;
  further ticks before the cap return `nil`.
- Recording started at 0: `tick(now: 7.9)` returns `nil`; `tick(now: 8.0)` returns
  `.stopped(pad: 3, reason: .autoCap)` and `state` returns to `.idle`.
- While `recording(pad: 3)`, `padDown(pad: 7, at: t)` returns `.stopped(pad: 3, reason: .manual)`
  and `state` returns to `.idle` (a press on any pad stops the current recording; it does not
  start a new candidate).
- `padDown(pad: 5, at: 0)` then `tick(now: 0.6)` records pad 5 (a candidate on a different pad
  after a cancelled candidate starts cleanly).
- `commit(buffer, forPad: 3, to: pool)` while recording pad 3, on a pool whose pad 3 has a kit
  default: `state` is `.idle` afterward and `pool.voice(forPad: 3)` returns the normalized
  buffer; `commit([], forPad: 3, to: pool)` throws `VoicePoolError.emptyBuffer` and still leaves
  `state` `.idle` (the recording ends even when the commit throws).

### Implement per-endpoint note-collector core for auto-map discovery (planned 2026-12-08 by the plan role)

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

## Done

### Implement VoicePool pure-logic voice pool and session overrides (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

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
