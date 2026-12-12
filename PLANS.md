# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### docs/m5-release.md — the M5 shipping runbook a human actually follows at submission — cites repo-internal contracts by exact name (`AppVersion.summary(from:)`, `GrownUpsSheetWording.latencyRow`, `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest`, the `AssetFreshnessTests` class, and a headless `xcodebuild` line described as "exactly as `.github/workflows/ci.yml` runs it") — but no test reads the doc: a rename or move of any cited symbol or test, or a change to the workflow's command, leaves the shipping pass silently misdirecting the user while `swift test` stays green (verified 2026-12-11: `grep -rn "m5-release" Tests/` is empty; no PLANS-DONE twin — the finished xcodebuild-agreement plan pins `docs/ios-app.md` ↔ CI only, and `CIWorkflowTests`' `documentedHeadlessBuildCommand()` reads only docs/ios-app.md) (planned 2026-12-11 by the plan role)

**Goal.** A change that would make the M5 runbook cite something that no longer exists, or describe a headless build command different from the one CI runs, fails `swift test` naming the doc and the citation, so the runbook is corrected in the same change instead of being followed blindly at shipping time.

**Approach.** Two test additions, no docs edits:

1. `Tests/DrumPadAppTests/CIWorkflowTests.swift`: add `testM5RunbookHeadlessBuildMatchesCi`, mirroring the file's existing `testDocumentedHeadlessBuildMatchesCi` and reusing its `loadWorkflowText()`/`codeLines()`/`normalizedCommand(_:)` helpers: extract the fenced block in `docs/m5-release.md` §2 that follows the `- Headless Xcode build, exactly as` prose (a new private helper shaped like `documentedHeadlessBuildCommand()`, with the path and prose anchor swapped), and assert equality with the workflow's single `xcodebuild` `run:` line (prefix stripped), failure messages printing both normalized commands and their sources. The two commands are identical at main's tip (verified: ci.yml's `run:` line and the docs fenced block carry the same one-line text), so the test ships green.
2. New `Tests/DrumPadAppTests/M5RunbookGroundingTests.swift` (plain XCTestCase — no MainActor statics involved): read `docs/m5-release.md` via the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`). Test A: extract every backtick-quoted `Sources/…swift` path from the doc and assert each exists relative to the repo root (catches file moves/renames; the two paths cited today are `Sources/DrumPadApp/AppVersion.swift` and `Sources/DrumPadApp/GrownUpsSheetWording.swift`). Test B, a citation table of (snippet, containing file) pairs verified resolving at main's tip 2026-12-11: `AppVersion.summary(from:)` ↔ `Sources/DrumPadApp/AppVersion.swift`, `GrownUpsSheetWording.latencyRow` ↔ `Sources/DrumPadApp/GrownUpsSheetWording.swift`, `testRequiredReasonSourceUsageIsDeclaredInManifest` ↔ `Tests/DrumPadAppTests/ShippingManifestTests.swift`, `AssetFreshnessTests` ↔ `Tests/DrumPadAppTests/AssetFreshnessTests.swift` — for each entry assert the snippet is a substring of BOTH the normalized doc text (whitespace runs collapsed) AND the cited file's text, so a rename on either side fails, naming the doc, the citation, and the file.

Deliberately not pinned: the MARKETING_VERSION/CURRENT_PROJECT_VERSION values and the DEVELOPMENT_TEAM/PRODUCT_BUNDLE_IDENTIFIER values — the doc explicitly delegates those to the user (§1 says "currently", §3 says the signing values are the user's to change), so pinning them would force doc edits on every legitimate bump; the §12 criteria board is prose mapped to PLAN.md; the licenses/asset re-run lines are instructions, not code claims.

**Files touched.** `Tests/DrumPadAppTests/CIWorkflowTests.swift` (one new test method + one private extraction helper); new `Tests/DrumPadAppTests/M5RunbookGroundingTests.swift`. No `Sources/`, `docs/`, `.github/`, or `docs/invariants*.md` change (the pin is about the runbook doc, outside the invariants corpus's subsystem scope — the new file's header comment documents it, the repo's pin-test convention, the StoreDocGroundingTests precedent).

**Acceptance criteria.**
- `swift test` runs the new tests green against the tree as it stands (every citation pair and both xcodebuild commands verified resolving/identical at main's tip 2026-12-11).
- Renaming `GrownUpsSheetWording.latencyRow` (or the `ShippingManifestTests` test method) — updating its in-repo references the way a real rename would — turns the suite red with a failure naming `docs/m5-release.md` and the stale citation; reverting turns it green again (scratch edits, never committed).
- Editing the fenced xcodebuild block in `docs/m5-release.md` (scratch, e.g. `-scheme DrumPad2`) turns the new CIWorkflowTests test red with a message printing both normalized commands; likewise editing the workflow's `xcodebuild` `run:` line in scratch.
- Moving or renaming a `Sources/DrumPadApp/*.swift` file the doc cites (scratch) turns Test A red naming the missing path.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

## Done
