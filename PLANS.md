# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### PLAN.md §6's architecture tree is pinned only by care: nothing fails `swift test` when a `Sources/` file is added, renamed, or removed without updating it — the clean role already had to repoint stale AppState-split pointers by hand after the extension split (5fc44ac), and the tree's 54 filenames currently match the on-disk listing exactly (set-diff of `Sources/DrumPadCore` + `Sources/DrumPadApp` against the fenced tree block, verified 2026-12-11), so a green pin is available today (planned 2026-12-11 by the plan role)

**Goal.** Make architecture-doc drift fail `swift test`: every `.swift` filename under `Sources/DrumPadCore` and `Sources/DrumPadApp` appears in PLAN.md §6's fenced architecture tree, and every `.swift` filename the tree lists exists on disk.

**Approach.** Add `Tests/DrumPadAppTests/PlanTreeSyncTests.swift`, following the existing text-pin pattern (`RepoRootTestSupport.swift`'s `repoRoot` / `readRepoText` helpers, as `ShippingManifestTests` and `SourceImportManifestTests` use them): read `PLAN.md`, extract the fenced code block in §6 (the tree block — the only fenced block in the file), pull every `*.swift` token from it, and compare that set against the union of filenames in the two `Sources/` directories (directory enumeration via `FileManager`, no new dependency). Put the comparison in a pure helper (set of tree names vs set of disk names → list of missing/extra names) so synthetic drift is unit-tested without editing PLAN.md, mirroring `ShippingManifestTests`'s `*MarkerReportsViolation` helper-test shape. Failure messages name the missing and extra filenames.

**Files touched.** `Tests/DrumPadAppTests/PlanTreeSyncTests.swift` (new); `docs/invariants-app-layer.md` (one bullet in the text-pin guard cluster next to the `ShippingManifestTests` / `SourceImportManifestTests` / `CIWorkflowTests` bullets — the file is at 445 lines, under the 700-line cap).

**Acceptance criteria.**
1. `swift test` is green on the tree as it stands (verified in sync 2026-12-11).
2. A test fails when a `.swift` file exists under either `Sources/` target but its name is absent from PLAN.md §6's tree block, with the failure naming the missing file; a companion test fails the reverse direction (tree lists a name not on disk), naming the extra file.
3. The pure helper's drift cases (one missing, one extra, both, neither) are covered by unit tests over synthetic tree text — no test edits PLAN.md or `Sources/` at runtime.
4. Renaming a file (delete + add) is caught by the same set comparison — the two direction tests cover it; no separate rename logic.
5. `docs/invariants-app-layer.md` gains the pin bullet in the same change, and `InvariantsIndexTests` stays green (line cap intact).

### The Xcode project's shipping-critical wiring is pinned only by prose: `swift test` never reads `DrumPad.xcodeproj/project.pbxproj` (grep of `Tests/` finds the string only in `CIWorkflowTests` comments about the workflow's command line), yet the project file carries four guarantees the docs and the brief make — the app target consumes the pinned `DrumPad/Info.plist` (`INFOPLIST_FILE = DrumPad/Info.plist` + `GENERATE_INFOPLIST_FILE = NO`, the file whose two permission keys `ShippingManifestTests.testPermissionUsageDescriptionKeysPinned` pins), the target stays iPad-only (`TARGETED_DEVICE_FAMILY = 2`, the brief's "No iPhone layout yet"), the deployment floor stays 17.0 (`IPHONEOS_DEPLOYMENT_TARGET = 17.0`, which `docs/ios-app.md` states and the unguarded `.accessibilityAction` calls in `RootView.swift`/`GrownUpsSheet.swift` rely on), and `Sources/DrumPadApp` stays a `PBXFileSystemSynchronizedRootGroup` (`docs/ios-app.md`: "new files are picked up automatically, no project.pbxproj edits") — an Xcode-side edit that repoints the Info.plist, widens the device family, lowers the floor, or drops the synchronized group builds green on the macOS check and ships an app whose permissions, device support, or source set silently changed; the same file's signing step has already drifted once (the user's commit c39704e set `PRODUCT_BUNDLE_IDENTIFIER = com.znation.drumpad.app` and `DEVELOPMENT_TEAM = YT36C89H6N`, while `docs/ios-app.md` still says the bundle id is `com.drumpad.app` and signing "cannot be pre-configured in the repo") (planned 2026-12-11 by the plan role)

**Goal.** Make the Xcode project's shipping-critical wiring fail `swift test` when it
drifts, in the same text-pin style the repo already uses for `Package.swift`
(`PackageSettingsTests`, `StrictConcurrencyManifestTests`), the CI workflow
(`CIWorkflowTests`), and the shipping manifests (`ShippingManifestTests`) — and sync
`docs/ios-app.md`'s signing step to the project file as it is checked in.

**Approach.**

1. New `Tests/DrumPadAppTests/XcodeProjectWiringTests.swift`, using `repoRoot` /
   `readRepoText` from `RepoRootTestSupport.swift` (the shared loader the other
   text-pin tests use). Read `DrumPad.xcodeproj/project.pbxproj` as text; fail with
   a message naming the path when the file is missing or unreadable (the
   `CIWorkflowTests.loadWorkflowText` pattern). Pins, each in its own test method:
   - `testAppTargetConsumesThePinnedInfoPlist` — `INFOPLIST_FILE = DrumPad/Info.plist`
     and `GENERATE_INFOPLIST_FILE = NO` each appear exactly twice (the app target's
     Debug and Release configurations; verified counts on main 2026-12-11), so the
     Info.plist whose permission keys `ShippingManifestTests` pins is the one the
     app target actually ships.
   - `testAppTargetIsIPadOnly` — `TARGETED_DEVICE_FAMILY = 2` appears exactly twice
     (Debug + Release), matching the brief's iPad-first constraint and
     `docs/ios-app.md`'s "iPad-only".
   - `testDeploymentFloorIsSeventeen` — every `IPHONEOS_DEPLOYMENT_TARGET` line in
     the file reads `17.0` (verified: 4 occurrences on main — project-level and
     target-level, Debug and Release); a lowered floor fails the pin, and the
     failure message notes the unguarded iOS-17 APIs in the app sources.
   - `testAppSourcesStayFileSystemSynchronized` — a
     `PBXFileSystemSynchronizedRootGroup` whose `path = Sources/DrumPadApp` exists,
     and the `DrumPad` native target's `fileSystemSynchronizedGroups` list
     references that group's object id, so new `Sources/DrumPadApp` files keep
     joining the app target without pbxproj edits.
   - `testSharedSchemeBuildsTheAppTarget` —
     `DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme` exists and names
     `BlueprintName = "DrumPad"` with `BuildableName = "DrumPad.app"`, the scheme
     `CIWorkflowTests.testXcodeBuildRunsAfterTest` already pins CI to run.
   Deliberately NOT pinned: `PRODUCT_BUNDLE_IDENTIFIER`, `DEVELOPMENT_TEAM`,
   `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` — those are the user's signing /
   release choices (the docs say so), and pinning them would fail on every legitimate
   change.
2. Sync `docs/ios-app.md` step 2 ("Run on a simulator or a real iPad") to the
   checked-in project: the bundle id is `com.znation.drumpad.app` with a development
   team already configured (`DEVELOPMENT_TEAM` in the project file); keep the
   guidance that a different team can be picked in *Signing & Capabilities*, and
   drop the now-false "it cannot be pre-configured in the repo" claim. Add one
   sentence to the same step (or the "What is where" `DrumPad.xcodeproj` bullet)
   naming `XcodeProjectWiringTests` as the pin for the Info.plist wiring, device
   family, deployment floor, synchronized group, and scheme.
3. No `Sources/`, `Package.swift`, or workflow changes; the macOS check compiles and
   runs the new test file (directory-based test target, no `Package.swift` edit).

**Files touched.** New: `Tests/DrumPadAppTests/XcodeProjectWiringTests.swift`.
Edited: `docs/ios-app.md` (signing-step sync + one pin sentence).

**Acceptance criteria.**

1. `swift test` passes, and each pin fails on its own injected drift: repointing
   `INFOPLIST_FILE` (or flipping `GENERATE_INFOPLIST_FILE` to `YES`), changing
   `TARGETED_DEVICE_FAMILY` to `1,2` or `1`, lowering any
   `IPHONEOS_DEPLOYMENT_TARGET` below `17.0`, deleting the synchronized group or its
   target reference, or deleting the shared scheme each turns the suite red with the
   failing test naming the setting and the file — verified by the implementer with
   one temporary edit per pin, reverted before commit.
2. Deleting `DrumPad.xcodeproj/project.pbxproj` or the scheme file fails the suite
   with a message naming the path (missing-file drift, not a raw read error).
3. The new test file asserts nothing about `PRODUCT_BUNDLE_IDENTIFIER`,
   `DEVELOPMENT_TEAM`, `MARKETING_VERSION`, or `CURRENT_PROJECT_VERSION` — a reviewer
   grepping the file for those four names finds no pin (they stay the user's to
   change).
4. `docs/ios-app.md` no longer states the bundle id is `com.drumpad.app` or that
   signing cannot be pre-configured; it names the checked-in bundle id and team and
   points at `XcodeProjectWiringTests` for the wiring guarantees.
5. `InvariantsIndexTests`, `CIWorkflowTests`, and `ShippingManifestTests` stay green
   (no overlap: this plan adds one test file and one doc file; the queued test-split
   plan touches different files).

## Done
