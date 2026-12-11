# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Remap learn lands silently: when a hardware note binds to a pad, the strike is consumed — `AppState.routedOutcome` returns a nil outcome (no playback, no flash) and `learningPad` goes nil with no `announcer` call — while the announcement seam speaks the learn arm ("Remap learn armed for Pad N") and stop but never the bind itself, so a blind grown-up who armed "Start remap" and struck the SMC-PAD gets no audible confirmation the note landed (the sheet's bindings list is read only when VoiceOver focus sits there; grep of AppState.swift's `announcer.announce` call sites finds none on the learn-bind path) (planned 2026-12-11 by the plan role)

**Goal.** Announce a successful learn-mode bind through the established `AccessibilityAnnouncer` seam — once per real bind, silent on echo copies, velocity-0 releases, and failed binds — the same shape as the merged connection-flip and mapping announcements.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `AccessibilityAnnouncement.learnBound(pad:)` — `static func learnBound(pad: Int) -> String { "Pad \(pad + 1) remapped" }` — 1-based pad naming matching `RootView.padAccessibilityLabel` and the sibling learn constants.
2. `Sources/DrumPadApp/AppState.swift`, `routedOutcome(_:from:)`: inside the `do` block, after `learningPad = nil` (so only when both `session.remap` and `remapStore.save` succeeded), call `announcer.announce(AccessibilityAnnouncement.learnBound(pad: pad))`. Placement keeps the `catch` path (bind refused: stays armed, plays nothing) and the pre-remap guards (velocity-0 release, invalid note) silent, and `routeStrike`'s dual-transport echo guard runs before `routedOutcome`, so an echo copy never announces. Update `routeStrike`'s doc comment ("consumes the strike — nil outcome, no playback, no flash") to say the bind now announces.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift` using the file's existing `RecordingAnnouncer`/`makeState` harness (its current tests arm/stop only — no existing expectation changes): arm pad 3, `feed(note:velocity:)` a valid note-on → announcements are `[learnArmed(pad: 3), learnBound(pad: 3)]` and `learningPad` is nil; a velocity-0 note-on while armed announces nothing; a second `stopLearning` after the bind (already disarmed) announces nothing; an echo case following `AppStateEchoGuardTests`' dual-endpoint pattern — two copies of the same note-on from different endpoints within `dualTransportEchoWindowSeconds` — yields exactly one `learnBound`; the file's wording test pins `learnBound(pad: 0)` to exactly "Pad 1 remapped".
4. `docs/invariants.md`: extend the "VoiceOver announcement seam" bullet with the learn-bind transition and its silence rules (echo copies, releases, and refused binds announce nothing). The in-flight mapping-complete sibling entry edits the same bullet — append the new clause, do not rewrite the bullet.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a recording announcer installed, arming remap learn on pad 3 and feeding one valid note-on yields exactly two announcements — `learnArmed(pad: 3)` then `learnBound(pad: 3)` ("Pad 4 remapped") — and `learningPad` is nil afterwards; a formatter that used 0-based pad names fails this.
2. A velocity-0 note-on while learn is armed, and any bind that hits the `catch` path, announce nothing — the announce-then-nothing split is by placement inside the `do` block after `learningPad = nil`.
3. An echo copy of the bound note (second endpoint within the echo window) produces no second `learnBound` — exactly one announcement per real bind.
4. The learn arm/stop, sweep, reset, restore, and connection announcements are unchanged, and `swift build` and the suite pass.
5. `docs/invariants.md`'s announcement-seam bullet names the learn-bind transition and its silence rules.

### A record abort discards the in-flight capture with no word to VoiceOver: the three abort paths (scene backgrounding via `DrumPadApp`'s phase check, an audio-interruption Began hook, and the merged disconnect-abort in `AppState.midiEndpointDisappeared`) all end on `AppState.abortRecordGesture()`, which discards the armed capture without committing — while the announcement seam speaks the record gesture's arm (`recordingArmed`: "Recording Pad N") and commit (`recordingCommitted`: "Pad N sound replaced") but never the abort (grep of the abort paths in `AppState.swift` finds no `announcer.announce`) — so a blind grown-up who armed a recording and whose SMC-PAD link then drops hears only "Controller disconnected" and never learns whether the recording was kept, the feedback half the disconnect-abort plan (PLANS-DONE, done 2026-12-11) deliberately left out (planned 2026-12-11 by the plan role)

**Goal.** Announce a record-gesture abort exactly once when a real armed capture is discarded — through the existing `AccessibilityAnnouncer` seam, same shape as the record arm/commit announcements — and stay silent on idle aborts, pending-candidate aborts, and too-short discards.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `static func recordAborted(pad: Int) -> String { "Recording Pad \(pad + 1) stopped — not saved" }` — 1-based pad naming matching `recordingArmed` and `RootView.padAccessibilityLabel`.
2. `Sources/DrumPadApp/AppState.swift`, `abortRecordGesture()`: capture `let abortedPad = recordingPad` BEFORE `await recording.abort()`, and after `refreshCountdownMirror()` announce `AccessibilityAnnouncement.recordAborted(pad: abortedPad)` when `abortedPad` is non-nil. The `recordingPad` mirror is non-nil only while the capture is armed — a pending long-press below the 0.6 s threshold keeps it nil (pinned by `testAbortClearsPendingCandidateWithoutPoisoningTheSession`) and idle keeps it nil (pinned by `testAbortOnIdleSessionIsANoOp`) — so those paths stay silent with no extra guard. All three callers inherit the announcement from the single hook; on a background abort the announcement fires while the app leaves the foreground and is typically not spoken — harmless, and it keeps one hook instead of caller-side duplication. Extend `abortRecordGesture()`'s doc comment to say the abort now announces the discarded pad. The too-short discard (`.stopped(reason: .tooShort)` on the release path) is untouched and stays silent — it is an intended discard, not an abort.
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`, on the existing `RecordKit`/`makeKit(announcer:)`/`longPress`/`FakeMic` harness (`RecordingAnnouncer` lives in `AppStateTestSupport.swift`; the existing abort tests keep the `SilentAnnouncer` default, so no existing expectation changes): with `RecordingAnnouncer` installed — (a) `longPress` then `abortRecordGesture()` yields exactly `[recordingArmed(pad: 3), recordAborted(pad: 3)]` and `recordingPad` nil; (b) a pending candidate (press + tick at 0.3 s, `recordingPad` nil) then abort announces nothing beyond what already fired; (c) an idle abort announces nothing; (d) the disconnect path — arm via `longPress`, then `midiEndpointDisappeared(id:)` with no endpoint remaining — produces `controllerDisconnected` and `recordAborted(pad: 3)` exactly once each (do not pin their relative order: the abort runs as a task while `sync()`'s connection-flip announcement is synchronous), and a disconnect with no gesture armed produces only `controllerDisconnected`.
4. `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`: extend `testAnnouncementWording` with `recordAborted(pad: 0)` pinned to exactly "Recording Pad 1 stopped — not saved".
5. `docs/invariants.md`: append a record-abort clause to the "VoiceOver announcement seam" bullet — the abort announces `recordAborted` once per real armed discard, silent on idle and pending-candidate aborts and on too-short discards. The in-flight learn-bind entry edits the SAME bullet — append the clause, do not rewrite the bullet. In the RecordingGesture/AppState abort area (the "A record gesture never outlives the foreground" guarantee from the disconnect-abort plan), note that the abort now announces the discarded pad.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a `RecordingAnnouncer` installed, arming a record on pad 3 and calling `abortRecordGesture()` yields exactly two announcements — `recordingArmed(pad: 3)` then `recordAborted(pad: 3)` ("Recording Pad 4 stopped — not saved") — and `recordingPad` is nil afterwards; a formatter that used 0-based pad names, or an announce placed before the discard completes, fails this.
2. An idle abort and a pending-candidate abort (below the 0.6 s threshold) announce nothing — the announce fires only when `recordingPad` was non-nil before the abort.
3. The disconnect path with an armed gesture announces `controllerDisconnected` and `recordAborted(pad: 3)` exactly once each; a disconnect with no gesture armed announces only `controllerDisconnected` — no `recordAborted`.
4. The record arm/commit announcements and the existing abort-behavior pins (`mic.stopCalls` counts, empty `replaceCalls`/`calls`, cleared countdown) are unchanged, and `swift build` and the suite pass.
5. `docs/invariants.md`'s announcement-seam bullet names the record-abort transition and its silence rules.

## Done
