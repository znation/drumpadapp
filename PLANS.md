# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The privacy manifest's required-reason promise is docs-only: nothing fails `swift test` when a source file starts using an API Apple requires declared in `DrumPad/PrivacyInfo.xcprivacy` — `docs/ios-app.md` says "Any new required-reason API (e.g. file timestamps) must be added here before submission", and `ShippingManifestTests` pins the manifest's own contents (empty tracking/collected arrays, the two declared categories with reasons), but no test ever reads `Sources/` for required-reason API usage — so a future `.contentModificationDateKey` or disk-space call ships green and surfaces at App Store review, the exact failure mode the manifest pin was built to prevent one level over (planned 2026-12-11 by the plan role)

**Goal.** A source file that uses a required-reason API whose category `DrumPad/PrivacyInfo.xcprivacy` does not declare fails `swift test` with a message naming the file, the API, and the manifest category to add — the docs promise becomes an enforced gate.

**Approach.** Add one guard test plus a pure helper to `Tests/DrumPadAppTests/ShippingManifestTests.swift` (its charter is already "pins the App Store promises … so a drifted manifest fails `swift test`"; it has `loadPlist(_:)` and the shared `repoRoot` from `RepoRootTestSupport.swift`). The helper takes `[(path: String, text: String)]` plus the manifest's declared category set and returns violations, so the scan logic is unit-testable without editing sources. The marker → category table is fixed, no design question left open:

- `UserDefaults` → `NSPrivacyAccessedAPICategoryUserDefaults` (declared today, reason CA92.1)
- `systemUptime` → `NSPrivacyAccessedAPICategorySystemBootTime` (declared today, reason 35F9.1)
- `creationDateKey`, `modificationDateKey`, `contentModificationDateKey` → `NSPrivacyAccessedAPICategoryFileTimestamp`
- `volumeAvailableCapacityKey`, `volumeAvailableCapacityForImportantUsageKey`, `volumeAvailableCapacityForOpportunisticUsageKey`, `volumeTotalCapacityKey` → `NSPrivacyAccessedAPICategoryDiskSpace`

The real-tree test walks every `.swift` file under `Sources/DrumPadApp` and `Sources/DrumPadCore` via `repoRoot` (test-target code does not ship, so `Tests/` is out of scope), substring-matches the markers, and asserts every matched category is declared. Comment matches are acceptable by design: the guard errs toward over-declaration, which is harmless for the App Store privacy report; the failure message says "declare this category (and its Apple reason) in DrumPad/PrivacyInfo.xcprivacy, or remove the usage". The active-keyboards category needs no marker: the app has no text-input surface at all (PLANS-DONE.md's manifest plan already grepped it out). No reverse-direction check: a declared-but-unused category is harmless.

**Files touched.**
- `Tests/DrumPadAppTests/ShippingManifestTests.swift` — the pure violation helper, the real-tree guard test, and the synthetic-drift tests.
- `docs/ios-app.md` — the PrivacyInfo.xcprivacy bullet: note the guard test now enforces the before-submission promise.
- `docs/invariants.md` — extend the shipping-manifests bullet (the one ending "Pinned by `ShippingManifestTests`") with the source-usage guard and the new test names.

**Acceptance criteria.**
1. On the current tree the guard test passes: the scan finds `UserDefaults` (the three `UserDefaults*Store` persistence files) and `systemUptime` (`AppState.defaultClock`), and the manifest declares both categories — green, no manifest edit needed.
2. The pure helper, given a synthetic snippet containing `.contentModificationDateKey` against the current manifest's declared set, reports a violation naming `NSPrivacyAccessedAPICategoryFileTimestamp` and the snippet's path (new test; no source edit required).
3. The same helper, given a synthetic `UserDefaults(suiteName:)` use against a declared-category set missing UserDefaults, reports a violation naming `NSPrivacyAccessedAPICategoryUserDefaults` (new test).
4. If a real file under `Sources/` gains an undeclared required-reason marker, `swift test` fails with a message naming the file, the marker, and the missing category — observable as the red test, not as an App Store review rejection.
5. `swift build` and `swift test` pass, and `docs/ios-app.md` plus `docs/invariants.md` name the guard test.

## Done
