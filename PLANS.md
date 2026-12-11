# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
