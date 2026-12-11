# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Grown-ups "Test all pads" sweep: the sheet plays all 16 pads in order so a grown-up can hear the kit (planned 2026-12-11 by the plan role)

**Goal.** PLAN.md §12 criteria 1 and 3 (all 16 pads trigger the correct sounds; first launch needs zero setup) and the M0/M5 exits (pad ports identified on real hardware; TestFlight with a real kid and real SMC-PAD) all need a grown-up to verify every pad sounds after setup. Today that means striking hardware pads one by one with no read-out of what *should* sound. The grown-ups sheet already answers every other setup question (controller name, remap shortfall, recorded pads, activity log), but nothing plays the kit back in order. Add a plain-tap "Test all pads" button that plays pads 0–15 in reading order, once each, at the session master volume — sound only, no flash, no haptics — so a grown-up hears the whole kit (or this session's recorded overrides, which ride the same loaded buffers) in one gesture.

**Approach.** Sweep state lives in `AppState` (`@MainActor`), following the existing seam pattern:

- New init parameter `testSweepInterval: Double = AppState.defaultTestSweepInterval`, a new static constant `0.3` (16 pads ≈ 4.5 s sweep; tests inject a short interval).
- `@Published private(set) var isTestSweeping: Bool = false`; `private var testSweepTask: Task<Void, Never>?`.
- `func runTestSweep() async`: sets `isTestSweeping = true` (a `defer` clears it); loops `pad` in `0..<16`: `audio.play(pad: pad, gain: masterVolume)` — the same path a strike uses, and since `PadMapper.gain(for: 127)` is 1.0, `masterVolume` alone is the strike-equivalent gain; then `await Task.sleep` for the interval; then `if Task.isCancelled { break }` — sleep first, cancel-check after, so cancellation lands between pads, never mid-sequence. No flash, no haptics: sound only, one theme.
- `func toggleTestSweep()`: when `isTestSweeping`, cancel `testSweepTask`; else when `recordingPad != nil`, return (a sweep must never bleed into a child's armed recording); else `testSweepTask = Task { await runTestSweep() }`.
- `func stopTestSweep()`: cancels any in-flight sweep; idempotent and safe when idle.

Sheet wiring: a new `Section("Sounds")` after "Master volume" in `GrownUpsSheet`, holding a plain-tap `Button(Self.testSweepRowTitle(isSweeping:))` that calls `appState.toggleTestSweep()` — non-destructive, so the same harmlessness class as "How to connect", no `LongPressRow` gate. New static wording formatter `testSweepRowTitle(isSweeping:)` → "Test all pads" / "Stop test", beside `remapRowTitle`. Dismissal cancels: extend RootView's existing `.sheet(isPresented: $showingGrownUps, onDismiss: ...)` (which already calls `appState.stopLearning()`) with `appState.stopTestSweep()`.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — sweep state, `runTestSweep` / `toggleTestSweep` / `stopTestSweep`, `testSweepInterval` init parameter, `defaultTestSweepInterval`
- `Sources/DrumPadApp/GrownUpsSheet.swift` — "Sounds" section, `testSweepRowTitle(isSweeping:)`
- `Sources/DrumPadApp/RootView.swift` — `stopTestSweep()` in the sheet's `onDismiss`
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` passes `testSweepInterval` through
- `Tests/DrumPadAppTests/AppStateTestSweepTests.swift` — new
- `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — wording pins
- `docs/invariants.md` — RootView + GrownUpsSheet + DrumPadApp section bullet

**Acceptance criteria.**

1. A fresh state with the recording `PadAudio` fake, master volume 0.5, and an injected interval of 0.001 s: `await runTestSweep()` appends exactly 16 `play` calls — pads 0…15 in ascending order, every gain exactly 0.5 — and `isTestSweeping` is false afterwards. Pinned in AppStateTestSweepTests (e.g. `testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume`), with the expected gain computed from the volume the test set, not pasted.
2. While a record gesture is armed (`recordingPad` non-nil, armed through the existing fake-mic helpers AppStateRecordTests uses), `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false. Pinned in AppStateTestSweepTests (e.g. `testToggleTestSweepIsIgnoredWhileRecordingIsArmed`).
3. Cancellation ends the sweep early: with interval 1.0 s, start `runTestSweep()` in a Task, wait until the fake records its first `play` call, cancel the Task and await it — the task completes, `isTestSweeping` is false, and `calls.count < 16` (a 1 s interval cannot reach 16 in the test). Pinned in AppStateTestSweepTests (e.g. `testCancelTestSweepEndsItEarly`).
4. `stopTestSweep()` on an idle state is a no-op: no audio calls, `isTestSweeping` stays false, no crash. Pinned in AppStateTestSweepTests.
5. Wording: `GrownUpsSheet.testSweepRowTitle(isSweeping: false)` == "Test all pads" and `(true)` == "Stop test", pinned in GrownUpsSheetWordingTests.
6. Verifiable by reading RootView: the sheet's `onDismiss` calls `appState.stopTestSweep()` next to the existing `stopLearning()`; verifiable by reading GrownUpsSheet: the "Sounds" button is a plain tap (not a `LongPressRow`) whose title comes from `testSweepRowTitle`.
7. `swift build` and `swift test` pass; docs/invariants.md's RootView + GrownUpsSheet + DrumPadApp section states the guarantee — the sweep plays pads 0–15 in order at master volume, sound only, is ignored while a recording is armed, and is cancelled on sheet dismissal — naming the pinning test.

### Bluetooth blocker read-out: the grown-ups sheet says why no pad is found when Bluetooth is denied or off (planned 2026-12-11 by the plan role)

**Goal.** When the SMC-PAD cannot be discovered because Bluetooth is denied for
DrumPad or switched off on the iPad, the app currently gives zero signal: CoreMIDI
reports nothing at all, and the grown-ups sheet's Connection section shows only the
"no endpoint" row and the How-to-connect steps — so the app sits on "Listening for
pads… 0/16" forever and a grown-up has no way to learn the fix. Give that failure a
read-out: a Connection-section row that names the blocker and where to fix it, the
Bluetooth analogue of the merged mic-denied row.

**Approach.** Follow the app's established permission-seam pattern (`MicPermission.swift`):

- New file `Sources/DrumPadApp/BluetoothStatus.swift` (one seam per file, like
  MicPermission/RemapStore/VolumeStore): `enum BluetoothBlocker { case denied,
  poweredOff }`; `protocol BluetoothStatusProvider { var blocker: BluetoothBlocker? { get } }`;
  `AllowedBluetoothStatusProvider` (always nil — the tests/previews default); and
  `SystemBluetoothStatusProvider` using CoreBluetooth: `CBManager.authorization`
  `.denied`/`.restricted` → `.denied`; otherwise a lazily-created `CBCentralManager`
  whose `.state` is `.poweredOff`/`.unsupported` → `.poweredOff`; every other state
  (including `.notDetermined` — the prompt may still be coming) → nil. CoreBluetooth
  imports on this macOS host (verified: `swiftc` compile of a CoreBluetooth snippet
  passes), so no `#if canImport` fallback is needed — unlike the CoreHaptics case.
  The row renders only on these definitive negatives, so a host or OS version that
  never reports them degrades to today's behavior, never a wrong row.
- `AppState`: add an init parameter `bluetooth: BluetoothStatusProvider =
  AllowedBluetoothStatusProvider()` next to `permission:`, store it, and expose a
  live computed `var bluetoothBlocker: BluetoothBlocker? { bluetooth.blocker }` —
  the same live-read-at-render pattern as `permissionStatus`, so no `@Published`
  mirror and no `sync()` work.
- `DrumPadApp.swift`: pass `SystemBluetoothStatusProvider()` where
  `permission: SystemMicPermissionProvider()` is passed.
- `GrownUpsSheet` Connection section: when `appState.connectionStatus != .connected`
  (a USB-connected session is working — never second-guess it), render a read-only
  secondary row from a new static `Self.bluetoothBlockerRow(_:) -> String?`:
  `.denied` → "Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings
  → DrumPad), then close and reopen this sheet."; `.poweredOff` → "Bluetooth is off on
  this iPad. Turn Bluetooth on, then close and reopen this sheet."; nil → no row.
  Plain tap-free text, same harmlessness class as the mic-denied row.

**Files touched.** `Sources/DrumPadApp/BluetoothStatus.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateBluetoothTests.swift`
(new), `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a provider reporting `.denied` and no connected endpoint, opening the
   grown-ups sheet shows the Connection-section row with the exact pinned denied
   wording above; given `.poweredOff`, the exact pinned powered-off wording; given
   nil, no row appears.
2. Given a connected endpoint, no blocker row renders whatever the provider reports
   (a USB-C session is never flagged).
3. The blocker passes through `AppState.bluetoothBlocker` unchanged for a fake
   provider (nil / `.denied` / `.poweredOff`), and the default provider keeps every
   existing test green — `swift test` passes unmodified apart from the new tests.
4. The two row strings are pinned as statics in `GrownUpsSheetWordingTests` (new
   test, e.g. `testBluetoothBlockerRowOnlyForDenialOrPowerOff`), mirroring
   `testRecordingBlockedRowOnlyForDeniedPermission`; the row's render conditions
   (disconnected-only, blocker non-nil) are verifiable by reading `GrownUpsSheet`
   — no host-side SwiftUI tests exist.
5. No new permission string and no privacy-manifest change: the Bluetooth usage key
   already ships, CoreBluetooth adds no required-reason API; `ShippingManifestTests`
   stays green.
6. `docs/invariants.md` gains a bullet in the RootView + GrownUpsSheet + DrumPadApp
   section pinning the blocker read-out to its tests, and the coverage-index section
   lists the new `BluetoothStatus.swift`.
7. `swift build` passes on the macOS host (the CoreBluetooth import compiles there).

## Done
