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

### Controller activity monitor: a grown-ups-only live log of every MIDI event the app receives (planned 2026-12-09 by the plan role)

**Goal.** PLAN.md M0's exit criterion is "Pad note port + note ranges identified
on real hardware; quirks documented", and §13 rates "Note numbers differ across
presets/banks/firmware" as a High risk — but the app has no way to show what the
controller is actually sending (grep for monitor/diagnostic/note-log across
`Sources/`, `docs/`, and both archives finds nothing). A grown-up striking pads
while watching a live log can identify each preset's note numbers, see the fixed
velocity 127, and diagnose "pads silent" (is a note arriving at all? is it
mapped?). Read-only and in-memory, so it adds no persisted surface and no
child-accessible chrome: it lives entirely inside the existing ⚙️ gate.

**Approach.**
1. `Sources/DrumPadApp/MIDIActivityLog.swift` (new) — `struct MIDIActivityEntry`
   (`endpointName: String`, `note: Int`, `velocity: Int`, `pad: Int?` — the
   routed pad index, nil when the event mapped to no pad) and a
   `MIDIActivityLog` value type holding a newest-first array capped at a
   `static let capacity = 32` constant: `append(_:)` evicts the oldest beyond
   capacity, `clear()` empties. No clock, no persistence — insertion order is
   the record.
2. `Sources/DrumPadApp/AppState.swift` — store a `MIDIActivityLog`, expose
   `@Published private(set) var midiActivity: [MIDIActivityEntry]` (mirrored in
   `sync()` alongside the other published mirrors). Record every decoded event
   at the top of the shared routing point `routeStrike(_:from:)` — the one
   private funnel both real-hardware (`midiData(endpointID:endpointName:bytes:)`)
   and test-harness (`feed(note:velocity:)`) paths pass through — with
   `pad` taken from the routing outcome (`outcome?.pad`; nil for discovery
   feeds, unmapped notes, velocity-0 releases, and learn-mode-consumed
   strikes). No change to what routing returns or plays.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — a new "Controller activity"
   section (after "Connection") listing `appState.midiActivity` newest-first as
   rows like "Note 60 · vel 100 · pad 5" or "Note 24 · vel 127 · unmapped",
   plus a plain-tap "Clear" button calling `appState.clearMIDIActivity()`. A
   plain tap is correct here: the sheet's own gate rule covers persisted and
   destructive changes, and this log is read-only, in-memory, and vanishes on
   relaunch — same harmlessness class as reading About. Update the section's
   doc comment to name the new section.
4. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section with the monitor's guarantee (capped, newest-first, in-memory,
   records every decoded event) and its pinning tests; add
   `MIDIActivityLog.swift` to the coverage index.

Touches the same files as the two queued entries (restore-pad-sounds, audio
interruption) but in disjoint regions: a new sheet section and a hook inside
`routeStrike`, not the Remap section or `launch`.

**Files touched.** `Sources/DrumPadApp/MIDIActivityLog.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/MIDIActivityLogTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.**
1. After discovery completes (16 notes fed) and a mapped note arrives through
   `midiData(endpointID:endpointName:bytes:)` with endpoint name "SMC-PAD",
   `appState.midiActivity.first` is an entry with `endpointName == "SMC-PAD"`,
   that note, that velocity, and `pad` equal to the pad the strike routed to.
2. A note that maps to no pad (struck during discovery, or outside the mapped
   set) is still recorded, with `pad == nil` — a grown-up can see the controller
   is sending while nothing is mapped. Velocity-0 releases are recorded too.
3. The log is capped: after `capacity + 8` events, `midiActivity.count ==
   capacity`, the first entry is the most recent event, and the earliest 8 are
   gone.
4. `clearMIDIActivity()` empties the log; the next strike records exactly one
   fresh entry. A freshly constructed `AppState` starts with an empty log — no
   store is read or written (the log never touches `UserDefaults`).
5. Recording the log changes no routing behavior: every existing strike,
   remap, record, and volume test in `Tests/DrumPadAppTests/` passes unchanged.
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

## Done
