# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The production build carries its two Swift-6 concurrency errors invisibly: DrumPadCore and DrumPadApp build warning-free under `-strict-concurrency=complete`, and the flag is pinned in Package.swift (planned 2026-12-11 by the plan role)

**Goal.** Make the project's declared check (`swift build`) enforce strict-concurrency
checking on both production targets, and clear the two production warnings it surfaces
today, so a future toolchain that turns these into errors finds nothing to break and a
new concurrency regression surfaces at build time instead of in review.

**Measured starting point.** `swift build -Xswiftc -strict-concurrency=complete` on
main's tip compiles clean (exit 0) with exactly four warnings at two production sites:
`static property 'defaultKit' is not concurrency-safe because non-'Sendable' type
'KitAssignment' may have shared mutable state` (×2) and `static property 'live' is not
concurrency-safe because non-'Sendable' type 'MIDILinkBackend' may have shared mutable
state` (×2) — both flagged "an error in the Swift 6 language mode". The test targets
add 106 more warnings under the same flag (MainActor-isolated `GrownUpsSheet` row
helpers called from nonisolated XCTest, optional string interpolation, local
`MIDIEndpointInfo` lets); those are explicitly out of scope — a follow-up sweep, not
this plan.

**Approach.**

1. `Package.swift`: add `swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]`
   to the `DrumPadCore` and `DrumPadApp` targets only. Test targets stay unflagged so
   `swift test` output is unchanged. The flag is a host-check lint: the Xcode/iOS build
   compiles the sources directly (PBXFileSystemSynchronizedRootGroup) and does not read
   Package.swift, but the conformance fixes below apply to every build.
2. `Sources/DrumPadCore/KitAssignment.swift`: declare `public struct KitAssignment: Sendable`.
   Both stored members are already Sendable (`[Int: KitSound]` with `KitSound: Sendable`,
   and `String`), so the `defaultKit` static-let warning clears with the conformance.
3. `Sources/DrumPadApp/MIDILink.swift`: replace `static let live = MIDILinkBackend(...)`
   with `static func makeLive() -> MIDILinkBackend` whose body is the constant's body moved
   verbatim (the same eight lifecycle closures: `createClient`, `createPort`,
   `disposeClient`, `sourceCount`, `source`, `stringProperty`, `connectSource`,
   `disconnectSource` — no shared state per call, which is what clears the warning);
   update the `init(appState:backend:)` default to `= .makeLive()` and the doc-comment
   reference to `MIDILinkBackend.live`. Do not make the closure members `@Sendable`:
   `MIDILinkStartTests` fakes capture a `Recorder`, which `@Sendable` closures cannot do,
   and reworking the fakes is a second change.
4. Pins, both following the existing manifest-test pattern (walk up from `#filePath` to
   the repo root like `SourceImportManifestTests`/`ShippingManifestTests`):
   - `Tests/DrumPadCoreTests/KitAssignmentTests.swift`: a compile-time Sendable pin — a
     generic helper constrained `T: Sendable` called with `KitAssignment.self`, so removing
     the conformance fails `swift test` at compile time.
   - New `Tests/DrumPadAppTests/PackageSettingsTests.swift`: reads `Package.swift` and
     asserts both production targets' `swiftSettings` carry `-strict-concurrency=complete`
     (and that no test target carries it), so dropping the lint fails `swift test`.
5. `docs/invariants.md`: add a bullet beside the `SourceImportManifestTests` manifest pin
   (RootView + GrownUpsSheet + DrumPadApp section) stating the guarantee: both production
   targets compile with `-strict-concurrency=complete` and are warning-free; pinned by
   `PackageSettingsTests` and the build itself.

**Files touched.** `Package.swift`, `Sources/DrumPadCore/KitAssignment.swift`,
`Sources/DrumPadApp/MIDILink.swift`, `Tests/DrumPadCoreTests/KitAssignmentTests.swift`,
new `Tests/DrumPadAppTests/PackageSettingsTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Plain `swift build` — which now carries the flag via Package.swift — compiles both
   production targets and prints zero warnings (measured before this change: the four
   warnings above; after: none).
2. `swift test` stays green and its test-target compilation is unchanged: no test target
   gets the flag, so the 106 measured test-side warnings do not appear in the check's
   output.
3. Removing `KitAssignment`'s `Sendable` conformance, or removing the flag from either
   production target in Package.swift, fails `swift test` (the two pins in criterion 4 of
   the approach).
4. `MIDILink(appState:)` built without a backend argument still gets the live CoreMIDI
   backend: `makeLive()`'s body is the moved `live` constant verbatim (reviewer-checkable
   diff), and `MIDILinkTests`/`MIDILinkStartTests` — which inject fake backends through
   `init(appState:backend:)` — pass unmodified.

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
