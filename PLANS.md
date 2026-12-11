# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The test targets carry 55 Swift-6 concurrency warnings a plain build hides: both test targets build warning-free under `-strict-concurrency=complete` and the flag is pinned in Package.swift (planned 2026-12-11 by the plan role)

**Goal.** Measured 2026-12-11 on main's tip: `swift build --build-tests -Xswiftc -strict-concurrency=complete` exits 0 and emits 55 warnings originating in `Tests/DrumPadAppTests` (zero in `Tests/DrumPadCoreTests`; the 3 prod-side warnings belong to the pending sibling plan "…DrumPadCore and DrumPadApp build warning-free…" and are out of scope here). A plain `swift build --build-tests` shows none of them because no target carries the flag, so test-side drift is invisible and every one of these is an error under Swift 6 language mode. Three classes, all in DrumPadAppTests:

- 36 lines — `GrownUpsSheetWordingTests` (23) and `RootViewStatusTests` (13) call `@MainActor` static wording helpers (`statusText(connection:isMapped:observedCount:)`, `connectionDotLabel(connection:)`, `degradedAudioNote(audioDegraded:)`, `staleRemapRow`, `remapShortfallRow`, `controllerRow(name:)`, `captureFailedRow`, …) from synchronous nonisolated test methods (the classes carry no isolation annotation).
- 8 lines — `PrivacyPromiseWordingTests` references `@MainActor` statics (`HowToConnectView.helpTitle`, `stepBluetoothPairing`, `stepSettingsRecovery`, `stepUSBFallback`, `GrownUpsSheet.memoryOnlyLine`, `emptyActivityRow`) inside `XCTAssertEqual` autoclosures, which stay nonisolated across the XCTest module boundary.
- 10 lines — `AppStateLaunchTests` (already `@MainActor`) interpolates the optional `AppStateLaunch.result` (`Result<AppState, Error>?`) into `XCTFail` messages, producing the `Optional(…)` debug description.

**Approach.** Test-only isolation/message fixes plus a manifest pin; no product code changes.

1. Annotate the `GrownUpsSheetWordingTests` and `RootViewStatusTests` classes with `@MainActor` (the shape `AppStateLaunchTests` already uses; XCTest on this macOS toolchain runs MainActor-isolated test methods). Test bodies, assertions and expected strings stay untouched.
2. `PrivacyPromiseWordingTests`: `@MainActor` on the class, and bind each pinned static to a local `let` before the `XCTAssertEqual` (the autoclosure parameter stays nonisolated regardless of caller isolation, so the local binding — not the annotation alone — is what clears those 8).
3. `AppStateLaunchTests`: make the 10 optional interpolations explicit by wrapping each in `String(describing:)` (e.g. `\(String(describing: launch.result))`) — identical emitted failure text, warning cleared.
4. `Package.swift`: add `swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]` to both `.testTarget`s (`DrumPadCoreTests`, `DrumPadAppTests`). The pending prod sibling plan pins the same flag on the two prod targets through the same mechanism; the edits are additive lines in the same `targets` block, so whichever merges second rebases without design change. DrumPadCoreTests measured zero warnings under the flag, so pinning it too is drift protection, not new work.
5. Pin test: new `StrictConcurrencyManifestTests` in `Tests/DrumPadAppTests`, following `ShippingManifestTests`' `#filePath` → `URL(fileURLWithPath:)` repo-file pattern: read `Package.swift` and assert both test targets' declarations carry `-strict-concurrency=complete`.
6. docs/invariants.md: in the `RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch` section, beside the `ShippingManifestTests` / `SourceImportManifestTests` pins, a bullet pinning the test-target flag to `StrictConcurrencyManifestTests`.

**Files touched.** Package.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, Tests/DrumPadAppTests/RootViewStatusTests.swift, Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift, Tests/DrumPadAppTests/AppStateLaunchTests.swift, Tests/DrumPadAppTests/StrictConcurrencyManifestTests.swift (new), docs/invariants.md.

**Acceptance criteria.**

1. `swift build --build-tests` emits no warning whose location names a file under `Tests/` (before this change: 55, across the four files listed above).
2. `swift test` passes; every wording assertion and expected string in the four test files is byte-identical to before — only class annotations, local bindings and message construction change.
3. Given a `Package.swift` in which either test target's declaration lacks `-strict-concurrency=complete`, `StrictConcurrencyManifestTests` fails (demonstrated by removing the flag locally, watching the test fail, then restoring).
4. The 10 `XCTFail` message texts in `AppStateLaunchTests` are unchanged (`String(describing:)` reproduces the `Optional(…)` rendering).
5. docs/invariants.md names the new pin and its test.

**Plausible-bug guard.** The realistic failure here is factory drift — `makeLive()`
differing from the old `live` constant by a copied-but-altered closure — which no host
test can catch without invoking CoreMIDI; the verbatim-move requirement in criterion 4
exists for that reason. A wrong default (leaving `= .live`) fails the build, and a flag
leaked onto a test target fails criterion 2's output check.

## Done
