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

**Plausible-bug guard.** The realistic failure here is factory drift — `makeLive()`
differing from the old `live` constant by a copied-but-altered closure — which no host
test can catch without invoking CoreMIDI; the verbatim-move requirement in criterion 4
exists for that reason. A wrong default (leaving `= .live`) fails the build, and a flag
leaked onto a test target fails criterion 2's output check.

## Done
