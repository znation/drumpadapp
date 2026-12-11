# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### A child's strike fights the diagnostic: an in-flight "Test all pads" sweep keeps sounding and flashing after the grid is actually being played — the sweep's Task is cancelled by `toggleTestSweep`/`stopTestSweep`, sheet dismissal, backgrounding (`DrumPadApp`'s phase check), and the record press (`AppState.recordPress` calls `stopTestSweep()` before pressing), but a hardware strike (`AppState.feed(note:velocity:)` → `routeStrike`) and an on-screen tap (`AppState.strike(pad:velocity:)`) never touch `testSweepTask` — so while the grown-up's diagnostic cycles all 16 pads, a child's strike plays its own sound yet the sweep keeps firing kit sounds and flashing pads the child never struck, competing with the brief's whole product (strike → sound → matching flash); the two merged "ends an in-flight sweep" plans (record press, backgrounding) established the pattern and strike is the one play path still missing it (planned 2026-12-11 by the plan role)

**Goal.** Any strike — hardware note or on-screen tap — ends an in-flight "Test all pads" sweep, so live play always wins over the grown-ups diagnostic.

**Approach.** In `Sources/DrumPadApp/AppState.swift`, call the existing `stopTestSweep()` at the top of `feed(note:velocity:)` and `strike(pad:velocity:)` — it is idempotent and a no-op when idle, the same call `recordPress` already makes. The sweep's existing `defer` in `runTestSweep` clears `isTestSweeping` and announces `testSweepEnded`, so no new announcement wording is needed; cancellation lands between pads (the loop's existing `Task.isCancelled` check), never mid-sequence, and the ending strike still plays and flashes its own pad through the normal `playStrike` path. `runTestSweep`, `toggleTestSweep`, and `GrownUpsSheet` are untouched.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — one `stopTestSweep()` call at the top of each of `feed(note:velocity:)` and `strike(pad:velocity:)`.
- `Tests/DrumPadAppTests/AppStateTestSweepTests.swift` — two new tests mirroring the existing `testRecordPressEndsAnInFlightSweep` pattern.
- `docs/invariants.md` — extend the AppState bullet that pins `testRecordPressEndsAnInFlightSweep` with the strike-ends-sweep guarantee and the new test names.

**Acceptance criteria.**
1. Given a sweep in flight at any test interval, a hardware strike through `feed(note:velocity:)` on a mapped note ends it: `isTestSweeping` is false and no further sweep pad sounds or flashes beyond the one already in progress (new store/app-level test).
2. Given a sweep in flight, an on-screen tap through `strike(pad:velocity:)` ends it the same way (new test).
3. The strike that ended the sweep still plays its own sound and flashes its own pad, and VoiceOver receives the existing `testSweepEnded` announcement — no new announcement wording ships.
4. With no sweep in flight, `feed` and `strike` behave exactly as before (`stopTestSweep()` is a no-op when idle).
5. `swift build` and `swift test` pass, and `docs/invariants.md` names the new pinning tests.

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
