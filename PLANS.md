# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A failed recording says so: the grown-ups sheet reports when the last recording did not take (planned 2026-12-11 by the plan role)

**Goal.** When a record gesture's mic finalization throws, `AppState.lastCaptureFailed`
is raised (via `RecordingGesture.onCaptureFailure`) and pinned by tests — but no view
reads it: a grown-up opening the sheet sees no signal, and the child's recording has
silently vanished while the pad keeps its kit sound. `RecordingGesture.swift`'s own doc
already promises "the app layer surfaces that instead of letting the child's recording
vanish silently"; this plan delivers the surfacing, the last read-out in the
permission/blocker/stale-flag row series (mic-denied row, Bluetooth blocker row, stale-remap
row). A too-short discard stays silent by design (PLANS-DONE: a discard is intended, not a
failure) — only the thrown-finalization flag renders.

**Approach.** No AppState or RecordingGesture change: the flag is already `@Published
private(set)`, cleared when a new gesture arms or a later recording commits, so the sheet
re-reads it at render like `permissionStatus`.

- `GrownUpsSheet`: add a read-only static `Self.captureFailedRow(captureFailed: Bool) ->
  String?` — `true` → "The last recording didn't take — that pad still plays its original
  sound. Hold the pad again to try once more.", `false` → nil. In the Recordings section,
  after the `recordedPadsRow` text and before the "Restore pad sounds" LongPressRow, render
  the row as tap-free `.secondary` text when non-nil, exactly like `recordingBlockedRow`.
  Plain text, no gesture — same harmlessness class as the other read-only rows.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given `lastCaptureFailed == true`, opening the grown-ups sheet shows the Recordings
   section row with the exact pinned wording above; given `false`, no row appears.
2. The row string is pinned as a static in `GrownUpsSheetWordingTests` (new test, e.g.
   `testCaptureFailedRowOnlyWhenFlagRaised`), mirroring `testStaleRemapRowOnlyWhenFlagRaised`;
   the row's render condition and placement are verifiable by reading `GrownUpsSheet` — no
   host-side SwiftUI tests exist.
3. The flag lifecycle is unchanged: `AppStateRecordTests`' capture-failure tests
   (`testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
   `testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`,
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure`) pass unmodified — this
   plan adds no state change, only a read-out.
4. A too-short discard still renders no row: `testTooShortReleaseDiscardsCaptureWithoutCommit`
   leaves `lastCaptureFailed` false, so the row's condition never fires for discards.
5. `docs/invariants.md`: the app-layer capture-failure bullet gains a sentence that the
   flag surfaces as the GrownUpsSheet Recordings-section row, and the RootView +
   GrownUpsSheet + DrumPadApp section gains a bullet pinning the row wording to its test.
6. `swift build` and `swift test` pass.

### M0 capture path: every MIDI event and endpoint change also mirrors to the system log (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md M0's exit criterion — "Pad note port + note ranges identified on real hardware; quirks documented" — needs the user to capture the full event history from the real SMC-PAD across presets/banks, over BLE and USB. The merged Controller activity monitor (PLANS-DONE, 2026-12-09) shows only the newest 32 events, in-sheet, vanishing at relaunch — too small to document 16 presets' note ranges and not capturable to a file. `os_log` is the device-side capture path (Console.app / Xcode devices / `log collect`), and it stays on-device, so "Data Not Collected" still holds. Add a small diagnostics seam mirroring every decoded MIDI event — the same event set the activity monitor records — plus endpoint appearance/removal (the multi-port enumeration M0 must identify). The sheet monitor stays exactly as-is: live viewing versus a capturable record, two audiences, one event source.

**Approach.** Follow the injected-seam pattern `PadHaptics`/`SilentHaptics` already uses:

- New `Sources/DrumPadApp/MIDIDiagnostics.swift`:
  - `protocol MIDIDiagnostics` with three methods: `logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?)`, `logEndpointAppeared(id: String, name: String)`, `logEndpointDisappeared(id: String)`.
  - `SilentMIDIDiagnostics` — no-op; the init default (tests, previews, haptics-less hosts).
  - `OSLogMIDIDiagnostics` — `os.Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")`, events at `.debug` and endpoint changes at `.info`, fields marked `privacy: .public` (note numbers and endpoint names are not user content). Wrapped in `if #available(macOS 14, iOS 17, *)` exactly like `AppState.logAudioFailure` — below that floor nothing is logged (same availability floor; keeps `swift build` green on the macOS 13 host).
- `Sources/DrumPadApp/AppState.swift`: new init parameter `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` after `haptics`; `launch` passes `OSLogMIDIDiagnostics()`. Wiring at the existing single points, no new routing logic:
  - `routeStrike(_:from:)` — right after the `midiLog.append(...)` call, mirroring the same endpoint-name/note/velocity/outcome-pad values into `midiDiagnostics.logEvent(...)`.
  - `midiEndpointAppeared(id:name:)` and `midiEndpointDisappeared(id:)` — one log call each after the session call.
  - The seam is non-throwing and never touches routing, playback, or the activity log.
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` gains `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` and passes it through, like `haptics`.
- New `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — a `RecordingMIDIDiagnostics` fake capturing calls, driven through the live-MIDI seams (`midiData(endpointID:endpointName:bytes:)` and the endpoint lifecycle methods) the way `AppStateTests` and `MIDIActivityLogTests` drive them.

**Files touched.**
- `Sources/DrumPadApp/MIDIDiagnostics.swift` — new
- `Sources/DrumPadApp/AppState.swift` — init parameter, `launch` wiring, the three call sites
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` pass-through
- `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — new
- `docs/invariants.md` — bullet + coverage index

**Acceptance criteria.**

1. With discovery completed and a mapped strike fed through `midiData(endpointID:endpointName:bytes:)` with endpoint name "SMC-PAD", the fake's recorded events include one entry whose endpointName is "SMC-PAD", whose note and velocity are the fed values, and whose pad equals the pad the strike routed to — the same values `midiActivity.first` holds. Pinned in MIDIDiagnosticsTests (e.g. `testMIDIDataEventMirrorsToDiagnostics`).
2. `midiEndpointAppeared(id:name:)` records one appeared call with the given id and name, and `midiEndpointDisappeared(id:)` one disappeared call; an event fed after an endpoint disappears still logs its event (the seam does not depend on endpoint lifecycle state). Pinned in MIDIDiagnosticsTests.
3. Default construction (no `midiDiagnostics` argument) routes strikes with `SilentMIDIDiagnostics`: every existing AppState test passes unchanged — the seam adds no observable behavior beyond the calls it receives.
4. Verifiable by reading `MIDIDiagnostics.swift` against `AppState.logAudioFailure`: the `OSLogMIDIDiagnostics` body sits inside the `#available(macOS 14, iOS 17, *)` guard, and below it nothing is logged; no host-side os_log assertion is made (the fake pins the contract).
5. `docs/invariants.md`: the "RootView + GrownUpsSheet + DrumPadApp" section gains a bullet — every decoded MIDI event and every endpoint appearance/removal mirrors to os_log (subsystem `com.drumpad.DrumPadApp`, category `MIDI`) while the sheet's Controller activity monitor stays capped, newest-first, and in-memory — naming MIDIDiagnosticsTests; the coverage index gains `MIDIDiagnostics.swift`.
6. `swift build` and `swift test` pass.

## Done
