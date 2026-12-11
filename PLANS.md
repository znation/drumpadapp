# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
