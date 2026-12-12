# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### Pin the launch-screen wiring docs/ios-app.md claims to the shipped manifest and asset catalog (planned 2026-12-11 by the plan role)

**Goal.** `docs/ios-app.md`'s "What is where" Info.plist/launch-screen bullets make three
shipping-critical claims no test reads (grep of `Tests/` for `UILaunchScreen`/`storyboard` returns
nothing; `ShippingManifestTests` pins permissions, export compliance, orientations, and privacy
promises — not the launch wiring): `DrumPad/Info.plist` carries a `UILaunchScreen` dictionary with
`UIImageName` = `LaunchScreen` and `UIColorName` = `LaunchBackground`; those names resolve against
`DrumPad/Assets.xcassets`; and no launch storyboard exists in the tree. The 2026-12-09 branded
launch-screen plan (PLANS-DONE) built this wiring, and the doc itself warns of the regression it
stops: without it every launch shows iOS's default plain-white screen instead of the dark pad-grid.
An Xcode-side or plist edit that drops or renames any piece builds green on the macOS check while
shipping the white flash.

**Approach.** One new test file `Tests/DrumPadAppTests/LaunchScreenWiringTests.swift` (plain
XCTestCase, Foundation only — `loadPlist` and `readRepoText` from `RepoRootTestSupport.swift`),
in the single-purpose-file style of `StoreScreenshotsGroundingTests`; the header comment cites the
`docs/ios-app.md` bullet it grounds and the pin-test convention:

1. `testInfoPlistLaunchScreenWiring` — `loadPlist("DrumPad/Info.plist")`; assert a
   `UILaunchScreen` dictionary exists with `UIImageName` == "LaunchScreen" and `UIColorName` ==
   "LaunchBackground"; each failure names the missing key and the expected value.
2. `testLaunchScreenAssetNamesResolve` — assert the directories
   `DrumPad/Assets.xcassets/LaunchScreen.imageset` and
   `DrumPad/Assets.xcassets/LaunchBackground.colorset` exist under the repo root, so both plist
   names resolve in the asset catalog at build time; failure names the missing path.
3. `testNoLaunchStoryboardInTree` — enumerate the repo tree (excluding `.git`) and assert no
   `*.storyboard` file exists: the doc claims "no launch storyboard", and iOS would prefer one over
   `UILaunchScreen` if added; failure names each storyboard path found.

The contract names are hardcoded on both sides (plist expectations and doc bullet), the convention
of `M0LogFormatAgreementTests` — a rename on either side turns the test red.

Deliberately not pinned: the `CFBundleIconName`-absent claim (icon naming is an asset-catalog
detail with no behavioral regression path), the regeneration commands and manual-check wording
(instructions, not code claims), and `AssetFreshnessTests`/`AssetGeneratorMirrorTests` coverage of
the generated pixels (already shipped).

**Files touched.** `Tests/DrumPadAppTests/LaunchScreenWiringTests.swift` (new; stays under the
`TestTreePolicyTests` 700-line cap). No `Sources/`, `DrumPad/`, or `docs/` change — the wiring is
correct at main's tip (Info.plist carries the dictionary; both asset sets exist; `find` for
`*.storyboard` is empty), so only the pin is missing.

**Acceptance criteria.**

- `swift test` passes with the new file present; all three tests are green against the tree as it
  stands on main.
- Deleting the `UILaunchScreen` dictionary from `DrumPad/Info.plist` (or changing `UIImageName`'s
  value) makes `testInfoPlistLaunchScreenWiring` fail with a message naming the key and expected
  value.
- Renaming `LaunchBackground.colorset` makes `testLaunchScreenAssetNamesResolve` fail, naming the
  missing path.
- Adding any `*.storyboard` file makes `testNoLaunchStoryboardInTree` fail, naming the path.
- Neither new test nor any existing test's behavior changes: no `Sources/` or `docs/` file is
  touched by this change.

## Done
