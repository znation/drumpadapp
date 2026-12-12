# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### docs/store-screenshots.md — the screenshot capture runbook the user follows in the simulator before submission — grounds each of its six recommended screens in a cited source file and claims `DrumPad/Info.plist`'s `UISupportedInterfaceOrientations~ipad` leads with the two landscape orientations — but no test reads the doc: a rename or move of any cited file, a Section or comment the cited file no longer contains, or an orientation reorder fails nothing while `swift test` stays green, leaving the runbook sending the user to source that no longer renders the shot (verified 2026-12-11: `grep -rn "store-screenshots" Tests/` is empty — the shipped `StoreDocGroundingTests.swift` pins only `docs/support-page.md` and `docs/app-review-notes.md`; no PLANS-DONE twin — the archive's store-screenshots entries are the authoring plan, done, and the support-page plan noting a pin would follow) (planned 2026-12-11 by the plan role)

**Goal.** A change that would make the screenshots runbook cite a file that no longer exists, point an entry at source that no longer contains the mechanism it names, or misstate the shipped orientation order, fails `swift test` naming the doc and the citation, so the runbook is corrected in the same change instead of being followed blindly on capture day.

**Approach.** One small doc correction plus one new test file, no `Sources/` change:

1. Doc correction in `docs/store-screenshots.md`: the two "the store-listing draft queued in PLANS.md (written as `store-listing`, not yet in the tree)" references (the header blockquote and the "How the shots serve the listing" section) are stale — `docs/store-listing.md` exists in the tree as the user-edit DRAFT it describes. Replace both with a path citation of `docs/store-listing.md`, keeping the "user edits the copy" framing. No other doc text changes.
2. New `Tests/DrumPadAppTests/StoreScreenshotsGroundingTests.swift` (plain XCTestCase — no MainActor statics involved; reads via the shared `readRepoText(_:)` from `RepoRootTestSupport.swift`, same repo-root precedent as `StoreDocGroundingTests`):
   - Test A, cited paths exist: extract every backtick-quoted token in the doc that contains a `/` and ends in `.swift`, `.plist`, or `.md`, and assert each resolves to an existing file relative to the repo root. Catches a move or rename of any cited file. At main's tip the doc cites `Sources/DrumPadApp/RootView.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Sources/DrumPadCore/GridSessionState.swift`, `Sources/DrumPadApp/RecordingGesture.swift`, `Sources/DrumPadApp/BluetoothStatus.swift`, `DrumPad/Info.plist`, `docs/ios-app.md`, `docs/m5-release.md` — all exist, plus `docs/store-listing.md` after correction 1.
   - Test B, entry-anchor table: a hardcoded table of (cited file, anchor substring) pairs, each verified resolving at main's tip 2026-12-11 — `Sources/DrumPadApp/RootView.swift` ↔ `statusText` (the `Self.statusText` call site rendering the status line), `RootView.swift` ↔ `Session-recording marker` (the corner-dot comment), `GrownUpsSheet.swift` ↔ `Remap`, `Master volume`, `Sounds` (the three Section titles), `GridSessionState.swift` ↔ `defaultFlashDurationSeconds` (the flash timing), `RootView.swift` ↔ `flashingPads` (the mirror the doc names), `RecordingGesture.swift` ↔ `captureArmed` (the armed-gesture state), `BluetoothStatus.swift` ↔ `blocker` (the blocker seam), `RootView.swift` ↔ `HowToConnectView` (the connection help). For each pair assert the anchor is a substring of the cited file's text AND the cited path is a substring of the doc's whitespace-normalized text — both directions, so a rename inside a file fails and so does deleting or re-pointing the doc's `Source:` line. Note: the doc's entry 1 cites `RootView.swift` for `RootView.statusText`, whose definition lives in `RootViewWording.swift` (an `extension RootView`); the anchor `statusText` is deliberately the bare call-site name that appears literally in `RootView.swift`, the file the entry names as what renders the screen — no doc edit needed and no extension-resolution logic in the test.
   - Test C, orientation claim: parse `DrumPad/Info.plist` with `PropertyListSerialization` (loader local to this file, the `ShippingManifestTests.loadPlist` precedent) and assert `UISupportedInterfaceOrientations~ipad`'s array begins with `UIInterfaceOrientationLandscapeLeft` then `UIInterfaceOrientationLandscapeRight` — the doc's "leads with" claim. Failure messages name the doc and the drifted citation or key.

Deliberately not pinned: shot selection and order (the doc header makes them the user's call), pixel dimensions (the doc explicitly refuses to hardcode them), the `xcrun simctl` command and the ⌘←/⌘→ shortcuts (instructions, not code claims), and `docs/store-listing.md`'s contents (a user-edit DRAFT — pinning its wording would force doc churn on every legitimate edit; Test A pins only that the path exists). Independent of the in-flight entries: neither `PrivacyPolicyGroundingTests` nor `M5RunbookGroundingTests`/`CIWorkflowTests` reads this doc.

**Files touched.** `docs/store-screenshots.md` (the two stale store-listing references); new `Tests/DrumPadAppTests/StoreScreenshotsGroundingTests.swift`. No `Sources/`, `DrumPad/`, or `docs/invariants*.md` change (the pin is about the runbook doc, outside the invariants corpus's subsystem scope — the new file's header comment documents it, the repo's pin-test convention, the `StoreDocGroundingTests` precedent).

**Acceptance criteria.**
- `swift test` runs the new tests green against the tree as it stands (every cited path, anchor pair, and the orientation order verified resolving at main's tip 2026-12-11).
- Renaming `HowToConnectView` (or the `Session-recording marker` comment text) in `Sources/DrumPadApp/RootView.swift` — updating its in-repo references the way a real rename would — turns the suite red with a failure naming `docs/store-screenshots.md`, the entry, and the stale anchor; reverting turns it green again (scratch edits, never committed).
- Moving or renaming a cited `Sources/DrumPadApp/*.swift` file (scratch) turns Test A red naming the missing path; deleting one entry's `Source:` path from the doc (scratch) turns Test B's doc-side direction red.
- Reordering `DrumPad/Info.plist`'s `UISupportedInterfaceOrientations~ipad` to lead with Portrait (scratch, never committed) turns Test C red naming the doc's orientation claim.
- The doc no longer says the store-listing draft is "queued in PLANS.md" or "not yet in the tree", and cites `docs/store-listing.md` by path; deleting that file (scratch) turns Test A red.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

## Done
