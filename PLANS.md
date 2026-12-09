# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Persist the master volume across relaunch, like the remap bindings (planned 2026-12-09 by the plan role)

**Goal.** `PadSession.masterVolume` starts at `1.0` on every launch
(`Sources/DrumPadCore/PadSession.swift`), and `AppState.launch`
(`Sources/DrumPadApp/AppState.swift`) restores only the remap bindings — a
grown-up who dials the master volume down has it silently snap back to full on
the next relaunch. Volume is a grown-up setting (config, not user content), so
it should persist in `UserDefaults` the same way remap bindings do
(`UserDefaultsRemapStore` in `Sources/DrumPadApp/RemapStore.swift` is the
existing precedent). Grep confirms no volume-persistence symbol exists
(no `VolumeStore` in `Sources` or `Tests`).

**Approach.**

1. `Sources/DrumPadApp/VolumeStore.swift` (new) — mirror `RemapStore.swift`'s
   three-part shape: a `protocol VolumeStore` with `load() -> Double?` /
   `save(_ value: Double)`; `UserDefaultsVolumeStore` (suite `"drumpadapp"`,
   key `"masterVolume"`, storing the `Double` directly — UserDefaults supports
   it, no encoding); and `NoVolumeStore` that loads nothing and saves nothing,
   the test/preview default.
2. `Sources/DrumPadApp/AppState.swift` — add a `volumeStore: VolumeStore =
   NoVolumeStore()` init parameter next to `remapStore`. In `init`, after the
   session exists, load the stored value and, when non-nil, clamp it into
   `0.0...1.0` (NaN to `1.0`, i.e. the default) and apply it via the same
   clamp-and-forward path `setMasterVolume(_:)` uses before the first mirror
   refresh, so the published `masterVolume` comes up at the stored value. In
   `setMasterVolume(_:)`, persist the clamped value to `volumeStore` after the
   session accepts it (one `UserDefaults` write per slider commit, never per
   frame — the slider binds through this method). `AppState.launch` passes
   `UserDefaultsVolumeStore()` alongside `UserDefaultsRemapStore()`.
3. `docs/invariants.md` — the master-volume section currently pins "starts at
   `1.0`"; update it: with a volume store, a stored in-range value restores at
   launch; `1.0` remains the default with no stored value or a corrupt one.
   Pin to the new tests.

**Files touched.** `Sources/DrumPadApp/VolumeStore.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateVolumeTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.**

1. Given a fake volume store holding `0.25`, an `AppState` built with it comes
   up with `masterVolume == 0.25`, and a routed strike's outcome gain equals
   the mapper gain times `0.25` (the persisted volume actually scales audio,
   not just the slider position). (Test: AppStateVolumeTests.)
2. Given `setMasterVolume(0.7)` on an `AppState` with the fake store, the
   store's saved value is `0.7`; a second `AppState` built with a store
   holding `0.7` comes up at `0.7` — the relaunch round trip. (Test:
   AppStateVolumeTests.)
3. Given a store holding an out-of-range value (`5.0`, `-1.0`) or the default
   `NoVolumeStore`, the app comes up at a valid in-range volume (`1.0` for
   `NoVolumeStore`; clamped for the out-of-range value) and never surfaces a
   rejected value. (Test: AppStateVolumeTests.)
4. Persisting `0.0` restores `0.0` at launch — a deliberate mute survives
   relaunch (no nil-vs-zero confusion: `load()` returns nil only when nothing
   was ever stored). (Test: AppStateVolumeTests.)
5. Existing `AppStateTests` volume behavior is unchanged: with `NoVolumeStore`
   (the test default), `testMasterVolumeStartsAtDefault` and friends pass
   unmodified, and `swift test` is green.

## Done
