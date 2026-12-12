# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### Pin BRIEF.md's permission constraint to the Info.plist keys the app ships (planned 2026-12-11 by the plan role)

**Goal.** BRIEF.md is the only top-level doc no test reads (grep of `Tests/` for `BRIEF` returns
nothing), yet it is the project's stated reason to exist and its Constraints section pins the app's
permission surface. The 2026-12-11 permission widening (microphone-only → microphone + Bluetooth,
user-approved Option 1) landed in BRIEF.md and `DrumPad/Info.plist`, but nothing stops BRIEF.md
from silently drifting from the shipped manifest again — the same drift class the
StoreListing/PrivacyPolicy grounding tests exist to stop.

**Approach.** Add one test file following the `PrivacyPolicyGroundingTests` pattern, using
`RepoRootTestSupport`'s `readRepoText` / `loadPlist`:

1. `testBriefNamesTheOnlyPermissions` — assert BRIEF.md's Constraints section contains the exact
   contract line `Privacy-clean: App Store label "Data Not Collected"; Microphone and Bluetooth are
   the only permissions.`
2. `testBriefPermissionsMatchShippedManifest` — load `DrumPad/Info.plist` via `loadPlist`, filter
   keys with the `hasSuffix("UsageDescription")` filter (same as
   `ShippingManifestTests.testPermissionUsageDescriptionKeysPinned`), and assert BRIEF.md's
   permission line names exactly the permission families those keys declare (Microphone ↔
   `NSMicrophoneUsageDescription`, Bluetooth ↔ `NSBluetoothAlwaysUsageDescription`): no declared
   family unnamed, no named family absent from the plist.

Constraint: the tests read BRIEF.md and Info.plist only — never the README brief block. The README
block currently disagrees with BRIEF.md pending a user-side edit; a test that reads it would be red
at merge day and would make the suite depend on a user action.

**Files touched.** `Tests/DrumPadAppTests/BriefGroundingTests.swift` (new; stays under the
`TestTreePolicyTests` line cap). No source or doc changes.

**Acceptance criteria.**

- `swift test` passes with the new file present; both tests pass against BRIEF.md and Info.plist as
  they stand on main.
- Editing BRIEF.md's permission line to name a permission the plist lacks (e.g. adding "Location")
  makes `testBriefPermissionsMatchShippedManifest` fail with a message naming both sides.
- Editing BRIEF.md's line to drop "Bluetooth" makes both tests fail.
- Neither test reads README.md.

## Done
