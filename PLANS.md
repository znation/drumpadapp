# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Implement SynthKit procedural drum kit (planned 2026-12-08 by the plan role)

**Goal.** Generate the app's entire default sound kit in code (PLAN.md §9): 16 procedural
one-shots — 8 drums and 8 fun/melodic sounds — as pure, unit-tested DSP in the existing
`DrumPadCore` package. Zero licensing, zero download, playable on first launch. This is the
sound source the later AudioEngine milestone plays; no AVFoundation import here — pure
`[Float]` buffers only, so it builds and tests with `swift test` on any machine.

**Approach.**
- Add `Sources/DrumPadCore/SynthKit.swift`:
  - `struct SynthSpec { let name: String; let duration: Double; let render: (Double) -> [Float] }`
    — `render` receives the sample rate and returns mono samples in −1…1.
  - `enum KitSound: CaseIterable, Sendable` with the 16 cases from PLAN.md §9: drums
    `kick, snare, closedHat, openHat, clap, tomLow, tomHigh, rim`; fun/melodic
    `xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip`.
    Each case carries its `SynthSpec` (name, duration, render closure).
  - `enum SynthKit { static func render(_ sound: KitSound, sampleRate: Double) -> [Float] }`
    — runs the spec's render closure; deterministic (no `Random` — use a small seeded
    `SplitMix64`-style PRNG inside the noise-based renders so tests are reproducible).
  - Every render ends with a short fade-out (last ~5 ms ramped to zero) so no one-shot clicks.
  - Durations: drums 0.1–0.5 s; `openHat` ~0.6 s; `thunder` ~1.5 s; melodic blips 0.2–0.8 s.
- Add `Tests/DrumPadCoreTests/SynthKitTests.swift` (XCTest).

**Files touched.**
- `Sources/DrumPadCore/SynthKit.swift` (new)
- `Tests/DrumPadCoreTests/SynthKitTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- `KitSound.allCases.count == 16`, and the 16 `name` values are distinct.
- For every case and sample rates 44100 and 48000: `render` returns exactly
  `Int(duration * sampleRate)` samples (±1), all finite, and every sample within −1.0…1.0.
- Every render's final 5 ms ramp monotonically to |sample| ≤ 0.01 (no click at the end).
- Every render's peak absolute sample ≥ 0.5 (audible, not near-silent).
- `kick` at 48 kHz: the dominant frequency of the first 20 ms (via a simple Goertzel or
  zero-crossing count in the test) is below 130 Hz and the render contains at least one
  sample with absolute value ≥ 0.9 (the click transient).
- Rendering the same sound twice returns byte-identical arrays (determinism).

### Implement MIDIService endpoint-discovery core as pure logic (planned 2026-12-08 by the plan role)

**Goal.** Build the MIDI layer's decision logic (PLAN.md §6 `MIDIService.swift`, §7 filtering and
port selection) as pure, unit-tested code in the existing `DrumPadCore` package — no CoreMIDI
import, so it builds and tests with `swift test` on any machine. The later app milestone wraps
CoreMIDI endpoints around this core; the discovery rules themselves are decided and tested here.

**Approach.**
- Add `Sources/DrumPadCore/MIDIService.swift`:
  - `struct MIDIEndpointInfo { let id: String; let name: String; let isSource: Bool }` — a
    value-type snapshot of one discovered endpoint (CoreMIDI object id rendered as String).
  - `struct MIDIConnection { let endpoint: MIDIEndpointInfo; let notes: [Int] }` — note numbers
    observed from one endpoint, deduplicated, ascending.
  - `final class EndpointRegistry` — tracks endpoints as they appear/disappear:
    - `func endpointAppeared(_ info: MIDIEndpointInfo)` / `func endpointDisappeared(id: String)`
      — reappearance of the same id updates in place; disappearing an unknown id is a no-op.
    - `func currentEndpoints() -> [MIDIEndpointInfo]` — stable order: first-seen order.
  - `enum PortSelector` — picks the endpoint(s) that carry pad notes (PLAN.md §7: "prefer the
    port that emits pad notes, else merge all"):
    - `static func select(from connections: [MIDIConnection]) -> [MIDIConnection]` — an
      endpoint qualifies when its deduplicated note set contains at least 16 distinct notes;
      if any qualify, return exactly those (first-seen order); if none qualify, return all
      connections (merged fallback); empty input returns empty.
  - `enum MIDIFilter` — turns raw events into pad-relevant ones (PLAN.md §7 filtering):
    - `static func isPadNote(_ event: PadEvent, mappedNotes: Set<Int>) -> Bool` — true only
      for note-on with velocity > 0 whose note is in `mappedNotes` (encoder CCs and function
      notes never reach here as `PadEvent`, but unmapped notes are dropped).
- Add `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (XCTest).
- Depends on `PadEvent` and `PadMapper` from the scaffold plan; if that plan has not merged
  when this one is claimed, implement it first in the same run (it is small: one struct).

**Files touched.**
- `Sources/DrumPadCore/MIDIService.swift` (new)
- `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- Registering endpoints A, B, C then removing B: `currentEndpoints()` returns A, C in that
  order; removing an unknown id changes nothing.
- `PortSelector.select` with connections carrying 16 distinct notes (A), 3 notes (B), and 16
  distinct notes (C) returns A and C only, in first-seen order.
- `PortSelector.select` with connections carrying 5 and 7 distinct notes returns both
  connections (merged fallback); empty input returns empty.
- `MIDIFilter.isPadNote` returns false for a velocity-0 event, false for a note not in
  `mappedNotes`, and true for a velocity-127 event whose note is in `mappedNotes`.

**Note (steward 2026-12-08) — queue vs. PLAN.md milestones.** Both planned entries are
milestone-independent pure-logic work: PadMapper (PLAN.md §7, M3) and SynthKit (PLAN.md §9,
part of M2). The queue is consistent with the brief — no drift found. But the queue is now
exhausted: nothing is planned for M0 (Xcode app shell, CoreMIDI discovery, real-hardware note
logging), M1 (AudioEngine), or M4 (recording), and M0's real-SMC-PAD hardware step needs the
user's device and cannot be planned as offline code. The plan role should add the next
milestone plan(s) — M1 AudioEngine is the natural next pure-logic candidate once DrumPadCore
exists — so the feature roles are not left idle after these two merge.

## Done
