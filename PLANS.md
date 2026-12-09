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

### Implement KitAssignment default kit layout and validation (planned 2026-12-08 by the plan role)

**Goal.** The pure-logic model of the app's kit layout (PLAN.md §6: the audio graph is keyed by
"a kit assignment `[Int: KitSound]` (pad index → kit sound, 0–15)"): a value type that owns the
pad→sound mapping, provides the default 16-sound layout from PLAN.md §9, and validates any
assignment before it is used. Today no module produces or checks a kit assignment — `KitSound`
exists (`SynthKit.swift`) but nothing maps pads to sounds. This is the input contract the waiting
VoicePool plan consumes, so it merges independently and in either order.

**Approach.**
- Add `Sources/DrumPadCore/KitAssignment.swift`:
  - `struct KitAssignment` — stores a `[Int: KitSound]` mapping. Value type.
    - `static var defaultKit` — the PLAN.md §9 default: pads 0–15 in reading order get
      `KitSound.allCases` in declaration order (kick, snare, closedHat, openHat, clap, tomLow,
      tomHigh, rim, xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip),
      so pad 0 = kick … pad 15 = animalBlip.
    - `init?(_ mapping: [Int: KitSound])` — nil when the mapping is invalid: any key outside
      0–15, or fewer than 16 entries (a pad with no sound cannot play).
    - `let mapping: [Int: KitSound]` — the stored pad→sound dictionary, readable by callers.
    - `func sound(forPad index: Int) -> KitSound?` — the pad's sound; nil for an index outside
      0–15 (defensive; a valid assignment covers all 16).
    - `func remapped(_ mapping: [Int: KitSound]) -> KitAssignment?` — returns a new assignment
      with the given entries applied on top of this one (models a future kit selector / v1.5 CC0
      pack); nil when the result would be invalid. The receiver is untouched.
  - `enum KitAssignmentError: Error` — `padOutOfRange(Int)`, `incomplete(count: Int)` — used by a
    throwing initializer `init(validating:)` that throws instead of returning nil, so callers can
    report which rule failed.
- Add `Tests/DrumPadCoreTests/KitAssignmentTests.swift`.

**Files touched.** `Sources/DrumPadCore/KitAssignment.swift` (new),
`Tests/DrumPadCoreTests/KitAssignmentTests.swift` (new).

**Acceptance criteria.**
- `KitAssignment.defaultKit.sound(forPad: 0)` is `.kick` and `sound(forPad: 15)` is
  `.animalBlip`; for every pad 0–15 the sound equals `KitSound.allCases[pad]`.
- `KitAssignment(mapping)` round trip: an assignment built from a valid `[Int: KitSound]` with
  exactly keys 0–15 returns that sound for every pad via `sound(forPad:)`.
- The nil initializer rejects a mapping missing any pad (15 entries), a mapping with a key of −1
  or 16, and an empty mapping; it accepts a full valid mapping.
- `init(validating:)` throws `incomplete(count: 15)` for a 15-entry mapping and `padOutOfRange(16)`
  for a mapping containing key 16 (checked even when the mapping also has 16 entries).
- `remapped([3: .laser])` on `defaultKit` returns an assignment whose pad 3 is `.laser` and every
  other pad is unchanged; `remapped([16: .laser])` returns nil; the original assignment still has
  `.clap` at pad 3 afterwards.
- `sound(forPad:)` returns nil for −1 and 16 on a valid assignment.

### Implement MIDI connection-status tracker as pure logic (planned 2026-12-08 by the plan role)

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
