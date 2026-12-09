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

### Implement PadSession record-gesture integration (planned 2026-12-08 by the plan role)

**Goal.** Close the M4 pure-logic loop: a long-press record gesture on a pad, the captured
buffer committed as that pad's session override, and subsequent strikes of that pad playing the
override — with `PadSessionOutcome.voiceIsOverride` flipping to true. Today `RecordingSession`
exists and `VoicePool.setOverride` exists, but no entry joins the record gesture to the
PadSession spine: nothing outside `RecordingSession` mentions it.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift`:

- New surface: an owned `RecordingSession` (private), `func record(pad index: Int, at time:
  Double) -> RecordAction?` delegating to `RecordingSession.padDown(pad:at:)`,
  `func recordTick(now: Double) -> RecordAction?` delegating to `RecordingSession.tick(now:)`,
  and `func commitRecording(_ buffer: [Float], forPad pad: Int) throws` delegating to
  `RecordingSession.commit(_:forPad:to:)` with the session's own pool. Expose
  `var isRecording: Bool` (`state == .recording`) for UI gating.
- In `handle(_:from:)`: when the outcome pad is the currently recording pad
  (`RecordingSession.state == .recording(pad:)`), suppress the flash for that event (return
  nil) so the record gesture does not double as a trigger flash; once committed, `pool.hasOverride`
  already makes `voiceIsOverride` true with no further change.
- No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md`
(a new "PadSession record integration" section pinning the guarantees below to tests, per the
file's convention).

**Acceptance criteria.** Given a mapped PadSession:

1. `record(pad: 3, at: 0)` returns `.pendingLongPress(pad: 3)`; `recordTick(now: 0.7)` returns
   `.recordingStarted(pad: 3)`; `isRecording` is true and strikes of pad 3 in between return nil
   from `handle`.
2. After `commitRecording(buffer, forPad: 3)` with a valid buffer, `isRecording` is false, and
   the next strike of pad 3 returns an outcome with `voiceIsOverride == true`; a strike of
   another pad still reports `voiceIsOverride == false`.
3. `recordTick(now:)` past `RecordingSession.autoCapSeconds` returns `.stopped(pad:, reason:
   .autoCap)`, `isRecording` becomes false, and a following strike plays the kit voice
   (`voiceIsOverride == false`).
4. `commitRecording` with a buffer `VoicePool.setOverride` rejects (empty or non-finite
   samples) throws, leaves `isRecording` false, and the pad still plays its kit voice
   (`voiceIsOverride == false`).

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
