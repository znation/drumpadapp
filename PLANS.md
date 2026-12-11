# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A failed MIDI link start says so: the Connection section reports a refused CoreMIDI client/port and retries on foreground (planned 2026-12-11 by the plan role)

**Goal.** `MIDILink.start()` (Sources/DrumPadApp/MIDILink.swift) swallows both of its failure paths — a refused client creation and a refused input-port creation each just `return`, leaving the link inert; the method's doc comment states the design: "failures leave the link inert (the app still runs — the dot simply stays disconnected)". The user then sees the same zero-signal state as every connection problem — "Disconnected — Listening for pads… 0/16" forever, with nothing in the grown-ups sheet naming the cause — the swallow class this project has been eliminating (launch audio-degradation note, capture-failure row, restart-failure hook). This plan makes a MIDI link start failure observable and recoverable: the Connection section says why no controller can connect, and a foreground return retries the link so a transient system refusal recovers without an app restart.

**Approach.** Follow the established hook/flag/row pattern (`AudioInterruptionRecovery.onRestartFailure`, `AppState.audioDegraded`, `GrownUpsSheet.captureFailedRow`):

1. `MIDILink`: add `var onStartFailure: (@MainActor (Int) -> Void)?` (default nil) carrying the refused call's `OSStatus`, and a public read-only `var isLive: Bool { client != 0 }`. Fire the hook with the failing status in both failure paths of `start()` before returning (`start()` is already `@MainActor`, so the call is synchronous); update `start()`'s doc comment so it no longer claims the failure is signal-free.
2. `AppState`: add `@Published private(set) var midiStartFailed: Bool = false` beside `audioDegraded`, `func noteMIDIStartFailure()` (sets it; idempotent — the hook fires on every failed attempt), an internal `var midiRetry: (() -> Bool)?`, and `func retryMIDILink()`: a no-op unless the flag is set; when the retry closure returns true (the link is live again) the flag clears.
3. `DrumPadApp.swift` launch wiring: set `link.onStartFailure = { _ in state.noteMIDIStartFailure() }` and `state.midiRetry = { link.start(); return link.isLive }` BEFORE `link.start()` so a launch-time refusal is caught; `AppStateLaunch.sceneBecameActive()` gains `if state.midiStartFailed { state.retryMIDILink() }` beside its audio retry. `start()` stays idempotent (`guard client == 0`, and both failure paths leave the client ref at 0), so a successful link is never disturbed by the retry.
4. `GrownUpsSheet`: `static func midiStartFailedRow(midiStartFailed: Bool) -> String?` returning the exact pinned wording `"DrumPad could not start its MIDI system, so no controller can connect. DrumPad retries on the next foreground return."` when raised, nil otherwise; the Connection section renders it through `ReadoutRow` directly after the controller row and above the Bluetooth blocker row (root cause first).
5. Tests: `MIDILinkStartTests` — new `testClientCreationFailureFiresTheStartFailureHookWithTheClientStatus` and `testPortCreationFailureFiresTheStartFailureHookWithThePortStatus` on the existing recorder fake (the existing failure tests' assertions stay unmodified), plus `testIsLiveIsFalseAfterAFailedStartAndTrueAfterASuccessfulOne`. `AppStateLaunchTests` — `testSceneBecameActiveRetriesAMIDILinkThatFailedToStart`: extract the state from `launch.result`, then (a) `noteMIDIStartFailure()` + `midiRetry = { true }` + `sceneBecameActive()` clears the flag; (b) the flag set again with `midiRetry = { false }` survives the transition; (c) `retryMIDILink()` with the flag unset never calls the closure. `GrownUpsSheetWordingTests` — `testMIDIStartFailedRowOnlyWhenFlagRaised` pins the exact wording. The hook-wired-before-`start()` ordering is verified by reading the launch task (host tests inject no failing CoreMIDI backend), matching the read-verified scenePhase-glue pattern.
6. docs/invariants.md: the MIDILink section's "failures leave the link inert … the dot simply stays disconnected" bullet gains the report-and-retry guarantee naming the tests; the RootView + GrownUpsSheet + DrumPadApp section's Connection bullets gain the new row (renders only while the flag is raised, above the Bluetooth blocker row).

**Files touched.** Sources/DrumPadApp/MIDILink.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/DrumPadApp.swift, Sources/DrumPadApp/GrownUpsSheet.swift, Tests/DrumPadAppTests/MIDILinkStartTests.swift, Tests/DrumPadAppTests/AppStateLaunchTests.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. Given a fake backend that refuses client creation, `MIDILink.start()` fires `onStartFailure` once with that status and `isLive` reads false; given a refused port creation, the same with the port status, while the existing dispose-and-retryable guarantees hold unchanged; given both calls succeed, `isLive` reads true and the hook never fires.
2. Given `midiStartFailed` set and a retry closure returning true, `sceneBecameActive()` clears the flag; given the closure returns false, the flag stays set; given the flag is unset, the retry closure is never called.
3. Given the flag raised, the grown-ups sheet's Connection section shows the exact pinned wording above the Bluetooth blocker row; given it is not raised, no row renders and the existing Connection rows are unchanged.
4. A launch whose backend refuses creation reaches the flag through the hook wired before `start()` — verified by reading the launch task; the flag-setting and retry behavior themselves are pinned by criteria 1–2.
5. `swift build` and `swift test` pass; docs/invariants.md names the new guarantee and its pinning tests.


## Done
