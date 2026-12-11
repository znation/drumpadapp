# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A preset/bank switch mid-session re-arms auto-map instead of silencing the grid (planned 2026-12-11 by the plan role)

**Needs review 2026-12-11 by feature: plan defect — (1) the step-3 re-arm seam is unreachable: `PadSession.handle` step 1 records the strike in the store before the gate runs, so a valid in-range strike from a live, selected endpoint always self-passes `MIDIFilter.isPadNote` (pinned by the code comment in `testRemapRoutesStruckNoteToNewPad`); on the plan's own bank-switch scenario the gate never rejects, `isMapped` stays true, and the grid stays silent — the exact bug the plan fixes. The working seam is the trigger-failure path (gate passes, `pool.trigger` returns nil because the mapper holds no binding). (2) AC 1 and AC 5 are mutually exclusive: AC 1 pins that ONE valid unmapped strike (note 20) flips `isMapped` to false, while the existing pinned test `testEndpointCrossingQualificationAfterMappingJoinsGate` requires post-map strikes of unmapped in-range notes (endpoint B's 107…115 — the mechanism by which B crosses the qualification threshold) to leave the mapped session untouched; verified by implementation attempt on 2026-12-11: with re-arm on the trigger-failure path, that test fails at the crossing loop's first unmapped strike (and `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue` fails on its boundary-note 0/127 strikes, same category). No single-strike re-arm trigger can satisfy both criteria; the trigger needs redesign (e.g. evidence beyond one strike, or a narrower bank-switch signature), which is the plan role's call.

