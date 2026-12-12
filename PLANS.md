# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### docs/ios-app.md — the repo's "What is where" index of shipped artifacts has drifted and nothing reads it: its `docs/store-screenshots.md` bullet still says the store-listing text is "queued in PLANS.md" although `docs/store-listing.md` is committed in the tree as a DRAFT, and the index omits three shipped docs entirely (`docs/store-listing.md`, `docs/support-page.md`, `docs/app-review-notes.md` — all verified in-tree 2026-12-11, all pinned or authorable but none listed in the index) — a new doc added later lands unlisted the same way while `swift test` stays green, leaving a human navigating the repo by a stale map (verified 2026-12-11: `grep -rn "ios-app" Tests/` finds only failure-message strings in `AssetGeneratorMirrorTests`/`XcodeProjectWiringTests`, no test reads the index; no PLANS-DONE twin — the archive's ios-app entries are three authoring plans that each added one bullet, and the invariants-completeness pin covers `docs/invariants*.md`, not this file) (planned 2026-12-11 by the plan role)

**Goal.** A change that makes `docs/ios-app.md`'s index omit a shipped `docs/*.md` file, cite a path that no longer exists, or keep a stale "queued in PLANS.md" claim fails `swift test` naming the doc and the drift, so the index is corrected in the same change instead of sending a human to stale pointers.

**Approach.** One doc correction plus one new test file, no `Sources/` change:

1. Doc edits in `docs/ios-app.md` (the only doc edits; independent of the in-flight store-screenshots plan, which edits `docs/store-screenshots.md`, and of the m5-runbook plan, which edits tests only):
   - The `docs/store-screenshots.md` bullet's tail — "and how the shots feed the store-listing listing text queued in PLANS.md" — is stale: replace the "queued in PLANS.md" claim with a path citation of `docs/store-listing.md`, keeping the DRAFT/user-edits framing.
   - Add three bullets to the "What is where" list, each describing the file's actual content (verified at main's tip): `docs/store-listing.md` — DRAFT App Store listing metadata (name/subtitle/description field candidates) the user edits before submission in the M5 pass; `docs/support-page.md` — DRAFT App Store support-page copy for the Support URL field, hosted by the user; `docs/app-review-notes.md` — DRAFT App Store Connect "Notes for Review" copy whose claims each name the shipping symbol they ground in. Same bullet pattern as the existing `docs/privacy-policy.md` and `docs/m5-release.md` bullets.
2. New `Tests/DrumPadAppTests/IosAppDocIndexTests.swift` (plain XCTestCase — reads via the shared `readRepoText(_:)` from `RepoRootTestSupport.swift`, same repo-root precedent as `StoreDocGroundingTests`/`PrivacyPolicyGroundingTests`):
   - Test A, index completeness: enumerate `docs/` for `*.md`, skip base names starting with `invariants` (that corpus is auto-indexed by `docs/invariants.md` and pinned by `InvariantsIndexTests`, outside this index's scope) and skip the index file itself (`ios-app.md` — requiring self-citation is noise), and assert every remaining `docs/<name>.md` path appears as a substring of `docs/ios-app.md`'s text. After the doc edits, all eight remaining docs are listed or referenced (m0-capture.md via the Bluetooth MIDI notes section) and the test ships green; a doc added later without an index bullet fails, naming the missing path.
   - Test B, cited paths exist: extract every backtick-quoted token in `docs/ios-app.md` that contains `/` and ends in `.swift`, `.plist`, or `.md`, and assert each resolves to an existing file relative to the repo root — catches a rename or move of any path the index cites (the tokens at main's tip: `Package.swift` has no `/` and is skipped per the contains-`/` rule; `DrumPad/Info.plist`, `DrumPad/PrivacyInfo.xcprivacy` (filtered by extension), `DrumPad/Assets.xcassets/...` (directory, no matching extension), `Sources/DrumPadApp/DrumPadApp.swift`, `DrumPad.xcodeproj` (directory), and the eight `docs/*.md` paths — all resolve).

Deliberately not pinned: `docs/store-listing.md`, `docs/support-page.md`, and `docs/app-review-notes.md`'s wording (all three are user-edit DRAFTs — pinning their copy would force doc churn on every legitimate edit; the index test pins only that the paths are listed and exist), the `xcuserdata/` git-ignore claim, and the `swift Tools/make_*.swift` regeneration commands (instructions, not code claims). Independent of both in-flight entries: neither reads `docs/ios-app.md`'s index.

**Files touched.** `docs/ios-app.md` (the stale bullet tail + three new bullets); new `Tests/DrumPadAppTests/IosAppDocIndexTests.swift`. No `Sources/`, `DrumPad/`, or `docs/invariants*.md` change (the pin is about the index doc, outside the invariants corpus's subsystem scope — the new file's header comment documents it, the repo's pin-test convention, the `StoreDocGroundingTests` precedent).

**Acceptance criteria.**
- `swift test` runs the new tests green against the tree as it stands (every index bullet and cited path verified resolving at main's tip 2026-12-11).
- After the doc edits, `docs/ios-app.md` no longer says the store-listing text is "queued in PLANS.md" and cites `docs/store-listing.md` by path (`grep "queued in PLANS.md" docs/ios-app.md` returns nothing; the phrase's remaining hits in `docs/store-screenshots.md` belong to the in-flight store-screenshots entry).
- Adding a new `docs/foo.md` to the tree without an index bullet (scratch, never committed) turns Test A red naming `docs/ios-app.md` and the missing path; deleting the index's `docs/support-page.md` bullet (scratch) also turns Test A red.
- Renaming or moving a path the index cites (scratch, e.g. `docs/licenses.md`) turns Test B red naming the missing path.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

## Done
