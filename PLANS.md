# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Sound survives an audio interruption: restart the engine after interruptions and route changes (planned 2026-12-09 by the plan role)

**Goal.** On iOS, an audio interruption (Siri, a call, an alarm, another app
playing sound) stops `AVAudioEngine`, and a route change can stop it too. Today
nothing ever restarts it: `AudioPlayback.start()` runs once at launch
(`AppState.launch` calls `playback.start()`, then stores the playback in
`state.audio`), and after an interruption the pads are silent for the rest of
the session — a relaunch is the only recovery. A child (or a parent) strikes a
pad, hears nothing, and the app looks broken. PLAN.md §12 criterion 1 ("all 16
pads trigger the right sounds") must hold for the whole session, not just the
first.

**Approach.** A small app-layer recovery seam, following the existing
`AudioSessionConfiguring` / `#if os(iOS)` factory pattern in
`Sources/DrumPadApp/AudioSessionConfig.swift` and the restart-on-`stoppedHandler`
precedent in `Sources/DrumPadApp/PadHaptics.swift`:

1. `Sources/DrumPadApp/AudioPlayback.swift` — add `func restartIfStopped()`: when
   `engine.isRunning == false`, call `engine.start()` again (the preloaded graph
   survives; only the running flag is lost). Expose `var isRunning: Bool`
   (read-through to `engine.isRunning`) so tests can observe it through a fake.
2. `Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new) — an
   `AudioInterruptionHandling`-style seam: a protocol `AudioInterruptionRecovering`
   with `func startObserving(on: AudioPlayback)` and a no-op default (like
   `NoAudioSessionConfig`). The iOS implementation (`#if os(iOS)`) registers
   `NotificationCenter` observers for `AVAudioSession.interruptionNotification`
   and `AVAudioEngineConfigurationChangeNotification`; on an interruption that
   ends with `.shouldResume`, or on a configuration change, it calls
   `playback.restartIfStopped()`. A `launchDefaultAudioInterruptionRecovery()`
   factory returns the iOS observer or the no-op everywhere else — the exact
   shape of `launchDefaultAudioSessionConfig()`.
3. `Sources/DrumPadApp/AppState.swift` — in `launch`, after `playback.start()`
   succeeds, wire the recovery observer to the playback (one line: wire the
   injected `audioInterruptionRecovery:` parameter — defaulted to the
   no-op — to the started playback). No behavior change for tests/previews:
   the default stays silent.
4. `docs/invariants.md` — extend the AppState audio-seam section
   ("Audio seam (app-target playback, plan part 3/5)") with the new guarantee
   and name the pinning tests; update the coverage index's AppState line to
   name `AudioInterruptionRecovery.swift`.

No change to `AVAudioSession` configuration, to the recording path, or to
`MicCapture` — this is playback-side recovery only.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.**

1. A fake `AVAudioEngine`-free test double of the playback seam reports
   `isRunning == false` after a simulated interruption; calling
   `restartIfStopped()` flips it back to `true`, and a subsequent
   `play(pad:gain:)` on that pad schedules its buffer again (observable via the
   test double's scheduled-play record). A strike after recovery is heard — the
   outcome path (`AppState.feed` → `audio.play`) runs the recovered playback.
2. `restartIfStopped()` while the engine is still running is a no-op: the test
   double's start count does not increase.
3. The iOS observer, given a simulated interruption-end notification carrying
   `.shouldResume`, calls `restartIfStopped()` exactly once; an interruption-end
   without `.shouldResume` does not restart.
4. On a macOS host (no `AVAudioSession`), `launchDefaultAudioInterruptionRecovery()`
   returns the no-op and a launch that simulates an interruption changes
   nothing: no crash, no restart call, and the existing launch tests still pass
   unchanged.
5. `AppState.launch` with a fake playback and a fake recovery observer wires
   them together: the observer receives the playback exactly once at launch.
6. `swift build` and `swift test` pass with the new tests green.

### Which pads hold session recordings: a grown-ups-sheet row listing this session's recorded pads (planned 2026-12-09 by the plan role)

**Goal.** The grown-ups sheet's Recordings section offers only "Restore pad
sounds" (long-press gated), with no way to see what it would discard, and a
recorded pad looks identical to a kit pad on the grid — an override swaps the
buffer, not the `KitSound`, so colors never change (`AppState.kitSound(forPad:)`
doc comment pins this). A grown-up deciding whether to restore, or wondering
"did my recording actually take?", has no read-only answer. This adds that
answer: a row listing the pads recorded this session, in-memory only, inside
the existing gate.

**Approach.**
1. `Sources/DrumPadCore/PadSession.swift` — add
   `public func recordedPads() -> [Int]`: walk `PadLayout.padRange` (the
   grid's 16 indices) and return the pads for which `pool.hasOverride(pad:)`
   is true, ascending. No visibility change is needed: `VoicePool.hasOverride`
   is internal to DrumPadCore and `PadSession` lives in the same module.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var
   recordedPads: [Int]` (init `[]`), mirror it in `sync()` with the existing
   change-guard pattern (`let recorded = session.recordedPads()` / assign only
   on change), and call `sync()` from the `recording.onOverrideCommit`
   closure — today that closure only does `audio.replace(pad:samples:)`, so
   the mirror would stay stale until the next strike.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — in the "Recordings" section,
   above "Restore pad sounds", a plain read-only row: "Recorded this session:
   3, 7" (1-based numbers joined with ", ", matching the grid's 1…16 labels)
   when `appState.recordedPads` is non-empty, else "No recordings yet — pads
   play their kit sounds." A plain tap-free text row: read-only and in-memory,
   same harmlessness class as reading About, so no long-press gate. Update the
   file's and section's doc comments to name the row.
4. `docs/invariants.md` — extend the "PadSession record integration" section
   with the `recordedPads()` guarantee and the AppState mirror, and the
   "RootView + GrownUpsSheet + DrumPadApp" section with the row's wording and
   its pinning tests.

No change to the record gesture, the audio seam, or persistence — the row is
a pure read of state the session already holds.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Core: with overrides set on pads 2 and 5 via the existing test hook
   (`session.pool.setOverride(_:forPad:)`, as PadSessionTests already uses),
   `session.recordedPads() == [2, 5]`; pads without overrides never appear;
   after `resetOverrides()`, `recordedPads() == []`.
2. App mirror: in an `AppStateRecordTests`-style record flow with the fake
   mic, once the gesture commits an override for a pad,
   `appState.recordedPads` contains that pad without any further strike
   (the commit callback refreshes it); after `restorePadSounds()` it is empty
   again.
3. Wording: with `recordedPads == [2, 6]` the Recordings section shows
   "Recorded this session: 3, 7" (1-based, matching the grid labels); with
   none it shows "No recordings yet — pads play their kit sounds.".
4. No persistence: a freshly constructed `AppState` starts with an empty
   `recordedPads`, and nothing in the new path touches `UserDefaults` — the
   existing persistence tests pass unchanged.
5. Recording changes no routing or playback behavior: every existing strike,
   remap, record, and volume test in `Tests/` passes unchanged.
6. `swift build` and `swift test` pass with the new tests green.

### Connected controller name: a grown-ups-sheet Connection row showing which MIDI endpoint the app sees (planned 2026-12-09 by the plan role)

**Goal.** The brief's core connection risk is "pair inside the app, not iOS
Settings — Settings-level pairing is known to break the app connection",
but once the dot turns green a grown-up has no way to confirm *which*
endpoint the app registered: a stale or wrong Bluetooth MIDI pairing can
leave the app "Connected" to something that is not the SMC-PAD (or the dot
reflects an endpoint whose notes never arrive). Grep confirms no endpoint
name is surfaced anywhere in `Sources/DrumPadApp/` or `docs/` — the only
name-bearing surface is the planned controller-activity log (per-event),
not the connection state. `MIDIEndpointInfo.name` already reaches
`PadSession` via `endpointAppeared(_:)`/`midiData(endpointID:endpointName:
bytes:)`, and `EndpointRegistry.currentEndpoints()` keeps those names in
first-seen order — the data exists, only the read-out does not.

**Approach.** One read-out path, core to sheet:

1. `Sources/DrumPadCore/ConnectionTracker.swift` — add
   `var connectedControllerName: String?`: `nil` when the registry is
   empty, otherwise the `name` of the first-registered endpoint
   (`registry.currentEndpoints().first?.name`), so a reappearance that
   updates an endpoint in place (registry already updates info in place
   without reordering) refreshes the name too.
2. `Sources/DrumPadCore/PadSession.swift` — expose it publicly next to
   `connectionStatus`: `public var connectedControllerName: String?
   { tracker.connectedControllerName }`. New public API on the existing
   class, no internal-visibility change (L2 does not apply: nothing
   internal is being widened, only a new public read-out).
3. `Sources/DrumPadApp/AppState.swift` — `@Published private(set) var
   connectedControllerName: String?`, initialized from the session in
   `init` alongside `connectionStatus`, and mirrored in `sync()` with the
   same assign-only-if-changed guard as the other mirrors (so every
   existing call site — `midiData`, `midiEndpointAppeared`,
   `midiEndpointDisappeared`, `feed` — refreshes it for free).
4. `Sources/DrumPadApp/GrownUpsSheet.swift` — in the "Connection"
   section, above the "How to connect" button, a plain row: when
   `appState.connectedControllerName` is non-nil,
   `Text("Connected controller: \(name)")`; when nil,
   `Text("No controller connected")`. Plain tap-free text: it displays
   state, changing nothing, same harmlessness class as reading About.
   Update the section's doc comment to name the row.
5. `docs/invariants.md` — extend the "ConnectionTracker + MIDIService"
   section with the guarantee (first-registered endpoint's name, nil when
   disconnected, updates in place on reappearance) and its pinning tests;
   extend the app-layer section's mirror list with
   `connectedControllerName`.

**Files touched.** `Sources/DrumPadCore/ConnectionTracker.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadCoreTests/ConnectionTrackerTests.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. Core: a fresh `ConnectionTracker` reports `connectedControllerName ==
   nil`; after `endpointAppeared(MIDIEndpointInfo(id: "a",
   name: "SMC-PAD", ...))` it is `"SMC-PAD"`; a second endpoint with a
   different name does not change it (first-seen order); removing the
   last endpoint returns it to `nil`.
2. Core: re-appearing the same id with a different name (registry's
   in-place update) changes the reported name without a status change.
3. `PadSession` exposes the same value through its public
   `connectedControllerName`: after `endpointAppeared` with name
   "SMC-PAD" the session reports "SMC-PAD"; after `endpointDisappeared`
   of the last endpoint it reports `nil`.
4. App mirror: after `state.midiEndpointAppeared(id: "smc",
   name: "SMC-PAD")`, `state.connectedControllerName == "SMC-PAD"`; after
   `state.midiEndpointDisappeared(id: "smc")` it is `nil`; a strike via
   `feed(note:velocity:)` (which registers the simulated endpoint named
   "Simulated SMC-PAD") reports "Simulated SMC-PAD". A freshly
   constructed `AppState` reports `nil`.
5. The GrownUpsSheet Connection section shows "Connected controller:
   SMC-PAD" while connected and "No controller connected" while not —
   pinned at the AppState level (criteria 4), the sheet row being a pure
   read-out of that value.
6. No behavior change: every existing connection, strike, remap, record,
   and volume test in `Tests/` passes unchanged; `swift build` and
   `swift test` pass with the new tests green.

## Done
