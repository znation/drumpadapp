# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A preset/bank switch mid-session rebuilds the map from strike evidence instead of silencing the grid (planned 2026-12-11 by the plan role)

**Goal.** The SMC-PAD's note numbers vary by preset/bank (PLAN.md §4: 1–16 in one
preset, 101–116 in another; §13 rates this a High risk), and the brief demands the
mapping be number-agnostic with zero-config auto-map. Today a mid-session bank switch
kills the grid until relaunch: `PadMapper.observe` ignores every note once `isMapped`
is true (`Sources/DrumPadCore/PadMapper.swift`), and `PadSession.handle` step 2 drops
any strike whose note is not in the mapped set (`MIDIFilter.isPadNote` over the
selected connections' notes, `Sources/DrumPadCore/PadSession.swift`) — the child
strikes pads, nothing sounds, and the status line still says "Ready". Grep finds no
re-arm/rediscoverty path anywhere in `Sources/` or the archives: every finished plan
maps presets at first launch, none recovers a switch. Recovery under this plan is
evidence-based: the first strikes of the new bank are silent — indistinguishable from
stray notes — and once 16 distinct new-bank notes have been struck, the map rebuilds
itself from them. No relaunch, no grown-up action.

**Approach.** Core-only — no app-layer change. Two facts fix the design's shape.

1. The gate can never reject a strike from a live selected endpoint: `handle` step 1
   observes the note into the store *before* the gate is built from
   `store.liveConnections()`, so the note self-joins the gate set (pinned by the code
   comment in `testRemapRoutesStruckNoteToNewPad`). The reachable seam is the
   trigger-failure path: the note passes the gate, but `pool.trigger` returns nil
   because the mapper holds no binding — `VoicePool.trigger` returns nil for exactly
   that reason.
2. A single-strike trigger is impossible: the pinned
   `testEndpointCrossingQualificationAfterMappingJoinsGate` requires up to 10 distinct
   post-map unmapped strikes to leave the mapped session untouched, and
   `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue` requires the same for
   boundary notes 0/127. So the re-arm trigger is *evidence*: **16 distinct unmapped
   in-range notes from a single endpoint** — the whole grid gone silent — is the
   bank-switch signature. Below that count, stray notes are indistinguishable from a
   second controller's discovery and must not touch a working map.

1. `Sources/DrumPadCore/PadMapper.swift` — add `var hasManualBindings: Bool
   { !manuallyRemappedNotes.isEmpty }`. The reset seam is the existing
   `clearManualBindings()` (documented as returning the mapper to its freshly-
   constructed state); it is safe here because the caller gates on
   `!hasManualBindings`, so no manual bindings exist to discard.
2. `Sources/DrumPadCore/PadSession.swift` — add `private var bankSwitchEvidence:
   [String: Set<Int>] = [:]` keyed by endpoint id. In `handle`, replace the
   trigger-failure `guard … else { return nil }` with: when `!mapper.hasManualBindings`,
   insert the event's note into `bankSwitchEvidence[endpoint.id, default: []]`; if that
   set now holds `PadMapper.padCount` (16) distinct notes, re-map immediately —
   `mapper.clearManualBindings()`, then feed the evidence notes ascending through
   `mapper.observe(PadEvent(note: n, velocity: 100))` (the 16th observation runs
   `completeAutoMap`, so `isMapped` is true again), clear all evidence sets, and
   return nil (the triggering strike stays silent; the next strike triggers). A
   successful trigger clears that endpoint's evidence set — an old-bank note sounding
   is evidence against a switch. Releases and out-of-range notes never reach this path
   (step 2's velocity guard and the collector/gate drop them first), so they never
   count. A session holding manual bindings never accumulates evidence and never
   re-maps: a grown-up who remapped keeps their bindings through a bank switch and
   uses the sheet's "Reset remap" to recover — deliberately, because silently
   discarding a saved grown-ups configuration is worse than a silent grid an adult can
   fix.

The store is untouched: the old bank's notes stay in the endpoint's collector, and
after the re-map a strike of an old note fails the trigger and counts toward the next
evidence round — correct, since the old note is no longer bound. Recording state is
untouched: evidence accumulation and the re-map never read or write `recording`, and a
strike of the pad being recorded keeps returning nil via step 3b. `isMapped` is true
throughout evidence accumulation and after the re-map, so the status line never leaves
"Ready" and no app-layer file changes.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (a new bullet in the PadSession section: the evidence-based
bank-switch guarantee, naming the pinning tests). `Package.swift` untouched;
`DiscoveryState.swift` and every app-layer file are untouched (the status line follows
from `isMapped`, which never goes false under this design).

**Acceptance criteria.**

1. **A bank switch recovers the grid without a relaunch.** A session auto-mapped on
   notes 1…16 from endpoint A: strikes of 15 distinct unmapped notes (102…116,
   velocity 127) each return nil, and old note 5 still routes to pad 4 — the session
   never goes silent below the threshold. The 16th distinct unmapped strike (note 101)
   returns nil, and the session is now mapped from {101…116}: strike 101 routes to
   pad 0, strike 116 to pad 15, `isMapped` reads true, and a strike of old note 5
   returns nil. Pinned as a new `PadSessionTests` test (e.g.
   `testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch`).
2. **Evidence is per endpoint: a second controller's stray notes cannot wipe a working
   map.** A session mapped through the merged fallback (A supplies notes 1…9, B
   supplies 100…106; neither qualifies alone): post-map, A strikes 8 distinct unmapped
   notes (20…27) and B strikes 8 distinct unmapped notes (30…37) — every strike
   returns nil and no re-map happens: `isMapped` stays true, note 3 still routes to
   pad 2, note 100 still routes to pad 9. Pinned as a new test (e.g.
   `testStrayUnmappedStrikesFromTwoEndpointsNeverRemap`).
3. **Manual bindings block the re-map.** After `remap(note: 3, toPad: 7)`, 16 distinct
   unmapped strikes from endpoint A all return nil and nothing re-maps: `isMapped`
   stays true, note 3 still routes to pad 7, and note 5 still routes to its auto-mapped
   pad 4. Pinned as a new test (e.g. `testManualBindingsBlockBankSwitchRemap`).
4. Every existing discovery, mapping, remap, and record-lifecycle test passes
   unchanged — in particular `testEndpointCrossingQualificationAfterMappingJoinsGate`
   and `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue` — and `swift build`
   and `swift test` pass.
5. `docs/invariants.md`'s new PadSession bullet states the guarantee — 16 distinct
   unmapped in-range notes from one endpoint re-map the session from those notes; fewer
   than 16 never change a mapped session; a session with manual bindings never
   re-maps — and names the pinning tests from criteria 1–3.

### An accidental micro-recording is discarded, never committed as the pad's sound (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md §8's gesture arms recording after a 0.6 s hold, but nothing bounds how
long the recording itself must last: a press that releases 0.05–0.4 s after arming (a
0.65–1.0 s total hold) commits a sub-half-second buffer through `RecordingGesture.handle`'s
`.stopped` path, silently replacing that pad's kit sound with a click for the rest of the
session. That is exactly the "a child mashing pads cannot trigger [recording] accidentally"
premise of the brief (and of the 2026-12-08 padUp bugfix) — yet today an over-short armed
hold costs the child their pad sound, visible only in the grown-ups sheet's Recorded-pads
row. Grep finds no minimum-duration rule anywhere: `RecordingSession.stopRecording` accepts
any elapsed time on the manual path, and `VoicePool.setOverride` rejects only empty buffers.

**Approach.** A floor in the session, an explicit stop reason, and a discard in the gesture.

1. `Sources/DrumPadCore/RecordingSession.swift` — add
   `static let minimumRecordingDuration: Double = 0.5` beside `longPressThreshold` (0.6) and
   `autoCapSeconds` (8.0); add `case tooShort` to `StopReason`; restore the `at:` time
   parameter on `padUp` (`padUp(at time: Double)`) — it was dropped 2026-12-08 when
   release-ends-the-gesture landed (BUGS-FIXED.md), and the floor needs the release clock.
   In `padUp(at:)`'s `.recording` branch and `padDown(pad:at:)`'s `.recording` branch (which
   already takes `time`), compute `elapsed = time - recordingStartTime`: stop with
   `.stopped(pad:, reason: .tooShort)` when `elapsed < minimumRecordingDuration`, else
   `.manual`. The `tick` auto-cap path is unchanged (8 s ≥ any floor, so it can never be
   `.tooShort`); both manual paths still end the recording and return to `.idle` as today.
2. `Sources/DrumPadCore/PadSession.swift` — `release()` becomes `release(at time: Double)`
   passing through to `recording.padUp(at:)`; update its doc comment. Strike routing is
   untouched: the pad-down strike already sounded at note-on while the session was `.idle`,
   so a discarded hold has played its kit sound before the gesture ends.
3. `Sources/DrumPadApp/RecordingGesture.swift` — `release()` and `abort()` pass their
   injected `now()` to `session.release(at:)`; `handle`'s `.stopped(let pad, let reason)`
   branch keeps the existing mirror-clear + mic-stop flow but for `.tooShort` skips the
   commit: disarm `captureArmed`, `try? await mic.stop()` (finalizes and deletes the capture
   file as `abort` does), republish `session.recordingPad`, and return — no
   `applyRecordingOverride`/`onOverrideCommit`, and no `onCaptureFailure`: a discard is
   intended, not a capture failure. The `.manual`/`.autoCap` commit path is unchanged.

No new user-facing text: the red pulse and countdown already show while armed, and their
absence after an early release reads as "nothing recorded" while the pad keeps its kit
sound; the Recorded-pads row simply never sees the micro-recording.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadCoreTests/RecordingSessionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (mechanical `padUp(at:)`/`release(at:)`
call-site updates preserving existing expectations),
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md` (RecordingSession
section bullet plus the RecordingGesture app-seam bullet).

**Acceptance criteria.**

1. **A too-short manual stop reports the explicit reason and still ends the recording.**
   A session armed on pad 3 (padDown at 0, tick at 0.6): `padUp(at: 1.0)` returns
   `.stopped(pad: 3, reason: .tooShort)` and the state reads `.idle`; a second-finger press
   mid-recording (`padDown(pad: 5, at: 0.9)`) returns `.tooShort` the same way;
   `padUp(at: 1.1)` (elapsed exactly 0.5) returns `.stopped(pad: 3, reason: .manual)`;
   the 8 s auto-cap still returns `.autoCap`. Pinned as new `RecordingSessionTests` tests.
2. **The app layer discards the buffer without committing.** With the fake mic returning a
   non-nil buffer and an injected clock: press at t, arm at t+0.6, release at t+1.0 →
   `mic.stop()` runs, `onOverrideCommit` never fires, `recordedPads` stays empty, and the
   pad's voice buffer is unchanged; the same gesture releasing at t+1.2 commits exactly as
   the existing pins show. Pinned as new `AppStateRecordTests` cases.
3. **Existing release, commit, abort, and interruption behavior is unchanged** — every
   current RecordingSessionTests, PadSession record-integration, and abort/interruption
   test passes with only mechanical `at:` call-site additions, each time chosen so the
   existing expectation holds (a release that previously returned `.manual` passes a time at
   least `minimumRecordingDuration` after arming).
4. `swift build` and `swift test` pass.
5. `docs/invariants.md` states the guarantee — a manual stop less than
   `minimumRecordingDuration` (0.5 s from arming) discards the capture as `.tooShort` and
   never commits an override; the auto-cap path is never `.tooShort`; a discard is silent
   (no capture-failure surfacing) — and names the pinning tests from criteria 1–2.

## Done
