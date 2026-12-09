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

### Implement endpoint-lifecycle integration into the PadSession spine (planned 2026-12-08 by the plan role)

**Goal.** Join the pure-logic endpoint lifecycle types — `ConnectionTracker` (status for the
connection status dot, PLAN.md §7), `EndpointRegistry`, `NoteCollector`/`EndpointNoteStore`, and
`RecordingSession.padUp` — to the PadSession spine, so one event surface drives connection
status, mapping, triggering, and the record gesture's release leg. Today the spine owns only the
private `EndpointNoteStore`; `ConnectionTracker`, `EndpointRegistry`, and `RecordingSession.padUp`
have no caller in Sources outside their own tests (grep verified), and no Planned or Done entry covers it.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift`:

- Owned surface (private): `ConnectionTracker`, `EndpointRegistry`, `RecordingSession`.
- `func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool` — feeds
  `tracker.endpointAppeared(info)` and `registry.endpointAppeared(info)`; returns the tracker's
  changed flag.
- `func endpointDisappeared(id: String) -> Bool` — feeds `tracker.endpointDisappeared(id:)` and
  `registry.endpointDisappeared(id:)`; returns the tracker's changed flag. Endpoints seen by the
  internal note store are kept: discovery history survives a transient disconnect (`NoteCollector`
  has no removal path), and `flashingPads` is untouched
  (flash expiry is time-driven, not endpoint-driven).
- `func release() -> RecordAction?` — delegates to
  `RecordingSession.padUp()` (which tracks the candidate pad internally, so no pad argument),
  closing the release leg of the in-flight record-gesture integration
  entry. No change to `handle`.
- `var connectionStatus: ConnectionStatus` — `tracker.status`, for the status dot.
- No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (a new "PadSession endpoint
lifecycle" section pinning the guarantees below to tests, per the file's convention).

**Acceptance criteria.** Given a mapped PadSession (fed through a full discovery first):

1. A fresh PadSession reports `connectionStatus == .disconnected`; after
   `endpointAppeared(infoA)` it reports `.connected`, and the call returns `true` (status
   changed).
2. `endpointAppeared(infoB)` returns `false` (status did not change); `endpointDisappeared(id:
   infoA.id)` returns `false` (one endpoint still registered); `endpointDisappeared(id: infoB.id)`
   returns `true` and `connectionStatus` is `.disconnected` again.
3. After disconnecting then re-appearing (`endpointAppeared(infoB)` again), strikes of the
   previously discovered notes still return outcomes — discovery history survived the transient
   disconnect — and the outcome's pad/gain/`voiceIsOverride` match a strike of the same note on a
   session that never disconnected.
4. `endpointDisappeared(id:)` with an unknown id returns `false`, changes nothing, and a following
   strike still returns its normal outcome.
5. With a recording armed or running (via the record-gesture entry's `record(pad:at:)` /
   `recordTick(now:)`), `release()` returns `RecordingSession`'s action —
   `.cancelled` for a pending candidate, `.stopped(pad:, reason: .manual)` mid-recording — and
   `isRecording` becomes false.

## Done