**Goal.** The SMC-PAD's note numbers vary by preset/bank (PLAN.md §4: 1–16 in one
preset, 101–116 in another; §13 rates this a High risk), and the brief demands the
mapping be number-agnostic with zero-config auto-map. Today a mid-session bank switch
kills the grid until relaunch: `PadMapper.observe` ignores every note once
`isMapped` is true (`Sources/DrumPadCore/PadMapper.swift`), and `PadSession.handle`
step 2 drops any strike whose note is not in the mapped set (`MIDIFilter.isPadNote`
over the selected connections' notes, `Sources/DrumPadCore/PadSession.swift`) — the
child strikes pads, nothing sounds, and the status line still says "Ready". Grep finds
no re-arm/rediscoverty path anywhere in `Sources/` or the archives: every finished
plan maps presets at first launch, none recovers a switch.

**Approach.** Core-only — no app-layer change. The existing status-line mirror
(`AppState.isMapped`/`autoMapObservedCount` in `sync()`, `RootView.statusText`) already
flips back to "Listening for pads… n/16" whenever the session is unmapped, so recovery
is visible for free once the session re-enters discovery.

1. `Sources/DrumPadCore/PadMapper.swift` — add a re-arm seam: a `hasManualBindings:
   Bool` computed property (`!manuallyRemappedNotes.isEmpty`) and a
   `rearmForRediscoverty()` that clears `padForNote`, `noteForPad`, `observedNotes`,
   and sets `isMapped = false` (it must only ever run when there are no manual
   bindings — document that precondition; the caller gates on `hasManualBindings`).
2. `Sources/DrumPadCore/DiscoveryState.swift` — add `EndpointNoteStore.clearNotes(id:
   String)` clearing one collector's `notes` set while keeping the collector, its
   endpoint info, and its live marking (the reappearance-keeps-collector guarantee is
   untouched; only the stale bank's notes go).
3. `Sources/DrumPadCore/PadSession.swift` — in `handle`, on the path where the event
   was a strike (`velocity > 0`) with a valid in-range note that `MIDIFilter.isPadNote`
   rejects, while the mapper was mapped when the call started and
   `!mapper.hasManualBindings`: re-arm — call `store.clearNotes(id:)` for the event's
   endpoint, `mapper.rearmForRediscoverty()`, then `store.observe(event, from: endpoint)`
   again so the triggering strike occupies the first discovery slot — and return nil
   (discovery semantics: nothing triggers until mapping re-completes). Any other
   rejected note (release, out-of-range, or a session holding manual bindings) keeps
   today's silent drop. A grown-up who remapped keeps their bindings through a bank
   switch and must use the sheet's "Reset remap" to recover — deliberately, because
   silently discarding a saved grown-ups configuration is worse than a silent grid an
   adult can fix. `feedMapperUntilMapped()` then re-collects the new bank's notes as
   they are struck; the old notes are gone from the store, so the re-map cannot mix
   banks. A bank switch during an in-flight record gesture does not touch recording
   state — the gesture commits normally.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/DiscoveryState.swift`, `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (a new bullet in
the PadSession section: a bank switch re-arms discovery only for manual-binding-free
sessions, naming the pinning tests). `Package.swift` untouched; no app-layer file is
edited (the status line follows from the existing mirror).

**Acceptance criteria.**

1. **A bank switch recovers the grid.** A session auto-mapped on notes 1…16: a strike
   of note 20 (velocity 127) returns nil, `isMapped` flips to false, and
   `autoMapObservedCount` reads 1 (the triggering strike occupies the first slot).
   Strikes of the old notes (e.g. 5) now return nil. Strikes of 101…115 (15 more
   distinct notes) complete the re-map on the 16th distinct note; then strike 101
   routes to pad 1 and strike 115 to pad 15 (ascending order over [20, 101…115]:
   20→pad 0), and `isMapped` reads true again. Pinned as a new
   `PadSessionTests` test (e.g. `testBankSwitchStrikeReArmsDiscoveryAndReMapCompletes`).
2. **Manual bindings survive a bank switch.** After `remap(note: 3, toPad: 7)`, a
   strike of unmapped note 20 returns nil but does NOT re-arm: `isMapped` stays true,
   note 3 still routes to pad 7, and note 5 still routes to its auto-mapped pad.
   Pinned as a new test (e.g. `testBankSwitchDoesNotRearmWhenManualBindingsExist`).
3. **Only real strikes re-arm.** A velocity-0 release of note 20 and an out-of-range
   note 200 leave a mapped session untouched: `isMapped` stays true and old-note
   strikes still route (the existing release/out-of-range guards keep holding).
   Pinned as a new test (e.g. `testReleaseAndOutOfRangeNotesNeverRearm`).
4. **The switch clears only the triggering endpoint's stale notes.** With two
   endpoints observed, a re-arm strike from endpoint A empties A's collector except
   the re-observed triggering note, while endpoint B's collector still holds its
   notes (asserted through the store's `connections()`/`liveConnections()` surface in
   a core test). Pinned as a new test (e.g. `testRearmClearsOnlyTriggeringEndpointNotes`).
5. Every existing discovery, mapping, remap, and record-lifecycle test passes
   unchanged, and `swift build` and `swift test` pass.
6. `docs/invariants.md`'s new PadSession bullet states the re-arm guarantee and names
   the pinning tests from criteria 1–4.

### The audio engine comes back when the app returns to the foreground (planned 2026-12-11 by the plan role)

**Goal.** iOS suspends the app on backgrounding, and without an audio background mode
the system stops `AVAudioEngine` — but nothing restarts it on the way back. The only
restart callers are the interruption/route-change recovery (`SystemAudioInterruptionRecovery`
→ `AudioPlayback.restartIfStopped()`, `Sources/DrumPadApp/AudioPlayback.swift`), which
fires on an ENDED interruption with `.shouldResume` or a configuration change — a plain
multitasking switch, a swipe-up to the home screen, or a notification glance posts no
interruption notification. Result: after any backgrounding that was not an interruption,
the engine stays stopped for the rest of the session — the child strikes pads, the
on-screen pads flash, and nothing sounds, until relaunch. The codebase already lives on
the premise that a stopped engine needs a manual restart (that is exactly what
`restartIfStopped()` is for, and what the interruption path calls), and the foreground
re-arm seam exists one layer over: `AppStateLaunch.sceneBecameActive()`
(`Sources/DrumPadApp/DrumPadApp.swift`) is already invoked on every `.active` scene
transition (via the `ScreenAwakeRearm` modifier) to re-arm the idle timer, because iOS
resets that too on backgrounding — the audio engine is the same class of OS-reset state
and is the one thing that transition does not re-arm. The brief's core experience ("a
child strikes hardware pads; sounds play") must survive a backgrounding detour.

**Approach.** App-only; no new seam, no new observer — extend the existing foreground
re-arm. `restartIfStopped()` is already a guarded no-op while the engine runs (pinned by
`AudioPlaybackTests`), so re-arming on every `.active` transition is safe whether or not
the engine stopped: a Control-Center pull with audio still running changes nothing.

1. `Sources/DrumPadApp/AppState.swift` — expose the playback for the restart and add
   the restart entry point: change `private var audio: PadAudio` to `var audio: PadAudio`
   (internal, matching `audioInterruptionRecovery`, which is already an internal `var`)
   and add `func restartAudioIfStopped()` that calls
   `(audio as? AudioPlaybackRestarting)?.restartIfStopped()`. The conditional cast keeps
   the default `SilentAudio` backend (and any test fake that is not restartable) a safe
   no-op, and the guard lives in `AudioPlayback.restartIfStopped` — this plan adds no
   second start path and never double-starts a running engine.
2. `Sources/DrumPadApp/DrumPadApp.swift` — in `sceneBecameActive()`, after the existing
   success guard, also re-arm the engine: `if case .success(let state) = result {
   state.restartAudioIfStopped() }` (restructured so the same guard yields the state for
   both re-arms; a failed launch still touches nothing). Update the `sceneBecameActive()`
   and `ScreenAwakeRearm` doc comments: the transition now re-arms everything the OS
   resets on backgrounding — the idle timer and, when stopped, the audio engine.
3. `Tests/DrumPadAppTests/AppStateLaunchTests.swift` — pin the re-arm with a fake that
   conforms to `PadAudio` + `AudioPlaybackRestarting` and counts `restartIfStopped()`
   calls (the existing `FakePlayback` pattern in `AudioInterruptionRecoveryTests.swift`):
   (a) after a successful launch, set `state.audio` to the fake, call
   `launch.sceneBecameActive()` — the fake records exactly one restart and
   `fake.keptAwakeCalls` still grows (the existing idle-timer re-arm tests keep passing
   unchanged); (b) a failed launch (`sampleRate: 0`) touches neither the idle timer nor
   any restart; (c) a direct `AppState` built with the default `SilentAudio` (which does
   not conform to `AudioPlaybackRestarting`) survives `restartAudioIfStopped()` with no
   crash and no effect.
4. `docs/invariants.md` — extend the Screen-awake seam bullet ("re-arms it on every
   `.active` scene transition") to state that the same transition also restarts a stopped
   audio engine via `restartAudioIfStopped()` (a no-op while running, and on non-restartable
   backends), naming the new tests.

**Files touched.** `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateLaunchTests.swift`, `docs/invariants.md`. No core change;
`AudioPlayback.swift` and `AudioInterruptionRecovery.swift` untouched (the in-flight
interruption plan owns the latter — this plan must not edit it).

**Acceptance criteria.**

1. Given an `AppState` whose `audio` is a fake conforming to `AudioPlaybackRestarting`,
   `state.restartAudioIfStopped()` invokes that fake's `restartIfStopped()` exactly once;
   given the default `SilentAudio` backend, the call is a safe no-op (no crash, nothing
   observable). Pinned as a new test in `AppStateLaunchTests`.
2. Given a successful launch, replacing the launched state's `audio` with the counting
   fake and calling `launch.sceneBecameActive()` records exactly one restart while the
   idle-timer re-arm still happens (`keptAwakeCalls` grows by one). Given a failed
   launch, `sceneBecameActive()` records no restart and no idle-timer call. Pinned as new
   tests in `AppStateLaunchTests` (the existing sceneBecameActive tests pass unchanged).
3. A running engine is never double-started: this plan adds no `start()` call of its own;
   the only path is the already-pinned `restartIfStopped()` guard (existing
   `AudioPlaybackTests` keep passing, and no new call site bypasses it).
4. `docs/invariants.md`'s extended bullet states the foreground re-arm guarantee and
   names the pinning tests, and `swift build` passes.

### Auto-map shortfall read-out: the grown-ups Remap section says how many pads were detected and points at manual remap (planned 2026-12-11 by the plan role)

**Goal.** The brief makes manual remap the backup for auto-map (README brief: "auto-map
the distinct incoming notes in order, with manual remap as backup"; PLAN.md §7). Today
the only signal that auto-map has not completed is the top-bar status line ("Listening
for pads… N/16", `RootView.statusText`), and when a controller's preset emits fewer
than 16 distinct pad-range notes the count stalls forever: `PadMapper.observe`
(`Sources/DrumPadCore/PadMapper.swift`) only completes at 16 distinct notes, so the
grid never reaches "Ready" and the grown-up gets no in-sheet guidance that striking
every pad will not finish discovery or that "Start remap" is the way forward. The
Remap section (`Sources/DrumPadApp/GrownUpsSheet.swift`) currently shows only the
"Start remap" / "Reset remap" long-press rows — no read-out of discovery progress.

**Approach.** App-layer only; no core change and no new AppState surface —
`AppState.isMapped` and `AppState.autoMapObservedCount` are already `@Published`
mirrors kept in `sync()` (`Sources/DrumPadApp/AppState.swift`) and already feed
`RootView.statusText`, so the sheet reads the same mirrors.

1. `Sources/DrumPadApp/GrownUpsSheet.swift` — add a pure static read-out following
   the existing wording-statics pattern (`remapRowTitle`, `controllerRow`,
   `recordedPadsRow`): `static func remapShortfallRow(isMapped: Bool,
   observedCount: Int) -> String?` returning nil when `isMapped` is true, and
   otherwise `"Detected \(observedCount) of \(PadLayout.padRange.count) pads — strike
   every pad on the controller, or hold \"Start remap\" to bind pads manually."`
   (16 comes from `PadLayout.padRange.count`, as in `RootView.statusText`; never a
   fresh literal). In the Remap section, render it as a plain tap-free `Text` row
   above the "Start remap" row when non-nil — same harmlessness class as the
   Recordings blocked row: a read-out, no gesture, nothing persisted.
2. `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the static's
   wording (see criteria).
3. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section with the new row's guarantee and its pinning test.

No design question is left open: the row shows whenever the session is unmapped
(including before any controller connects — "Detected 0 of 16 pads…" doubles as
setup guidance), hides the moment auto-map completes, and changes nothing else —
the status line, learn-mode flow, and persistence are untouched.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With the session unmapped and 3 distinct notes observed, the Remap section shows
   the tap-free row reading exactly "Detected 3 of 16 pads — strike every pad on the
   controller, or hold \"Start remap\" to bind pads manually." Pinned as static tests
   on `remapShortfallRow(isMapped: false, observedCount: 3)` (and 0, 15).
2. `remapShortfallRow(isMapped: true, observedCount: 16)` returns nil, and the sheet
   renders no shortfall row once the session is mapped. Pinned as a static test.
3. The row is a `Text` read-out with no tap or long-press handler: opening it changes
   no state — no binding, no persistence write (the sheet's state-mutating rows keep
   their existing long-press gates unchanged; asserted by the existing
   `GrownUpsSheetWordingTests` and AppState tests passing unmodified).
4. The status line is unchanged: `RootViewStatusTests` passes unmodified, and no new
   `AppState` property is introduced (grep: the sheet reads existing mirrors only).
5. `swift build` and `swift test` pass, and `docs/invariants.md`'s RootView +
   GrownUpsSheet section names the new row and its pinning test.

### Shared validation doubles: the controllable fakes app-layer bug confirmation needs live once in test support, not rebuilt privately per bug (planned 2026-12-11 by the steward role — promotes the recurring `no-fake` gap tag, x3)

**Why (promotion).** The `no-fake` validation-gap tag now appears on three Fixed entries in
`BUGS-FIXED.md`, at the three-fold promotion threshold:

- "A second touch's release ends the held pad's record gesture" (bugfix role 2026-12-09) —
  confirming the cross-pad release needed the drag-guard logic extracted into a `PadPressTracker`
  seam that did not exist (the seam exists now).
- "A fresh launch comes up muted: `UserDefaultsVolumeStore.load()` reads a never-stored key as
  0.0, not nil" (bugfix role 2026-12-09) — confirming it needed a test against the real
  `UserDefaults` backend with an isolated suite, which did not exist.
- "A late record commit ends a newer recording armed on another pad while the old mic
  finalization is awaited" (bugfix role 2026-12-09) — confirming it needed a gated fake mic that
  suspends `stop()` until the test opens it; the fixed-delay `SlowFakeMic` could not interleave a
  new record gesture deterministically.

Each fix supplied its missing piece but left it private and local: the gated, slow, and
throwing mic doubles are `private final class`es inside `AppStateRecordTests.swift`, the
isolated-suite pattern for the real `UserDefaults` backend is inlined in
`AppStateVolumeTests.swift`, and `FakeRemapStore` exists as a private copy in both
`AppStateRecordTests.swift` and `AppStateRemapTests.swift` — the exact drift
`AppStateTestSupport.swift`'s header says its shared fixtures were created to prevent. The next
app-layer bug that needs a controllable fake meets the same gap a fourth time.

**Goal.** The fakes app-layer validation needs live once, in shared test support, reachable from
every test file: a mic double whose finalization suspends on a test-controlled gate (covering the
`SlowFakeMic` and `GatedFakeMic` use cases), an isolated real-backend `UserDefaults` suite
helper, and the existing private fakes deduplicated into `AppStateTestSupport.swift`.

**Approach.** Test-only; no `Sources/` change. `AppStateTestSupport.swift` already owns the
shared `Clock`, `RecordingAudio`, `HapticsSpy`, `makeState`, and `discover` fixtures — extend the
same pattern:

1. `Tests/DrumPadAppTests/AppStateTestSupport.swift` — add the shared doubles: a gated fake mic
   (a `MicCapture` whose stop/finalization suspends on a gate the test opens, with the recorded
   buffer programmable) and an isolated-suite helper that creates a uniquely named
   `UserDefaults` suite, runs the body, and removes the persistent domain — the pattern
   `AppStateVolumeTests.testUserDefaultsBackendDistinguishesMissingFromZero` already uses inline.
2. Migrate the consumers: `AppStateRecordTests` adopts the shared gated mic where its private
   doubles' behavior matches (keep genuinely bespoke behavior private, e.g. the throwing variant
   if its contract differs); `AppStateRecordTests` + `AppStateRemapTests` share one
   `FakeRemapStore`; `AppStateVolumeTests` uses the isolated-suite helper.
3. The move is a test-infrastructure refactor, not a contract change: every test that uses a
   double keeps its assertions and passes unchanged.

**Files touched.** `Tests/DrumPadAppTests/AppStateTestSupport.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`,
`Tests/DrumPadAppTests/AppStateVolumeTests.swift`. `Sources/`, `Package.swift`, and docs
untouched.

**Acceptance criteria.**

1. No mic double or `FakeRemapStore` remains a private per-file copy in
   `AppStateRecordTests.swift` / `AppStateRemapTests.swift` when an identical double lives in
   `AppStateTestSupport.swift` (verified by grep of the `private final class` declarations).
2. The real-backend volume tests keep the unique-suite-name-per-test property through the shared
   helper — no cross-test state leaks (the helper removes the persistent domain after each run).
3. `swift test` passes with no test deleted or renamed — only the doubles move.
4. Each new shared double carries a doc comment stating the guarantee it provides (gate
   semantics, suite isolation), matching the support file's existing style.

## Done
