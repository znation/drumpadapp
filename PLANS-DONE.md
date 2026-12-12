# Done plans

Finished plans, newest first, moved here by tumwater from PLANS.md's `## Done`. This file
only grows: search it with grep, or read one entry by its line range. Never read it whole.

## Done

### Pin the launch-screen wiring docs/ios-app.md claims to the shipped manifest and asset catalog (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### Pin BRIEF.md's permission constraint to the Info.plist keys the app ships (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### `docs/store-listing.md` states every App Store field candidate's character count in prose ("`DrumPad: 16-Pad Drum Toy` (24 characters)", the 28-character subtitle, the 68-character keywords) and Apple's limits (30/30/100), but no test reads the doc: the counts and limits are checkable arithmetic, and a candidate edited without its count — or pasted over Apple's limit — fails nothing while `swift test` stays green, sending the user to App Store Connect with a field the store rejects (verified 2026-12-11: the only test naming the doc is `StoreScreenshotsGroundingTests`, which pins the path exists, not its content; the five candidates' counts are correct at main's tip — 7/24/23/28/68; no PLANS-DONE twin — the archive's store-listing mentions are "deliberately not pinned" scope notes from the support-page and ios-app-index plans, none pinning the arithmetic) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Pin `docs/store-listing.md`'s checkable claims — each field candidate's stated character count and Apple's per-field limits — so the M5 submission pass can't paste an over-limit or miscounted field because a doc edit drifted.

**Approach.** One new grounding test, same shape as `StoreDocGroundingTests.testReviewNotesCiteExistingFiles` / `StoreScreenshotsGroundingTests.testCitedPathsExist`: read the doc via `RepoRootTestSupport.readRepoText("docs/store-listing.md")`, parse the backtick-quoted candidates that carry a "(N characters)" annotation in the App name / Subtitle / Keywords sections, and assert (a) each candidate's actual `count` equals its stated N, and (b) each section's candidates stay within the limit the doc itself states for that field (name 30, subtitle 30, keywords 100 — read the limits from the doc's own "Apple's limit:" lines rather than hardcoding, so a limit change in the doc propagates). Failure messages name the candidate, its stated count, and its actual count.

This pins arithmetic only, never wording: the doc stays a user-edit DRAFT (the archive's "deliberately not pinned" decisions covered the copy — this plan deliberately does not touch copy, and a legitimate reword that keeps every count true passes).

**Files touched.** New `Tests/DrumPadAppTests/StoreListingGroundingTests.swift` only. No `docs/store-listing.md` edit needed (the counts are correct at main's tip), no `Sources/` change, no `docs/invariants*.md` change (a `docs/` store-copy pin, outside the invariants corpus's subsystem scope — the `StoreDocGroundingTests` precedent; the new file's header comment documents it).

**Acceptance criteria.**

1. At main's tip `swift test` is green: the new test parses all five annotated candidates (three name, one subtitle, one keywords) from `docs/store-listing.md` and every stated count matches the candidate's actual character count, every candidate within its stated Apple limit.
2. Editing a candidate string without updating its "(N characters)" annotation (e.g. lengthening `DrumPad` to 8 characters while the doc still says 7) fails the test, naming the candidate, the stated count, and the actual count.
3. A candidate that exceeds its field's stated limit (e.g. a 31-character name candidate) fails the test even when its count annotation is correct, naming the field and the limit.
4. `docs/store-listing.md`'s wording is unchanged by this plan: the test asserts no literal copy string, so a reword that keeps every count and limit true passes `swift test`.

Independent of everything waiting: no other entry touches `docs/store-listing.md` or adds a test that reads it.

### The support page parents read when pads go silent predates the degraded-audio note and says nothing about it: `docs/support-page.md`'s "When pads stop sounding, or Bluetooth is off" section covers the status line, the Bluetooth blocker, and the grown-ups-sheet rows, but not the main-screen note the app has shown since the 2026-12-11 silent-pads bugfix — `RootView.degradedAudioNote(audioDegraded:)`'s "Audio unavailable — pads are silent; retrying on the next foreground return" (pinned by `RootViewStatusTests`, rendered in `RootView`'s status area, held for `retryAudio()` on every foreground return via `AppStateLaunch.sceneBecameActive()`) — so a parent whose iPad shows exactly that note finds no guidance in the page they were told to read, while `StoreDocGroundingTests.quoteTable()` pins the section's other quoted wording but nothing covers this note's absence (verified 2026-12-11: `grep -i "audio unavailable" docs/support-page.md` is empty; no PLANS-DONE twin — the archive's support-page entries are the authoring plan and the quote-pin plan, and the archive's degraded-audio mentions are the source-side refused-MIDI-start plan, none touching the support page's troubleshooting section) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A parent whose iPad shows the degraded-audio note finds an explanation and a next step in the hosted support page, and a wording drift on either side — the doc's quote or the shipped static — fails `swift test` naming the doc, the snippet, and the producing static.

**Approach.** One doc bullet, one quote-table row; no `Sources/` change:

1. `docs/support-page.md`, "When pads stop sounding, or Bluetooth is off" section: add a bullet after the "Status line" bullet (grouping the two main-screen signals), quoting the shipped note verbatim — "Audio unavailable — pads are silent; retrying on the next foreground return" — and giving the grounded next step: background the app and bring it back to the foreground to retry the audio bring-up (the behavior the note's own wording promises — `sceneBecameActive()` runs the held `retryAudio()` on every foreground return), and if the note persists after a retry, use the section's "Getting help" contact. Parent-facing wording; it promises nothing beyond what the app does (the doc's own DRAFT rule).
2. `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`: extend `quoteTable()` with one row binding the new snippet to `RootView.degradedAudioNote(audioDegraded: true)`'s output — bind the MainActor-isolated static to a local first (the file's existing pattern for `RootView.micPromptMessage`/`RootView.statusText`), producer name `"RootView.degradedAudioNote(audioDegraded: true)"`. The existing bidirectional assertion (snippet in the normalized doc AND in the normalized static output) then covers the new quote with no test-logic change.

Deliberately not pinned or changed: the note's own wording (already pinned by `RootViewStatusTests`' exact-string assertion), the section's existing bullets, and `docs/store-listing.md`/`docs/app-review-notes.md` content (user-edit DRAFTs the repo deliberately leaves unpinned — the support page's quoted wording is the established pinned subset, per this test file's header). Independent of the in-flight M0 entry: it reads `docs/m0-capture.md` and `MIDIDiagnostics.swift`, neither of which this touches.

**Files touched.** `docs/support-page.md` (one new bullet); `Tests/DrumPadAppTests/StoreDocGroundingTests.swift` (one `quoteTable()` row). No `Sources/`, `Tools/`, or `docs/invariants*.md` change (the store-copy pin is outside the invariants corpus's scope — the test file's header convention).

**Acceptance criteria.**
- `grep -i "audio unavailable" docs/support-page.md` hits a bullet inside the "When pads stop sounding, or Bluetooth is off" section, and the bullet names the foreground-return retry and the help contact.
- `swift test` runs `testSupportPageQuotesMatchShippingWording` green with the extended table: the normalized snippet resolves in both the normalized `docs/support-page.md` text and the normalized output of `RootView.degradedAudioNote(audioDegraded: true)` ("Audio unavailable — pads are silent; retrying on the next foreground return").
- Editing the doc's quote or the static's wording (scratch, never committed) turns the test red naming `docs/support-page.md`, the snippet, and the producer respectively — the two-sided drift the table exists to catch.
- The table's existing rows are unchanged and still pass, and the test file stays under the `TestTreePolicyTests` 700-line cap (137 lines at 2026-12-11).

### The M0 capture runbook's filter contract is the one piece of the capture path nothing pins: `docs/m0-capture.md` tells the user to capture with `subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"` while `Sources/DrumPadApp/MIDIDiagnostics.swift`'s `withMIDILog` constructs that Logger — but no test reads either side's pairing (`grep -rn "com.drumpad" Tests/` is empty; `M0LogFormatAgreementTests` pins the four line formats, field names, runbook skeletons, and tool delimiters, not the subsystem/category pair), so a Logger rename turns the user's M0 hardware session into a silently empty report — the exact failure that file's header warns about — and separately the runbook's `log collect` procedure produces a binary archive that `Tools/m0_capture_report.swift` cannot read (it requires a UTF-8 text path) with no conversion step documented (verified 2026-12-11; no PLANS-DONE twin — the archive's M0 entries are the authoring plan, the log-line contract pin, and the capture-tool plan, none touching the capture filter or the archive bridge) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A change that makes the Logger's subsystem/category drift from the runbook's capture predicate, or that leaves the runbook's `log collect` procedure without its archive-to-text bridge, fail `swift test` naming the drifted site or leave the user's M0 capture path broken end-to-end.

**Approach.** One test extension, one doc correction, one invariants wording touch; no `Sources/` or `Tools/` change:

1. Extend `Tests/DrumPadAppTests/M0LogFormatAgreementTests.swift` with a "Site 4: the capture filter" section (same file — `docs/invariants.md`'s M0 bullet already names it as the M0 contract's co-pin; the file's header comment grows from "three sites" to four): a new `testLoggerDeclaresTheCaptureFilterTheRunbookQueries` holding the expected pair `("com.drumpad.DrumPadApp", "MIDI")` hardcoded — the Logger's values and the runbook's predicate values hardcoded on both sides, so a rename that moves only one side turns the test red — asserting, each failure naming the drifted file and the missing literal (this file's convention):
   - (a) `Sources/DrumPadApp/MIDIDiagnostics.swift` contains the Logger call-site literal `subsystem: "com.drumpad.DrumPadApp", category: "MIDI"` — the only Logger construction in that file (inside `withMIDILog`; `AudioBringUp.swift`'s same-subsystem `Audio`-category logger is a different channel outside the M0 predicate's scope, and the test does not reach for it);
   - (b) `docs/m0-capture.md` contains the Console.app search predicate `subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"` verbatim;
   - (c) the §3 intro bullets still name both values: `**subsystem** `com.drumpad.DrumPadApp`` and `**category** `MIDI``.
   The parenthetical `log stream` aside carries the same pair wrapped across a line break; the test deliberately does not pin the aside's wrapped spelling (a whitespace-brittle match on prose would fail on reflow; the Console predicate and bullets already pin the pair) — the test's comment records this.
2. `docs/m0-capture.md` §3: after the `log collect` code block, add the bridge the procedure currently lacks — `log collect` writes a binary archive and the report tool reads a UTF-8 text path, so the runbook gains the conversion command (`log show drumpad.logcollect --predicate 'subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"' --level debug > drumpad-capture.log`) and says to run `swift Tools/m0_capture_report.swift` on the converted file. No tool change: the tool's failure on a non-text input is already loud (exit 1, "cannot read input file: <path>", pinned by `testUnreadableAndGarbageInputFailWithMessageNamingPath` in `M0CaptureReportTests`).
3. `docs/invariants.md`'s M0 bullet ("...co-pinned by `M0LogFormatAgreementTests` ..., which fails when the logger, runbook table, and tool scan substrings drift apart"): a same-line wording touch adding the capture filter to the list ("the logger, its capture-filter declaration, the runbook table, and the tool scan substrings") — same line count, keeping the file under the 700-line cap (`InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`; the file was 688 lines at 2026-12-11).

Deliberately not pinned: the bridge command's exact spelling and placement (an instruction, not a code claim — the `docs/licenses.md` §2 regeneration commands and the `docs/ios-app.md` regen lines set the precedent), the `log stream` aside's wrapped predicate spelling, and the tool's directory-input failure message (already pinned generically by `M0CaptureReportTests`). Independent of both in-flight entries: neither reads `docs/m0-capture.md`'s predicates or `MIDIDiagnostics.swift`'s Logger construction.

**Files touched.** `Tests/DrumPadAppTests/M0LogFormatAgreementTests.swift` (one new test method + the expected-pair constant + header comment); `docs/m0-capture.md` (the §3 bridge); `docs/invariants.md` (one same-line wording touch). No `Sources/`, `Tools/`, or `DrumPad/` change.

**Acceptance criteria.**
- `swift test` runs the new test green against the tree as it stands (the call-site literal, the Console predicate, and both §3 bullets verified resolving at main's tip 2026-12-11).
- Changing the Logger's subsystem or category in `MIDIDiagnostics.swift` (scratch, never committed) turns the test red naming the source file and the missing call-site literal; editing the runbook's Console predicate or dropping either §3 bullet (scratch) also turns it red naming `docs/m0-capture.md`.
- After the doc edit, the `log collect` procedure contains the `log show` conversion command and names the converted file as the report tool's input (`grep "log show" docs/m0-capture.md` hits the §3 bridge).
- `docs/invariants.md` stays under the 700-line cap (the edit is same-line) and `InvariantsIndexTests` stays green.
- The extended test file stays under the `TestTreePolicyTests` 700-line cap.

### docs/licenses.md — the repo's provenance record for everything the app ships — claims its import allowlist is "Pinned by `SourceImportManifestTests` ... against the allowlist below" and its zero-audio-file guarantee by a quoted `git ls-files | grep -Ei '\.(wav|aif|aiff|mp3|m4a|flac|ogg|aac)$'` command, and the two sets live only in prose on the doc side: `SourceImportManifestTests.allowedModules` (9 entries incl. `DrumPadCore`) and `LicenseBaggageTests.audioExtensions` (8 extensions) can drift from the doc's lists with `swift test` green — the tests' own failure messages even instruct "update the allowlist and docs/licenses.md §3", but nothing enforces the doc half, and a rename of any file the doc cites by path (`Sources/DrumPadCore/KitSound.swift`, `Tools/make_app_icon.swift`, `DrumPad/PrivacyInfo.xcprivacy`, …) likewise fails nothing while the record a reviewer is told to check goes stale (verified 2026-12-11: no test calls `readRepoText("docs/licenses.md")` — grep of `Tests/` finds only comments and failure-message strings naming the doc; no PLANS-DONE twin — the finished LicenseBaggageTests plan pins the code-side guarantees, not the doc's quoted sets or citations) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A change that edits `SourceImportManifestTests.allowedModules` or `LicenseBaggageTests.audioExtensions` without updating `docs/licenses.md` §3/§1's quoted sets, or that renames or moves any file the provenance record cites by path, fails `swift test` naming the doc and the drifted set or citation, so the record — the one document an App Store reviewer or future contributor is told to check — is corrected in the same change.

**Approach.** One new test file, no `Sources/` or doc change (every claim in the doc was verified resolving at main's tip 2026-12-11 — the plan ships green):

1. New `Tests/DrumPadAppTests/LicensesDocGroundingTests.swift` (plain XCTestCase — reads via the shared `readRepoText(_:)` from `RepoRootTestSupport.swift`, same repo-root precedent as `StoreDocGroundingTests`/`PlanTreeSyncTests`; no MainActor statics involved):
   - Test A, cited paths exist: for every backtick-quoted span in the doc, consider each whitespace-separated word ending in `.swift`, `.md`, `.plist`, or `.xcprivacy`; each word containing a `/` must resolve to an existing file relative to the repo root (the command word `swift` in "swift Tools/make_app_icon.swift" has no extension and is skipped; `Package.swift` and `PLAN.md` contain no `/` and are skipped per the rule). Tokens at main's tip — all verified to exist: `Sources/DrumPadCore/KitSound.swift`, `Sources/DrumPadCore/SynthKitDrums.swift`, `Sources/DrumPadCore/SynthKitFun.swift`, `Sources/DrumPadApp/RootView.swift`, `Sources/DrumPadApp/BluetoothStatus.swift`, `Tools/make_app_icon.swift` (×2), `Tools/make_launch_screen.swift`, `docs/ios-app.md`, `DrumPad/PrivacyInfo.xcprivacy`.
   - Test B, §3 import-allowlist agreement, both directions: a hardcoded constant in the test file holds the doc's current §3 Expected set — `{AVFoundation, CoreBluetooth, CoreHaptics, CoreMIDI, Foundation, SwiftUI, UIKit, os}` (the doc's "besides `import DrumPadCore`" module) — and the test asserts (a) `docSet.union(["DrumPadCore"]) == SourceImportManifestTests.allowedModules`, so editing the test's allowlist without updating the doc and this table fails, and (b) every name in `docSet` appears in the doc's text, so a doc edit that drops a module fails. The same table is unit-checkable against synthetic sets like `SourceImportManifestTests`'s pure helpers.
   - Test C, §1 audio-extension agreement: a hardcoded constant holds the doc's current ERE alternative set `{wav, aif, aiff, mp3, m4a, flac, ogg, aac}`; the test asserts it equals `LicenseBaggageTests.audioExtensions` AND the doc contains the exact command substring `\.(wav|aif|aiff|mp3|m4a|flac|ogg|aac)$` — the quoted verification command is itself the contract, so both sides must move together.
   - Test D, cited-file anchors: a hardcoded (cited file, anchor substring) table — `Sources/DrumPadApp/RootView.swift` ↔ `gearshape` (the SF Symbol §3 names), `Sources/DrumPadApp/BluetoothStatus.swift` ↔ `CoreBluetooth` (the import §3 attributes to that file), `Sources/DrumPadCore/KitSound.swift` ↔ `CaseIterable` (the `KitSound.allCases` catalog claim in §1) — each verified resolving at main's tip; for each pair assert the anchor is a substring of the cited file's text AND the cited path is a substring of the doc's text.

Deliberately not pinned: the §2 regeneration commands' exact spelling beyond path existence (instructions, not code claims — the scripts' KitPalette mirroring is already pinned by `AssetGeneratorMirrorTests`), the §5 symbol citations `RecordingSession`/`VoicePool.setOverride` (symbol-name pins across Sources are `InvariantMethodCitationTests`'s lane, and the doc cites them without paths), the §6 future-rule prose, and the header's "Verified against main" date (a dated claim, not a resolvable one). Independent of both in-flight entries: neither reads `docs/licenses.md` (the in-flight ios-app index test only asserts the path is listed in `docs/ios-app.md`).

**Files touched.** New `Tests/DrumPadAppTests/LicensesDocGroundingTests.swift`. No `docs/`, `Sources/`, `DrumPad/`, or `docs/invariants*.md` change (the pin is about the provenance record, outside the invariants corpus's subsystem scope — the new file's header comment documents it, the repo's pin-test convention, the `StoreDocGroundingTests` precedent).

**Acceptance criteria.**
- `swift test` runs the new tests green against the tree as it stands (every cited path, anchor pair, and both quoted sets verified resolving at main's tip 2026-12-11).
- Adding a module to `SourceImportManifestTests.allowedModules` (scratch, never committed) turns Test B red naming `docs/licenses.md` §3 and the module; deleting a module name from the doc's §3 Expected list (scratch) also turns Test B red.
- Extending `LicenseBaggageTests.audioExtensions` (scratch) turns Test C red naming the doc's §1 command; editing the doc's ERE (scratch) also turns Test C red.
- Renaming or moving a path the doc cites (scratch, e.g. `Tools/make_launch_screen.swift`) turns Test A red naming the missing path; removing `gearshape` from `RootView.swift` (scratch) turns Test D red naming the doc and the anchor.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

### docs/ios-app.md — the repo's "What is where" index of shipped artifacts has drifted and nothing reads it: its `docs/store-screenshots.md` bullet still says the store-listing text is "queued in PLANS.md" although `docs/store-listing.md` is committed in the tree as a DRAFT, and the index omits three shipped docs entirely (`docs/store-listing.md`, `docs/support-page.md`, `docs/app-review-notes.md` — all verified in-tree 2026-12-11, all pinned or authorable but none listed in the index) — a new doc added later lands unlisted the same way while `swift test` stays green, leaving a human navigating the repo by a stale map (verified 2026-12-11: `grep -rn "ios-app" Tests/` finds only failure-message strings in `AssetGeneratorMirrorTests`/`XcodeProjectWiringTests`, no test reads the index; no PLANS-DONE twin — the archive's ios-app entries are three authoring plans that each added one bullet, and the invariants-completeness pin covers `docs/invariants*.md`, not this file) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### docs/store-screenshots.md — the screenshot capture runbook the user follows in the simulator before submission — grounds each of its six recommended screens in a cited source file and claims `DrumPad/Info.plist`'s `UISupportedInterfaceOrientations~ipad` leads with the two landscape orientations — but no test reads the doc: a rename or move of any cited file, a Section or comment the cited file no longer contains, or an orientation reorder fails nothing while `swift test` stays green, leaving the runbook sending the user to source that no longer renders the shot (verified 2026-12-11: `grep -rn "store-screenshots" Tests/` is empty — the shipped `StoreDocGroundingTests.swift` pins only `docs/support-page.md` and `docs/app-review-notes.md`; no PLANS-DONE twin — the archive's store-screenshots entries are the authoring plan, done, and the support-page plan noting a pin would follow) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### docs/m5-release.md — the M5 shipping runbook a human actually follows at submission — cites repo-internal contracts by exact name (`AppVersion.summary(from:)`, `GrownUpsSheetWording.latencyRow`, `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest`, the `AssetFreshnessTests` class, and a headless `xcodebuild` line described as "exactly as `.github/workflows/ci.yml` runs it") — but no test reads the doc: a rename or move of any cited symbol or test, or a change to the workflow's command, leaves the shipping pass silently misdirecting the user while `swift test` stays green (verified 2026-12-11: `grep -rn "m5-release" Tests/` is empty; no PLANS-DONE twin — the finished xcodebuild-agreement plan pins `docs/ios-app.md` ↔ CI only, and `CIWorkflowTests`' `documentedHeadlessBuildCommand()` reads only docs/ios-app.md) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### docs/privacy-policy.md — the privacy policy the user hosts and App Store Connect reads — quotes the app's shipped mic-prompt wording ("Nothing is saved or shared.", tracking `RootView.micPromptMessage`) and asserts facts about the shipped privacy manifest (§4: `DrumPad/PrivacyInfo.xcprivacy` "declares exactly two" required-reason pairs, UserDefaults/`CA92.1` and System uptime/`35F9.1`) — but no test reads the doc: a wording change that updates `PrivacyPromiseWordingTests`' code-side pin, or a manifest pair added or removed without tripping `ShippingManifestTests`' presence checks, leaves the hosted policy silently false while `swift test` stays green (verified 2026-12-11: grep of `Tests/` finds no test containing "privacy-policy"; no PLANS-DONE twin — the archive's only mention is the support-page authoring plan using this doc as its convention model) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A change that would make the hosted privacy policy disagree with the shipped app — the mic-prompt promise's wording, or the privacy manifest's required-reason API set — fails `swift test` naming the doc, so the policy is corrected in the same change instead of staying live on the user's hosted page and in App Store Connect's privacy report.

**Approach.** One new test file, `Tests/DrumPadAppTests/PrivacyPolicyGroundingTests.swift` (@MainActor, following `PrivacyPromiseWordingTests`). Reads `docs/privacy-policy.md` through the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`) and `DrumPad/PrivacyInfo.xcprivacy` via `PropertyListSerialization` on repo-root bytes (the `ShippingManifestTests.loadPlist` parse precedent; loader local to this file). Normalize the doc text before matching — collapse every whitespace run to a single space (the doc wraps lines mid-sentence); its quotes are plain ASCII (verified by `od` at main's tip), so no quote-character mapping is needed.

Test 1, the mic-notice quote: assert the snippet `Nothing is saved or shared.` is a substring of BOTH the normalized policy text AND the normalized `RootView.micPromptMessage` output (bind the MainActor static to a local first, the `PrivacyPromiseWordingTests` autoclosure precedent). The code side is already exact-pinned by `PrivacyPromiseWordingTests.testMicPromptMessageKeepsNothingSavedOrSharedPromise`; this pin adds the doc side, and the both-directions form means the real drift path — a wording change that updates the code-side pin but leaves the doc quote stale — fails too.

Test 2, the required-reason pairs: parse the manifest's `NSPrivacyAccessedAPITypes` into (category, reason) pairs; take the doc's §4 text (between `## 4. Required-reason API uses` and end of file — §4 is the last section). Assert (a) the set of reason codes matching `[0-9A-Z]{4}\.[0-9]` in §4 equals the manifest's declared reason set — both directions: a policy listing an undeclared code fails, and a manifest pair the policy misses fails; and (b) each manifest category appears in §4 under its doc wording via a two-entry map (NSPrivacyAccessedAPICategoryUserDefaults → "UserDefaults", NSPrivacyAccessedAPICategorySystemBootTime → "System uptime"). Failure messages name the doc or manifest and the drifted code or category.

Deliberately not pinned: §1's "empty tracking-domain and collected-data-type lists" claim — `ShippingManifestTests.testNoDataCollectedPrivacyPromises` already fails if either array becomes non-empty, forcing the same change to revisit the policy. Other store docs are out of scope: `docs/store-listing.md` is an explicit user-edit DRAFT; `docs/store-screenshots.md` and `docs/m5-release.md` cite guidance, not shipped claims. Independent of the in-flight entries: feature-2's store-doc grounding creates only `StoreDocGroundingTests.swift` over `docs/support-page.md`/`docs/app-review-notes.md`; nothing here touches either.

**Files touched.** New `Tests/DrumPadAppTests/PrivacyPolicyGroundingTests.swift`. No `Sources/`, `docs/`, or `DrumPad/` change; no invariants file change (the pin is about the `docs/` policy draft, outside the invariants corpus's subsystem scope — the test's header comment documents it, the repo's pin-test convention, the in-flight store-doc entry's precedent).

**Acceptance criteria.**
- `swift test` runs the new file green against the tree as it stands (every quote and manifest pair verified resolving 2026-12-11).
- Editing `RootViewWording.swift`'s `micPromptMessage` to drop "Nothing is saved or shared." — and updating `PrivacyPromiseWordingTests`' expectation the way a real wording change would — turns the suite red with a failure naming `docs/privacy-policy.md` and the quote; reverting turns it green again (verify with a temporary edit, do not commit it).
- Adding a third required-reason pair to `DrumPad/PrivacyInfo.xcprivacy` (scratch, never committed) turns the suite red naming the policy doc's missing reason code; deleting the "UserDefaults (`CA92.1`)" bullet from §4 turns it red naming the stale code.
- The reason-code set check runs both directions (doc codes ⊆ manifest codes AND manifest codes ⊆ doc codes); a one-direction check is a defect — a manifest-only addition must not pass.
- The new test file stays under the `TestTreePolicyTests` 700-line cap like every Tests file.

### The App Store submission kit's two user-facing documents quote the app's shipped wording and cite shipped files — `docs/support-page.md` quotes live UI strings (the two Bluetooth-blocker rows, the stale-remap row, "Nothing is saved or shared.", the status line, "Start remap"), and `docs/app-review-notes.md` cites shipped grounding (`Sources/DrumPadApp/RootView.swift`'s `.onTapGesture`, `RecordPromptGate.swift`, `MicPermission.swift`, `GrownUpsSheet.swift`, `DrumPad/Info.plist`) — but nothing pins either document to the code: a wording edit in `GrownUpsSheetWording.swift`/`RootViewWording.swift`/`RootView.swift` or a file rename leaves the parent-facing Support URL copy and the reviewer-facing notes silently stale while `swift test` stays green (verified 2026-12-11: grep of `Tests/` finds no test reading `docs/support-page.md` or `docs/app-review-notes.md`; every quoted string and cited path resolves at main's tip) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A wording edit or rename that invalidates a submission-kit document's quotes fails `swift test`, so the doc gets corrected in the same change instead of the user pasting stale copy into App Store Connect / hosting a stale Support page.

**Approach.** One new test file, `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`, reading both docs from the repo root via `RepoRootTestSupport` (the `TestTreePolicyTests` citation-scan precedent). Normalize before comparing: collapse every whitespace run to a single space (the docs wrap lines mid-quote; the wording statics join across concatenated literals), and map `\"` to `"` (support-page.md writes escaped quotes inside its quoted bullets). Test 1, a quote table of (snippet, producing static): the two `GrownUpsSheetWording.bluetoothBlockerRow(_:)` outputs for `.denied`/`.poweredOff`, `GrownUpsSheetWording.staleRemapRow(remapLooksStale: true)`, `RootView.micPromptMessage` (for "Nothing is saved or shared."), `RootViewWording.statusText(connection: .disconnected, isMapped: false, observedCount: 0)` (for the "Listening for pads…" prefix — snippet carries no interpolated number), `GrownUpsSheetWording.remapRowTitle(learningPad: nil)` ("Start remap"), and "then close and reopen this sheet" (in both blocker outputs). For each entry assert the normalized snippet is a substring of BOTH the normalized `docs/support-page.md` text AND the normalized static's output — checking only the doc side would pass off a wording edit, which is the drift this pin exists to catch. Bind MainActor-isolated statics to locals first (the `PrivacyPromiseWordingTests` autoclosure precedent). Test 2: extract every backtick-quoted `Sources/…swift` path and `DrumPad/Info.plist` from `docs/app-review-notes.md`, assert each exists relative to the repo root, and assert `RootView.swift`'s text contains `onTapGesture` (the one symbol the doc attributes to a named file). Failure messages name the doc, the snippet or path, and the static that drifted.

**Files touched.** New `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`. No `Sources/` or `docs/` change; no invariants file change (the pin is about `docs/` store copies, outside the invariants corpus's subsystem scope — the test's header comment documents it, the repo's pin-test convention).

**Acceptance criteria.**
- `swift test` runs the new file green against the tree as it stands (every quote and citation verified resolving 2026-12-11).
- Editing `GrownUpsSheetWording.bluetoothBlockerRow`'s `.denied` string (e.g. dropping "for DrumPad") turns the suite red with a failure naming `docs/support-page.md` and the Bluetooth snippet; reverting the edit turns it green again (verify with a temporary edit, do not commit it).
- Deleting or rewording a quoted snippet inside `docs/support-page.md` (e.g. the stale-remap quote) turns the suite red naming the snippet.
- Renaming `Sources/DrumPadApp/MicPermission.swift` (temporarily) turns the suite red naming the missing cited path from `docs/app-review-notes.md`.
- The test asserts both directions (doc contains snippet AND static output contains snippet); a one-direction check is a defect — a wording-only edit must not pass.

### The M0 capture log-line contract lives in three files — the `OSLogMIDIDiagnostics` format strings in `Sources/DrumPadApp/MIDIDiagnostics.swift`, the "What each mirrored line means" table in `docs/m0-capture.md`, and the `line.contains(…)` scan substrings in `Tools/m0_capture_report.swift` — and nothing pins them together: a wording change at any one site leaves the suite green and turns the user's M0 hardware session into a silently empty report (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

Goal: the three sites that define the four M0 capture log formats agree, permanently — a change
to the logger wording, the runbook table, or the tool's scan substrings turns `swift test` red
naming the drifted site. Today only `M0CaptureReportTests` touches the formats, via inline
fixture strings that never read the real files; the runbook and the logger can drift apart (or
from the tool) with the suite green — and the user's M0 exit session, which the team cannot run,
depends on the tool matching real device logs exactly. The three sites agree at main's tip
(verified by grep: the four prefixes `midi event endpoint=`, `endpoint appeared id=`,
`endpoint disappeared id=`, `midi start refused status=` and the field names `note=`,
`velocity=`, `pad=`, `id=`, `name=`, `status=` appear at all three).

Approach — one new test file plus a one-line docs mention, no source change:

1. New `Tests/DrumPadAppTests/M0LogFormatAgreementTests.swift`, loading all three files through
   the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`). Assertions:
   - `MIDIDiagnostics.swift` contains each of the four prefixes immediately followed by an
     interpolation (e.g. `midi event endpoint=\(`) and each field name as `field=\(` — the
     literal tokens `logEvent`/`logEndpointAppeared`/`logEndpointDisappeared`/`logStartFailure`
     emit.
   - `docs/m0-capture.md` contains the four table skeletons verbatim:
     `midi event endpoint=<name> note=<n> velocity=<v> pad=<p>`,
     `endpoint appeared id=<id> name=<name>`, `endpoint disappeared id=<id>`,
     `midi start refused status=<OSStatus>`.
   - `Tools/m0_capture_report.swift` contains the four prefixes as `line.contains("…")`
     arguments and the field delimiters the parser keys on (`" note="`, `" velocity="`,
     `" pad="`, `" name="`) as string literals. Trap to avoid: the tool's header comment quotes
     all four formats — a naive whole-file `contains` would pass off the comment alone, so the
     test must match call-site literals (or strip `//` comments before scanning).
   - Failure messages name the drifted file and the missing token.
2. `docs/invariants.md`: extend the Tools paragraph ("The third plain script under `Tools/`,
   `Tools/m0_capture_report.swift` … Pinned by `M0CaptureReportTests`") with a one-line mention
   of the new test as co-pin. The file sits at 670 of the 700-line `InvariantsIndexTests` cap;
   one line stays under it.

Files touched: `Tests/DrumPadAppTests/M0LogFormatAgreementTests.swift` (new),
`docs/invariants.md` (one line). No overlap with the in-flight entries: coverage-index edits
invariants.md's `## Index` bullet and tail `## Coverage index` section only (far from the Tools
paragraph); the xcodebuild-agreement pin touches `CIWorkflowTests.swift`, `docs/ios-app.md`, and
the workflow file only.

Acceptance criteria:
- The new test passes against the repository as it stands — the three sites agree today.
- Renaming any one of the four prefixes or any field name at any one of the three sites (scratch
  edit, never committed) makes the test fail with an assertion message naming that file and the
  drifted token.
- Changing a `line.contains(…)` prefix or a field-delimiter literal in
  `Tools/m0_capture_report.swift` while leaving the header comment intact still fails the test —
  the comment alone does not satisfy it.
- The new test file stays under the `TestTreePolicyTests` cap like every Tests file, and
  `docs/invariants.md` stays under the 700-line cap.
- `swift test` stays as green as before the change; no file under `Sources/` or `Tools/` is
  touched.

### The headless xcodebuild command documented in docs/ios-app.md and the CI gate that runs it are kept in agreement only by prose: pin the two together so a change to either turns `swift test` red (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

`.github/workflows/ci.yml`'s own header comment calls its second gate "the command documented in
docs/ios-app.md", and a human runs that same documented command for the M5 pre-flight
(`docs/m5-release.md` step 2) and for the reviewer-without-hardware path — but no test reads the
docs command against the workflow: `CIWorkflowTests.testXcodeBuildRunsAfterTest` pins the
workflow's `xcodebuild` flags (`-project DrumPad.xcodeproj`, `-scheme DrumPad`,
`CODE_SIGNING_ALLOWED=NO`) and ordering, and nothing compares them to the fenced command block in
`docs/ios-app.md` (verified: `grep 'ios-app' Tests/` finds only failure-message strings in
`AssetGeneratorMirrorTests` and a comment in `XcodeProjectWiringTests`; no plan in PLANS-DONE.md
pins the agreement — the m5-release plan's "matches the run: line … verbatim" was a one-time
manual pre-flight check). The drift class has already bitten once: the documented headless build
failed because four app sources were missing from `project.pbxproj` (found by the qa role,
fixed 2026-12-11), and a docs-vs-CI divergence would ship a runbook that no longer matches the
gate with `swift test` green throughout.

Goal: the command a human copies out of `docs/ios-app.md` stays identical to the command CI
runs, enforced by the suite.

Approach — one test, no docs or workflow edits:

1. Add `testDocumentedHeadlessBuildMatchesCi` to `Tests/DrumPadAppTests/CIWorkflowTests.swift`
   (126 lines today, well under the 700-line `TestTreePolicyTests` cap), reusing the file's
   existing `loadWorkflowText()`/`codeLines()` helpers the way `testXcodeBuildRunsAfterTest`
   does: take the single `run:` line containing `xcodebuild` and strip the `run: ` prefix.
   Read `docs/ios-app.md` via the shared `readRepoText(_:)` (`RepoRootTestSupport.swift`);
   extract the fenced code block that follows the "also builds headlessly:" prose and contains
   `xcodebuild`. Normalize both strings the same way — join shell line continuations (a trailing
   `\` plus newline), collapse whitespace runs to a single space, trim — then assert equality,
   with the assertion message printing both normalized commands and their sources.
2. No other change: the two commands agree today (verified — the docs block wraps at
   `-scheme DrumPad \` with a two-space indent; the workflow's `run:` line carries the same
   text on one line), so the test ships green.

Files touched: `Tests/DrumPadAppTests/CIWorkflowTests.swift` only. Independent of the in-flight
coverage-index entry (which touches `docs/invariants.md` + a new test file) and of the pending
seam-split branch.

Acceptance criteria:
- The new test passes against the repository as it stands.
- Editing the docs fenced block in scratch (e.g. `-scheme DrumPad2`, never committed) makes the
  test fail with an assertion message showing both normalized commands; likewise editing the
  workflow's `xcodebuild` `run:` line in scratch.
- `swift test` stays as green as before the change; no file under `Sources/`, `docs/`, or
  `.github/` is touched.

### docs/invariants.md's "Coverage index (every source file)" section omits nine source files, and nothing enforces its completeness claim: pin it with a test and name the missing files (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

Goal: the corpus's coverage-index section — `## Coverage index (every source file, 2026-12-09
sweep)` in `docs/invariants.md` — lives up to its "every source file" title, and a new source
file that is not named there turns `swift test` red instead of silently rotting the claim.
Today the section names most files but not nine: `AccessibilityAnnouncer`, `AppStateLaunch`,
`AppVersion`, `GrownUpsSheetWording`, `PadPressTracker`, `RecordPromptGate`, `RootViewWording`,
`KitSound`, `MIDINote` (verified by grepping the section's text at main's tip against every
`Sources/**/*.swift` basename; all nine ARE pinned elsewhere in the corpus — e.g.
`invariants-appstate.md` names `AppVersion.summary()` and `AccessibilityAnnouncer.swift` — the
index section itself is what drifted). No test covers the section: `InvariantsIndexTests` pins
file accounting, `## ` title partition, and the 700-line cap, and `grep 'Coverage index' Tests/`
finds nothing.

Approach — one new test file plus a docs edit, no source change:

1. New `Tests/DrumPadAppTests/CoverageIndexTests.swift`: read `docs/invariants.md` via the
   shared `readRepoText(_:)` (`RepoRootTestSupport.swift`); take the text from the
   `## Coverage index` heading to end of file (it is the last `## ` section); enumerate every
   `.swift` file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` from `repoRoot` with
   `FileManager.contentsOfDirectory` (same pattern as `InvariantsIndexTests.swift`'s
   `invariantsFileNames()`); assert each file's basename without `.swift` appears verbatim in
   the section text, failing with the full list of missing basenames in the assertion message
   (basename matching accepts the section's existing grouped spellings like
   `SynthKit/SynthKitDrums/SynthKitFun/...`). A scratch deletion of one name proves the test
   fails and names that file; the deletion is never committed.
2. `docs/invariants.md`: extend the section's prose to name the nine missing files alongside
   the ones already listed, and drop the stale sweep date from the heading — rename it to
   `## Coverage index (every source file)` and update the matching `- Coverage index …` bullet
   in the `## Index` section in the same edit, since `InvariantsIndexTests`'
   `testSectionTitlesLiveInExactlyOneFileAndAreIndexed` pins title/index agreement. The file
   sits at 669 lines against the 700-line `InvariantsIndexTests` cap; the additions stay well
   under it and `testEveryInvariantsFileStaysUnderTheLineCap` enforces the bound.

Files touched: `docs/invariants.md`, `Tests/DrumPadAppTests/CoverageIndexTests.swift` (new).
No overlap with the pending invariants-appstate seam-split branch: that plan moves sections
out of `invariants-appstate.md` into a new sibling; this one edits `invariants.md`'s Index and
tail section only.

Acceptance criteria:
- The `## Coverage index (every source file)` section of `docs/invariants.md` names the
  basename of every `.swift` file under `Sources/DrumPadCore/` and `Sources/DrumPadApp/` —
  the nine named above included.
- The new test passes against the updated docs; deleting one file's name from the section
  (scratch, uncommitted) makes it fail with an assertion message listing that basename.
- The renamed `## ` heading and its `## Index` bullet agree, so
  `InvariantsIndexTests.testSectionTitlesLiveInExactlyOneFileAndAreIndexed` still passes.
- `swift test` passes with the suite as green as before the change; no file under `Sources/`
  is touched.

### docs/invariants-appstate.md sits at 696 of the 700-line cap, and its four app-service seam sections are not AppState state-bridging: split them into a sibling invariants file so the corpus regains growth room (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

Goal: the invariants corpus stops being one compression away from red. `docs/invariants-appstate.md`
holds 696 of the 700 lines `InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`
admits (the cap is strict-less-than, so the next guarantee bullet added turns `swift test` red);
three cap-failure bug reports were filed and fixed by compression alone on 2026-12-11. But the file
is oversized by content, not just count: its four tail sections — "Audio seam (app-target playback,
plan part 3/5)", "Audio session seam (Sources/DrumPadApp/AudioSessionConfig.swift)", "Screen-awake
seam (Sources/DrumPadApp/ScreenAwake.swift)", and "Record-press tracker
(Sources/DrumPadApp/PadPressTracker.swift)" — document app service seams, not the `## AppState
(app-target state bridge)` state bridge they sit under, and the corpus already has the sibling-file
pattern for exactly this (invariants-padsession.md, invariants-app-layer.md).

Approach — a pure docs relocation, no guarantee text rewritten:

1. New file `docs/invariants-appseams.md`, in the siblings' style: the same HTML preamble-comment
   shape as `docs/invariants-appstate.md`'s first line, then one `## ` section title — "App service
   seams (Sources/DrumPadApp/AudioPlayback.swift, AudioSessionConfig.swift, ScreenAwake.swift,
   PadPressTracker.swift)" — carrying the four `### ` sections verbatim, in their current order
   (today they are the file's tail, from the "Audio seam" heading to end of file; anchor on the
   headings, not line numbers).
2. Delete those four sections from `docs/invariants-appstate.md`, leaving the `## AppState`
   section intact. Nothing inside references them: grep of the file for "see above", "see below",
   "this file", and the four section names finds no cross-references beyond the headings themselves.
3. `docs/invariants.md`: add the Index entry `- [App service seams (…)](invariants-appseams.md)`
   directly after the `- [AppState (app-target state bridge)](invariants-appstate.md)` entry, and
   change the preamble's "the three oversized subsystem clusters live in their own sibling files"
   to "four".
4. Repoint the two comments in `Tests/DrumPadAppTests/AudioPlaybackTests.swift` that name
   "docs/invariants-appstate.md's interruption-recovery section" and "docs/invariants-appstate.md's
   Audio seam section" at the new file (comment-only edits; the guarantees they cite move with the
   sections).

No test or constant changes: `InvariantsIndexTests` enumerates `docs/invariants*.md` from disk, so
the new file is picked up automatically; the partition pin (`testSectionTitlesLiveInExactlyOneFile
AndAreIndexed`) is satisfied by the one new `## ` title plus its Index entry; and
`InvariantCitationTests`/`InvariantMethodCitationTests` scan the same glob with the moved text
unchanged, so every citation still resolves. The 700-line cap stays at 700.

Files touched: `docs/invariants-appstate.md`, `docs/invariants-appseams.md` (new),
`docs/invariants.md`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift` (comments only).

Acceptance criteria:
- `swift test` is green: `InvariantsIndexTests`' three pins (index accounting, title partition,
  line cap), `InvariantCitationTests`, and `InvariantMethodCitationTests` all pass with the split
  corpus. Before this change the cap pin passed with three lines of headroom (696 vs the
  strict-less-than 700); after it, `docs/invariants-appstate.md` is ≤ 460 lines and the new file
  exists under the cap, so appstate-seam guarantees can grow without tripping the suite.
- `grep -n 'invariants-appseams' docs/invariants.md` shows the Index link, and the preamble says
  "four ... sibling files".
- The moved text is unchanged: `git diff` shows the four sections deleted from
  `docs/invariants-appstate.md` and added to `docs/invariants-appseams.md` with no rewording — the
  only added lines are the new file's preamble comment, its `## ` title, and the Index/preamble
  edits in `docs/invariants.md`.
- `grep -rn "invariants-appstate.md's" Tests/` finds no comment naming a moved section; the two
  `AudioPlaybackTests.swift` comments name `docs/invariants-appseams.md`.

### Clear the repo's last strict-concurrency warnings: Sendable MIDIEndpointInfo, haptics-seam Sendable fix (delivered), @MainActor @Sendable mic-permission completion (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

Goal: a full `swift build --build-tests` emits zero `warning:` lines. At planning time it emitted
five unique strict-concurrency warnings — `Sources/DrumPadApp/MicPermission.swift:57`
(non-Sendable `completion` captured in `AVAudioApplication.requestRecordPermission`'s `@Sendable`
closure), `Sources/DrumPadApp/PadHaptics.swift:80` (non-Sendable `SystemHaptics?` captured in
`engine.start`'s `@Sendable` completion — **cleared 2026-12-11, see item 2**), and three in
`Tests/DrumPadCoreTests/PadSessionTestSupport.swift` (global
`let endpoint`/`endpointB` of non-Sendable `MIDIEndpointInfo`, plus the accompanying
`@preconcurrency` import note). Each is an error in the Swift 6 language mode; every target already
builds with `-strict-concurrency=complete`, and `PackageSettingsTests`/`StrictConcurrencyManifestTests`
pin that flag — these five warnings are the last uncleanliness it admits.

Approach — one theme (the last Sendable-capture uncleanliness), three fixes, all annotation-level:

1. `Sources/DrumPadCore/MIDIService.swift`: conform `public struct MIDIEndpointInfo` to `Sendable`.
   It is immutable — three stored `let`s of `String`/`String`/`Bool`, all Sendable — so the
   conformance is trivially correct and clears all three PadSessionTestSupport warnings at the root
   (that file needs no edit).
2. `Sources/DrumPadApp/PadHaptics.swift`: **delivered 2026-12-11 (improve run #44) via a different
   approach than drafted below — do not apply the @MainActor plan now; the warning is gone.** The
   `PadHaptics.swift:80` warning was fixed by extracting the `engineStarted`/`engineFailed` vars
   into a lock-guarded `@unchecked Sendable` `HapticsEngineFlags` box (NSLock, `FirstResolver`
   precedent in `AudioSessionConfig.swift`) that the `resetHandler`/`stoppedHandler`/`engine.start`
   closures capture instead of `self` — no `@MainActor` annotations, no `Task { @MainActor in }`
   hops. Shipped with `Tests/DrumPadAppTests/HapticsFlagsTests.swift` (box lives outside
   `#if canImport(CoreHaptics)` so the tests run on every host) and a two-line note in
   `docs/invariants-appstate.md` (file now 696 lines, still under the 700-line
   `InvariantsIndexTests` cap — the "do not grow it" guardrail below applied to the planned
   annotation-level work, not to this). `SilentHaptics` and `HapticsSpy` remain nonisolated and
   the degrade-to-silent contract is unchanged. (Original plan, superseded: mark the `PadHaptics`
   protocol, `SystemHaptics`, and `launchDefaultHaptics()` `@MainActor` and move the three
   CoreHaptics handler bodies behind `Task { @MainActor in ... }` hops per the
   `AudioInterruptionRecovery.swift` precedent.)
3. `Sources/DrumPadApp/MicPermission.swift`: change `MicPermissionProvider.request` to
   `@MainActor func request(completion: @escaping @MainActor @Sendable (Bool) -> Void)`. The
   `@MainActor @Sendable` shape is what lets RootView's alert closure keep mutating the `@State`
   `RecordPromptGate` warning-free — a plain `@Sendable` closure warns "main actor-isolated property
   … can not be mutated", while `@MainActor @Sendable` typechecks clean (both verified by
   `swiftc -typecheck` probe). Propagate the same signature through `RecordingGesture.requestPermission`
   (`RecordingGesture.swift`) and `AppState.requestMicPermission` (`AppState+Recording.swift`);
   `SystemMicPermissionProvider.request` becomes `@MainActor` and hops the system callback with
   `Task { @MainActor in completion(granted) }`; `GrantedMicPermissionProvider.request` becomes
   `@MainActor` so it can call the isolated completion synchronously. `RootView.swift`'s Button
   closure needs no edit (contextual conversion). Tests: `FakePermission.request`
   (`AppStateRecordTestSupport.swift`) becomes `@MainActor` (its mutable counters stay race-free —
   tests drive it from main-actor code); the three `AppStateRecordStateTests.swift` sites that capture
   a mutable local (`var granted = false` then `{ granted = $0 }`) warn "mutation of captured var" under
   `@Sendable` (verified by probe) — replace each local with a tiny final-class box so the same
   assertions hold.

Files touched: `Sources/DrumPadCore/MIDIService.swift`, `Sources/DrumPadApp/PadHaptics.swift`,
`Sources/DrumPadApp/MicPermission.swift`, `Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/AppState+Recording.swift`, `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`,
`Tests/DrumPadAppTests/AppStateRecordStateTests.swift`. No docs change: no guarantee changes
(annotation-level only), and `docs/invariants-appstate.md` sits at the 700-line cap that
`InvariantsIndexTests` enforces — do not grow it.

Acceptance criteria:
- After touching all sources (`touch Sources/**/*.swift Tests/**/*.swift`),
  `swift build --build-tests 2>&1 | grep 'warning:'` prints nothing. Before this change the same
  command prints the five warnings named above.
- `swift test` passes with the suite as green as before the change; assertion wording is unchanged
  everywhere except the `granted` locals becoming boxes.
- `MIDIEndpointInfo` is declared `public struct MIDIEndpointInfo: Sendable` and
  `PadSessionTestSupport.swift` is byte-unchanged.
- The mic-prompt "Allow" path still answers the gate and presses the deferred pad only while the
  originating drag is live — verifiable by reading `RootView.swift` (no host-side SwiftUI tests
  exist); `AppStateRecordStateTests`' granted/denied assertions still pass.
- `SilentHaptics` and `HapticsSpy` remain nonisolated; the degrade-to-silent contract is
  unchanged. (The `#if canImport(CoreHaptics)` seam structure gained the nonisolated
  `HapticsEngineFlags` box when item 2 landed 2026-12-11 — that addition is the delivered form
  of item 2, not a regression.)

### A parent mid-setup cannot reach the "How to connect" help from the main screen: it lives only behind the ⚙️ grown-ups sheet (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

Goal: a grown-up whose first launch finds no pads — the main screen reads "Disconnected —
Listening for pads… 0/16" (`RootView.statusText`, pinned by `RootViewStatusTests`) — can reach
the pairing and recovery instructions without knowing to open the ⚙️ sheet. Today
`HowToConnectView` (Sources/DrumPadApp/RootView.swift) is presented only from
`GrownUpsSheet.swift`'s Connection-section button via its `showingHelp` `@State`. The brief makes
setup the parent's job and §13's mitigation is "in-app connect help"; the merged Bluetooth-blocker
note established that a no-pads-found explanation belongs on the main screen "so a grown-up need
not open the ⚙️ sheet to learn it". The uncovered case is Bluetooth on but the pad paired in iOS
Settings (the brief's known connection-breaker) or out of range: the main screen shows "0/16" and
no path to the recovery steps (`HowToConnectView.stepSettingsRecovery`).

Approach — one RootView edit, no state change:

1. `Sources/DrumPadApp/RootView.swift`: add `@State private var showingConnectionHelp = false`
   beside `showingGrownUps`; in the status area (after the `statusNote(...)` slots, before the
   "Hold a pad to record" hint), render a compact plain-style `Button(HowToConnectView.helpTitle)`
   gated on `appState.connectionStatus != .connected` (`ConnectionStatus`, DrumPadCore — already
   drives `statusText`/`statusNote`; per the status-mirrors-core invariant, zero AppState work);
   attach `.sheet(isPresented: $showingConnectionHelp) { HowToConnectView() }` to the root VStack,
   mirroring the `GrownUpsSheet.swift` presentation pattern. A real `Button` (not a tap gesture on
   `Text`) keeps the VoiceOver default action operable without an extra `.accessibilityAction`.
2. Nothing else changes: `HowToConnectView` and its three step statics, the grown-ups sheet's help
   button, and `RootViewWording` stay byte-unchanged; §10's minimal-chrome contract holds on the
   playing surface because the button is absent once connected.

Files touched: `Sources/DrumPadApp/RootView.swift`. Docs: `docs/invariants-app-layer.md` (472
lines, under the cap) only if the implementer extends the VoiceOver/help-button bullet to name the
second entry point; `docs/invariants-appstate.md` is AT the 700-line cap — never grow it.

Acceptance criteria:
- With `appState.connectionStatus == .disconnected`, the main screen renders a button whose label
  is `HowToConnectView.helpTitle`, and activating it presents the same `HowToConnectView` the
  grown-ups sheet presents — verifiable by reading `RootView.swift` (no host-side SwiftUI tests
  exist, per docs/invariants.md).
- With `connectionStatus == .connected`, the button is absent from the view tree.
- The button is a `Button` with no gesture gate and no extra long-press requirement, so VoiceOver's
  default double-tap action opens the help.
- `HowToConnectView`, its step statics, `GrownUpsSheet`'s help button, and `RootViewStatusTests`'
  assertions are unchanged; `swift build` and `swift test` pass.

### M0 capture results are assembled by hand: the user runs the capture session `docs/m0-capture.md` documents, then manually reads every `midi event endpoint=… note=… velocity=… pad=…` line off a Console.app export (or `log stream` text) to fill the §5 result template — 16 pads × every preset/bank, plus endpoint names, unmapped notes, and the `midi start refused status=…` anomaly check. The four log-line formats are stable and pinned in `Sources/DrumPadApp/MIDIDiagnostics.swift` (`OSLogMIDIDiagnostics.logEvent/logEndpointAppeared/logEndpointDisappeared/logStartFailure`), and `Tools/` already carries the stdlib-only script precedent (`make_app_icon.swift`, `make_launch_screen.swift`, run via `swift Tools/<script>` from any cwd) — but nothing turns a raw capture into the template: one misread note number per pad is a wrong auto-map hardening input, and the runbook's own caution (the in-app monitor keeps only `MIDIActivityLog.capacity` = 32 events, so long sessions scroll) pushes users to exactly the manual parse this removes (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `Tools/m0_capture_report.swift`: a stdlib-only script that takes one captured-log text file (a Console.app **File → Save…** export or `log stream` capture, per `docs/m0-capture.md` §3) and prints the M0 result data as markdown on stdout — no hand-reading of log lines.

**Approach.**
1. New `Tools/m0_capture_report.swift`, plain script (cannot import DrumPadCore, same constraint the asset generators live under per `docs/invariants.md`'s Tools section). Usage: `swift Tools/m0_capture_report.swift <captured-log-path>`; reads the file, scans every line for the four documented substrings rather than whole-line matches (Console.app exports carry timestamps/process prefixes around the message body): `midi event endpoint=` (parse `endpoint=<name> note=<n> velocity=<v> pad=<p|nil>`), `endpoint appeared id=` (parse `id=`/`name=`), `endpoint disappeared id=`, `midi start refused status=`.
2. Report sections, in order: **Endpoints** — one block per endpoint name seen, with its `id`, appeared/disappeared counts, and the Connection-row name to record in the §5 template; **Notes per endpoint** — the distinct note numbers observed (duplicates counted once), each with min–max velocity and the grid pad it routed to, printed 1-based (`pad <p+1>` from the log's 0-based `pad=`), plus a separate **Unmapped notes** list for `pad=nil` lines; **Anomalies** — every `midi start refused status=<n>` line verbatim, and any endpoint that appeared but never produced an event line.
3. Failure behavior: missing/unreadable input file, or a file with zero recognizable log lines → a one-line message on stderr and a non-zero exit; a parseable file always exits 0 even when it reports anomalies.
4. `docs/m0-capture.md`: one pointer in §3 ("What each mirrored line means") naming the tool and the command, so the capture pass ends at `swift Tools/m0_capture_report.swift <export>` instead of a manual read; §5's template stays as-is (the report feeds it).
5. `docs/invariants.md`: extend the existing Tools/ paragraph (the asset-generators section) with one sentence pinning the new script to its test, matching that section's shape.

**Files touched.** New `Tools/m0_capture_report.swift`; new `Tests/DrumPadAppTests/M0CaptureReportTests.swift`; one pointer line in `docs/m0-capture.md` §3; one sentence in `docs/invariants.md`. No `Sources/` change.

**Acceptance criteria.**
- Running the script on a fixture text file containing the four documented line formats (with Console-style timestamp prefixes around them) prints a markdown report that: lists each endpoint name with its appeared/disappeared counts; lists each endpoint's distinct note numbers once each with min–max velocity and a 1-based pad label; lists `pad=nil` notes under Unmapped; and reproduces any `midi start refused status=…` line under Anomalies. A note struck twice appears once in the distinct list but widens the velocity range.
- `Tests/DrumPadAppTests/M0CaptureReportTests.swift` runs the script the way `AssetFreshnessTests.runGenerator` runs the asset generators (`Process` + `/usr/bin/env swift`; the script is run in place from the repo path rather than a temp copy because, unlike the generators, it only reads its input and writes nothing), fixture log written to a temp file and asserts the report facts above from a fixture written inline in the test — expected values derived from the fixture lines by hand, not from the script's output. A second test asserts the empty/garbage-input case: non-zero exit status and a stderr message naming the input path.
- `docs/m0-capture.md` §3 contains the tool command, and the quoted log-line formats in the pointer match `MIDIDiagnostics.swift` verbatim (the same strings §3's table already documents).
- `swift test` green: the new test passes, and no existing pin regresses (`SourceSizePolicyTests`/`LicenseBaggageTests` accept a `.swift` file under `Tools/`; `TestTreePolicyTests` requires cited `*Tests.swift` files to exist — the new test file is cited by the `docs/invariants.md` sentence, so it must exist at that path).

### The invariants corpus cites source methods by name in backticks — `sync()`, `AppState.strike(pad:velocity:)`, `KitAssignmentError.incomplete(count:)` — and nothing verifies those methods still exist: a rename or deletion in `Sources/` leaves `docs/invariants*.md` describing a method the code no longer has, with `swift test` green throughout. The existing pins cover the neighboring citation families but not this one: `TestTreePolicyTests.testEveryCitedTestsFileExists` pins `*Tests.swift` file citations, and the queued InvariantCitationTests plan pins `Tests/…swift` paths and `test*` symbols — method-call-form source citations are pinned by nothing. The family is large and clean today (verified 2026-12-11 by scan: 231 backtick tokens across the four `docs/invariants*.md` files match the method-call grammar — an optional `Type.` prefix, a lowercase name, and `(` — resolving to 119 distinct names; every name resolves to a `func` or `case` declaration under `Sources/` or `Tests/` except five stdlib/system APIs — `max`, `double`, `read`, `setActive`, `source` — which have no declaration in the repo and are cited in prose as such) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A rename, move, or deletion of any method that `docs/invariants*.md` cites in method-call form fails `swift test` with a message naming the invariants file, the line, and the dead citation — the docs' method-level guarantees stop being able to rot silently.

**Approach.** One new test file, `Tests/DrumPadAppTests/InvariantMethodCitationTests.swift` (under the 700-line `TestTreePolicyTests` cap; follows the `RepoRootTestSupport.swift` `repoRoot`/loader precedent and the substring-scan pattern `SourceImportManifestTests` uses). The parser is unit-tested against inline sample strings, never the real docs:

- **Grammar** — a backtick-quoted token whose content *starts with* `([A-Z][A-Za-z0-9_]*\.)?[a-z][A-Za-z0-9_]*\(` is a method citation; content after the closing paren (e.g. `` `HapticsStore.load() ?? true` ``) is allowed and ignored. The `Type.` prefix, when present, is not resolved — only the method name is (keeping the grammar tight; the no-parens `Type.member` family was measured and rejected: its tokens collide with `.swift` file paths and system types like `AVAudioSession.outputLatency`).
- **Resolution** — the citation's name resolves if `func <name>(` or `case <name>` appears in any file under `Sources/` or `Tests/` (regex substring scan). The `case` arm is required: `KitAssignmentError.incomplete(count:)` is declared `case incomplete(count: Int)` in `Sources/DrumPadCore/KitAssignment.swift`.
- **Stdlib exclusion list** — a documented constant list of exactly the five names verified 2026-12-11 to have no in-repo declaration: `max` (Swift standard library), `double` (`UserDefaults.double(forKey:)`, Foundation), `read` (`read(into:)`, system stream API), `setActive` (`AVAudioSession.setActive`), `source` (CoreMIDI C API). Each entry carries a one-line comment naming the API. A *new* stdlib citation fails the test loudly, so the list only grows deliberately — the failure message says whether to add an exclusion or fix the citation.
- **Failure message** — names the invariants file, the line number, and the missing citation, the shape `TestTreePolicyTests.testEveryCitedTestsFileExists` already uses.
- **Anti-vacuity** — the test fails if the scan finds zero method citations, printing the counts it saw (the 231/119 baseline above may have moved), so a broken parser cannot pass silently.

The plan touches **no file under `docs/`** and no existing test file: main's tip carries the known-red cap bug (BUGS.md ## Open), and the queued InvariantCitationTests plan lands a separate new file — this plan is independent of both and merges in either order.

**Files touched.**
- `Tests/DrumPadAppTests/InvariantMethodCitationTests.swift` (new; no other file changes).

**Acceptance criteria.**
- The test file exists, runs under `swift test`, and passes on the current tree: every method-form citation in `docs/invariants*.md` resolves to an in-repo `func`/`case` declaration or to the five-name exclusion list (the implementer re-verifies with the same shell scan at implementation time — the counts above were verified 2026-12-11 and may have moved).
- A dead citation fails loudly: the parser unit tests (inline samples, no docs edits) include a renamed-method case and assert the failure names the citation; a stdlib-excluded sample passes; a sample with trailing content after the closing paren (`load() ?? true` form) is parsed as a citation, not skipped.
- The anti-vacuity assertion is present and fails on an empty-citation corpus sample.
- `TestTreePolicyTests`/`SourceSizePolicyTests` stay satisfied: the new file is a single test file under the 700-line cap.
- Pre-existing known-red: the open BUGS.md cap entry is orthogonal — verify with `swift test --filter InvariantMethodCitationTests` plus the full suite's pre-existing-red list, and do not mark the cap failure as caused by this change.

### The App Store submission kit covers the privacy-policy URL (`docs/privacy-policy.md`), the listing text fields (`docs/store-listing.md`), the screenshots runbook (`docs/store-screenshots.md`), and the reviewer notes (`docs/app-review-notes.md`), but nothing covers App Store Connect's required **Support URL** field — grep of `docs/`, `README.md`, and both archives for "Support URL" finds no mention anywhere, and the M5 runbook's App Store Connect pass (`docs/m5-release.md` §3) lists every other field except it: draft `docs/support-page.md`, the repo-side copy a grown-up can read at that URL, grounded entirely in UI the app already ships (the same repo-drafts/user-hosts division `docs/privacy-policy.md` already established) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The M5 submission pass has a drafted Support URL payload: a parent-facing help page in the repo whose every claim corresponds to behavior the shipped app actually has, plus pointers to it from the two docs that walk the user through App Store Connect's fields.

**Approach.** One new doc plus two pointer edits; no code, no tests, no `docs/invariants*.md` changes (the page is prose the user edits and hosts, like `docs/privacy-policy.md` — over-pinning prose is ruled out).

- **`docs/support-page.md`** (new) — follows `docs/privacy-policy.md`'s draft conventions: a DRAFT banner ("not yet hosted"), a `[FILL IN]` contact placeholder, and a line saying the user hosts it (e.g. GitHub Pages/gist) and pastes the URL into App Store Connect's Support URL field during the M5 pass. Content, each section grounded in the named shipped seam:
  - **What DrumPad is** — one paragraph from the README brief block (16-pad MIDI drum toy for iPad, no accounts, no data collected).
  - **Connecting the SMC-PAD** — pair inside the app, never in iOS Settings; unpair/recovery and the USB-C zero-setup fallback: ground in `RootViewWording`'s `helpTitle`/`stepBluetoothPairing`/`stepSettingsRecovery`/`stepUSBFallback` statics and `docs/ios-app.md`'s Bluetooth MIDI notes.
  - **The two permissions, in parent terms** — Microphone (only while holding a pad to record) and Bluetooth (only to discover/receive MIDI): ground in `RootViewWording.micPromptMessage` and `docs/store-listing.md`'s Privacy section.
  - **Recording** — hold a pad to record, the replacement lasts only this session, nothing is saved or shared: ground in `GrownUpsSheetWording.memoryOnlyLine` and the mic prompt promise.
  - **When pads stop sounding / Bluetooth is off** — what the app itself tells you (status line, blocker note) and the grown-ups sheet rows a parent can check: ground in `RootViewWording.bluetoothBlockerNote` and `GrownUpsSheetWording.bluetoothBlockerRow`/`staleRemapRow`/`remapShortfallRow` — describe, do not invent remedies beyond the Settings-repair step the app already shows.
  - **Getting help** — the `[FILL IN]` contact line (same shape as `docs/app-review-notes.md`'s review contact).
- **`docs/m5-release.md` §3** — add one bullet: point the Support URL field at the hosted copy of `docs/support-page.md` (fill in contact, host, paste), placed with the existing privacy-report and listing-text bullets.
- **`docs/store-listing.md`** — add a short "Support" section pointing at the draft, shaped like the existing Privacy section's policy-URL line (one sentence + pointer, no duplicated content).

**Files touched.**
- `docs/support-page.md` (new)
- `docs/m5-release.md` (one bullet in §3)
- `docs/store-listing.md` (one short section)

**Acceptance criteria.**
- `docs/support-page.md` exists and answers the questions a grown-up actually has at a Support URL — what the app is, how to connect the pad, what the two permissions do, what recording does and does not keep, what to try when pads go silent, and how to reach the developer — with the contact left as an explicit `[FILL IN]` placeholder and the host-then-paste instruction present, matching `docs/privacy-policy.md`'s draft shape.
- Every behavioral claim on the page corresponds to shipped behavior traceable to the named seam (`RootViewWording`/`GrownUpsSheetWording` statics, `docs/ios-app.md`, the README brief): the implementer checks each claim against the cited source and drops or rewords any claim the app does not make (no invented features, no promises beyond the brief — e.g. nothing about cloud, accounts, or settings the app lacks).
- `docs/m5-release.md` §3 and `docs/store-listing.md` each contain a pointer to the drafted support page, so the M5 pass walks the user through the Support URL field like every other required field.
- No file outside `docs/` changes and no `docs/invariants*.md` file changes: `swift test` behavior is unchanged (verify with `swift build`; the suite has no doc-content pin over these files — `ShippingManifestTests`/`CIWorkflowTests`/`PrivacyPromiseWordingTests` read `DrumPad/` and `Sources/`, not `docs/store-*`, `docs/m5-release.md`, or a new `docs/support-page.md`).

### The invariants corpus pins every behavior to tests by name, but nothing verifies the cited tests still exist: `swift test` never fails when a cited test file is renamed, moved, or deleted, or when a cited test function is renamed, leaving `docs/invariants*.md` silently stranding its guarantees — the clean role already had to repoint 4 stale test references by hand after the PadSessionTests/AppStateRecordTests split (PLANS-DONE.md's test-split entry), and the corpus carries 144 backtick-quoted `Tests/…swift` path citations across 49 distinct files plus 503 backtick-quoted `test*` symbol citations, all resolving today (verified 2026-12-11: every cited path exists on disk; the only two `test*`-prefixed tokens that are not functions are `testSweepEnded` and `testSweepInterval`, which resolve as `let`s in `AccessibilityAnnouncer.swift` and `AppState.swift`) — pin the citations the way the repo already pins its other prose guarantees (zero-baggage dependencies, the PLAN.md §6 architecture tree, the pbxproj wiring, the generator assets) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A rename, move, or deletion of any test file or test function that `docs/invariants*.md` cites fails `swift test` with a message naming the invariants file, the line, and the dead citation — the docs' test pins stop being able to rot silently. The corpus is the repo's guarantee record ("Pinned by:" appears 128 times across the four invariants files); `InvariantsIndexTests` already pins the index, section ownership, and the 700-line cap, but nothing checks that what the corpus cites still exists.

**Approach.** One new test file, `Tests/DrumPadAppTests/InvariantCitationTests.swift` (under the 700-line `TestTreePolicyTests` cap; follows the `RepoRootTestSupport.swift` `repoRoot`/loader precedent and the `FileManager.contentsOfDirectory` enumeration `InvariantsIndexTests` uses for `docs/invariants*.md`). Two citation scans, each with its parser unit-tested against inline sample strings:

- **Path citations** — every `Tests/…swift` token must exist on disk at exactly the cited path relative to `repoRoot`. (Anchor corrected at implementation, 2026-12-11: the corpus writes these citations as plain text in parentheses — 145 by implementation-time scan, only 1 backtick-quoted — and their base names are already pinned by `TestTreePolicyTests.testEveryCitedTestsFileExists`, so this scan's added value is full-path/directory accuracy. Tokens must sit on one line; the single citation split across a line break in `invariants-app-layer.md` stays covered by the base-name pin.) Failure message: the invariants file, line number, and the missing path.
- **Symbol citations** — every backtick-quoted token matching `test[A-Z][A-Za-z0-9]*` must be defined somewhere under `Sources/` or `Tests/` as `func <name>(`, `let <name>`, or `var <name>` (substring scan of file contents, the manifest-tests' pattern). The `let`/`var` arm keeps today's two non-function citations green (`testSweepEnded`, `testSweepInterval`) while still failing when a renamed test function's citation goes stale. (Implemented as a word-boundaried definition set extracted once from every `Sources/`+`Tests/` file — the same three declaration forms, one set lookup per citation instead of a per-citation substring scan of every file.)
- **Anti-vacuity** — the test fails if the path-citation scan finds zero citations, so a broken parser cannot pass silently; it prints the counts it saw.

The plan touches **no file under `docs/`**: main's tip currently carries one known-red test from the open BUGS.md cap entry (`docs/invariants-appstate.md` at 702 lines vs the 700 cap, bugfix lane), and staying out of that file keeps this change independent of it.

**Files touched.**
- `Tests/DrumPadAppTests/InvariantCitationTests.swift` (new; no other file changes).

**Acceptance criteria.**
- The test file exists, runs under `swift test`, and passes on the current tree: every cited `Tests/…swift` path resolves and every cited `test[A-Z]…` token resolves to a `func`/`let`/`var` definition (the implementer re-verifies both facts with the same two shell scans at implementation time — the counts above were verified 2026-12-11 and may have moved).
- A dead citation fails loudly: the parser unit tests (inline samples, no docs edits) include a missing-path case and a renamed-function case, and each asserts the failure names the citation.
- The anti-vacuity assertion is present and fails on an empty-citation corpus sample.
- `TestTreePolicyTests`/`SourceSizePolicyTests` stay satisfied: the new file is a single test file under the 700-line cap.
- Pre-existing known-red: the open BUGS.md cap entry (invariants-appstate.md 702 > 700) is orthogonal — this plan edits no `docs/` file; if the cap bug is still open when implemented, verify with `swift test --filter InvariantCitationTests` plus the full suite's pre-existing-red list, and do not mark the cap failure as caused by this change.

### The App Store submission kit covers the privacy URL, the listing text fields, and screenshots, but nothing covers App Store Connect's "Notes for Review" field — draft `docs/app-review-notes.md`, grounded in the hardware-free reviewer path the app already ships (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The app's core experience depends on external hardware (an M-VAVE SMC-PAD over Bluetooth MIDI), and App Review routinely stalls or rejects hardware-dependent apps when the notes do not tell the reviewer how to exercise them (the hardware side is captured for the team in `docs/m0-capture.md`, but the reviewer-facing notes field has no draft anywhere: grep of `docs/`, `PLAN.md`, `PLANS-DONE.md`, and `BRIEF.md` for "review note", "notes to reviewer", and "app review" finds nothing that covers the submission field — `docs/licenses.md` mentions App Store reviewers only as consumers of the provenance record). The app already ships a complete hardware-free path — on-screen taps strike pads (`RootView.swift`'s `.onTapGesture` → `appState.strike`), long-press records with the mic pre-prompt (`RecordPromptGate.swift`, `MicPermission.swift`), and the grown-ups sheet holds every setting (`GrownUpsSheet.swift`) — but nothing tells a reviewer that, so a reviewer without an SMC-PAD may see "Listening for pads… 0/16" and reject the app as incomplete. This plan turns the shipped UI into one reviewer-notes draft the user pastes into App Store Connect.

**Approach.** One new document, `docs/app-review-notes.md`, opening with the same DRAFT banner style the other submission docs use (the copy is the user's to edit before submission), with five labeled sections:

- **What the app is** — two or three sentences from the README brief block's pitch: a 16-pad drum toy for iPad mirroring the SMC-PAD; no account, no login, no purchase wall; all 16 kit sounds playable on first launch with zero setup.
- **Reviewing without the hardware (the reviewer path)** — states plainly that the reviewer can play the entire product with fingers only: quick tap on an on-screen pad strikes it (sound + flash), long-press a pad to record a mic replacement (with the app's own mic pre-prompt), and the grown-ups sheet holds volume, remap, sweep, and diagnostics. Each claim names the shipping symbol it is grounded in (`RootView.swift` `.onTapGesture`/`appState.strike`, `RecordPromptGate.swift`, `GrownUpsSheet.swift`) so the section stays grep-checkable.
- **Reviewing with the SMC-PAD** — connect inside the app, never in iOS Settings (Settings-level pairing breaks the connection — the same warning `docs/ios-app.md`'s Bluetooth MIDI notes section gives), then auto-map picks up the controller's notes; pads flash on strike.
- **Permissions** — Microphone (record a session-only replacement sound) and Bluetooth (BLE MIDI discovery) are the only two permissions, matching `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` + `NSBluetoothAlwaysUsageDescription`; nothing is collected — "Data Not Collected", pointing at `docs/privacy-policy.md` rather than duplicating it. The stale "Microphone is the only permission" wording must not appear.
- **Demo video and contact** — a placeholder block: Apple commonly requests a short demo video for hardware-dependent apps; the user records one and pastes the link here, and fills in the review-contact line. No URL is invented.

The document cross-references `docs/store-listing.md`, `docs/store-screenshots.md`, `docs/m5-release.md`, and `docs/privacy-policy.md` by path only. The plan deliberately touches **no existing file**: the in-flight store-listing plan adds its own pointer line to `docs/m5-release.md` §3 and the queued store-screenshots plan adds a bullet to `docs/ios-app.md`'s artifact list — editing those regions from a third plan invites merge conflicts.

**Files touched.**
- `docs/app-review-notes.md` (new; no other file changes).

**Acceptance criteria.**
- `docs/app-review-notes.md` exists, opens with a line marking it a DRAFT for the user to edit before submission, and contains the five labeled sections above.
- The hardware-free section names the three reviewer-reachable behaviors (tap-to-strike, long-press record with mic pre-prompt, grown-ups sheet settings) and each names a symbol that exists in the repo at implementation time (`RootView.swift`, `RecordPromptGate.swift`, `MicPermission.swift`, `GrownUpsSheet.swift`); the hardware section carries the "connect in-app, not in iOS Settings" warning.
- The Permissions section states "Data Not Collected" and names Microphone and Bluetooth as the only permissions, and contains no "Microphone is the only permission" wording.
- No sentence claims a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer, sample manager, IAP/subscription), and the Demo-video block is a placeholder with no invented URL.
- The document cross-references `docs/store-listing.md`, `docs/store-screenshots.md`, `docs/m5-release.md`, and `docs/privacy-policy.md` by path, and `git status` shows the change touches only the new file.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (same filter facts as the m5-release, privacy-policy, store-listing, and store-screenshots plans — re-verify with the same grep at implementation time).

### The App Store submission kit has the policy URL (`docs/privacy-policy.md`, merged) and the queued listing text (`docs/store-listing.md`), but nothing covers App Store Connect's required screenshots: draft `docs/store-screenshots.md`, a capture runbook grounding every recommended screen in UI the app already ships (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** App Store Connect requires at least one screenshot per required iPad display size at submission, and the repo has no guidance for producing them: grep of `docs/`, `PLAN.md`, `PLANS.md`, and `PLANS-DONE.md` for "screenshot" finds nothing, `docs/m5-release.md` §3 walks Archive → Upload → the privacy answer but stops before the screenshot fields, and the queued `docs/store-listing.md` draft covers text fields only. Without a runbook, the user captures whatever is on screen at upload time — risking shots that show a state the app does not ship, claim a brief non-goal, or miss the product's selling points (the 4×4 grid mirroring the SMC-PAD, the session-recording corner marker, the grown-ups sheet). This plan turns the shipped UI surface into one capture checklist the user works through on a simulator before filling the screenshot fields.

**Approach.** One new document, `docs/store-screenshots.md`, opening with the same DRAFT banner style the other submission docs use (the copy and the final shot selection are the user's to make before submission), with three sections:

- **How to capture** — the concrete path: run the app in the iOS Simulator (the same headless-built scheme `docs/ios-app.md` documents), capture in **landscape** (the brief is landscape-first and `DrumPad/Info.plist` ships `UIInterfaceOrientationLandscapeLeft`/`UIInterfaceOrientationLandscapeRight`), and save with `xcrun simctl io booted screenshot <file>.png`. The doc states that the required display sizes are whatever the App Store Connect screenshot fields request at upload time, and hardcodes no pixel dimensions (none are verifiable in this repo, and Apple changes the classes).
- **Recommended screens** — a short list of states the app already ships, each naming the source file or symbol that renders it so the list stays grep-checkable against the code: the main 4×4 grid with the status line (`RootView.swift`, `RootView.statusText`), a pad holding a session recording with its white corner marker (`RootView.swift`'s "Session-recording marker"), the grown-ups sheet open with its volume/remap/sweep rows (`GrownUpsSheet.swift`), an in-flight "Test all pads" sweep flash (`GridSessionState` flash mirrored through `RootView`), a record gesture armed (`RecordingGesture.swift`), and the Bluetooth-blocker or connection-help read-out (`BluetoothStatus.swift`, connection help in `RootView`). No screen may depict or imply a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer).
- **How the shots serve the listing** — one paragraph pointing at `docs/store-listing.md` (the queued text-field draft) and `docs/m5-release.md` §3 (the upload pass), so the three submission docs cross-reference without duplicating each other.

The plan deliberately does **not** edit `docs/m5-release.md` or `docs/store-listing.md` — the in-flight store-listing plan adds its own pointer line to m5-release §3, and touching the same region from two plans invites a merge conflict; cross-references are by path only.

**Files touched.**
- `docs/store-screenshots.md` (new).
- `docs/ios-app.md` (one bullet in the shipping-artifacts list, next to the existing `docs/privacy-policy.md` and `docs/m5-release.md` bullets, same pattern).

**Acceptance criteria.**
- `docs/store-screenshots.md` exists, opens with a line marking it a DRAFT for the user to edit before submission, and contains the three sections above.
- The How-to-capture section names `xcrun simctl io booted screenshot` and requires landscape capture, matching `DrumPad/Info.plist`'s landscape keys and the brief's landscape-first constraint; it contains no hardcoded screenshot pixel dimensions.
- Every recommended screen names a state and source file/symbol that exists in the repo at implementation time (each named symbol greps: `RootView.swift`, `GrownUpsSheet.swift`, `RecordingGesture.swift`, `BluetoothStatus.swift`, `GridSessionState`), and no recommended screen or sentence implies a brief non-goal.
- The document cross-references `docs/store-listing.md` and `docs/m5-release.md` by path.
- `docs/ios-app.md`'s artifact list contains a bullet linking `docs/store-screenshots.md`.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (same filter facts as the m5-release, privacy-policy, and store-listing plans — re-verify with the same grep at implementation time).

### App Store submission needs listing metadata the repo has none of: draft `docs/store-listing.md` from the brief and the privacy posture that already ships (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** App Store Connect asks for listing metadata at submission — app name, subtitle, description, keywords, and a What's New line — and the repo has no draft of any of it (grep of `docs/`, `PLANS-DONE.md`, and `BRIEF`/`PLAN` for "store listing", "subtitle", and "keywords" finds nothing; the only submission-path docs are `docs/m5-release.md`, whose §3 walks Archive → Upload → privacy answer but stops before the text fields, and the queued privacy-policy draft covers the policy URL, not the listing). Writing the pitch at upload time risks copy that contradicts the shipped privacy posture ("Data Not Collected"; mic + Bluetooth as the only permissions, per the user's answered Option 1 in QUESTIONS.md) or over-claims past the brief's non-goals. This plan turns the brief and the artifacts that already ship into one editable draft the user pastes into App Store Connect.

**Approach.** One new document, `docs/store-listing.md`, drafted (not final — the header banner says the copy is the user's to edit before submission) from these existing sources of truth, with nothing invented:

- The README brief block: the product pitch ("Koala Sampler distilled to its essence", 4×4 grid mirroring the SMC-PAD, zero-setup first launch, session-only recordings), the audience (a 4–6-year-old handed the iPad; the grown-ups sheet for setup), and the non-goals (no accounts, no cloud, no sharing, no FX chains) — the description is written from these, and no sentence claims anything on the "Not this" list.
- `DrumPad/Info.plist`'s two usage keys and `DrumPad/PrivacyInfo.xcprivacy`: the listing's privacy note states "Data Not Collected" and names Microphone and Bluetooth as the only permissions (the corrected wording — the README brief block's "Microphone is the only permission" line is a known-stale open question and must not propagate into the draft). The privacy section points at `docs/privacy-policy.md` (the queued draft) for the hosted policy instead of duplicating it; if that file is not yet on disk when implemented, the section says the policy draft is coming and hosts nothing.
- PLAN.md §14: pricing is the user's call ("free or $2.99 one-time, no IAP"), so the draft carries a one-line "Pricing — user's decision" note listing both options rather than choosing.
- Hardware facts from PLAN.md §4 / the brief: the draft names M-VAVE SMC-PAD compatibility over Bluetooth MIDI and USB-C in the description, since the exact-hardware match is the brief's stated selling point.

The document carries labeled blocks, one per App Store Connect field: **App name** (2–3 candidates, each within Apple's 30-character limit), **Subtitle** (one line, within 30 characters), **Description** (within 4096 characters), **Keywords** (one comma-separated string within 100 characters including commas, drawn from the brief's own vocabulary — e.g. drum, pads, MIDI, sampler, kids, music, SMC-PAD), **What's New (1.0)** (one or two lines), and **Privacy** (the Data-Not-Collected note + policy pointer above).

Finally, `docs/m5-release.md` §3 gains one pointer line so the release pass links to the listing draft at the step where the text fields get filled.

**Files touched.**
- `docs/store-listing.md` (new).
- `docs/m5-release.md` (one pointer line in §3).

**Acceptance criteria.**
- `docs/store-listing.md` exists, opens with a line marking the copy a DRAFT for the user to edit before submission, and contains the six labeled blocks above (App name, Subtitle, Description, Keywords, What's New, Privacy).
- Field limits hold as observable character counts of the file's blocks: every App name candidate and the Subtitle are at most 30 characters; the Keywords string is at most 100 characters including commas; the Description is at most 4096 characters.
- The Privacy block states "Data Not Collected" and names Microphone and Bluetooth as the only permissions — matching `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` + `NSBluetoothAlwaysUsageDescription` and the manifest's empty collected/tracking arrays — and contains no stale "Microphone is the only permission" wording.
- No sentence in the Description claims a brief non-goal (account, cloud, sharing, analytics, FX chains, sequencer, sample manager, IAP/subscription), and the description names SMC-PAD Bluetooth MIDI and USB-C compatibility.
- Pricing appears only as the "user's decision" note listing free and $2.99 one-time (PLAN.md §14), never as a chosen price.
- `docs/m5-release.md` §3 contains a link to `docs/store-listing.md`.
- `swift test` stays green: no test reads non-invariants `docs/` file contents (as with the m5-release and privacy-policy plans — re-verify with the same grep at implementation time: `InvariantsIndexTests`/`TestTreePolicyTests` filter the `invariants` prefix).

### App Store submission needs a privacy-policy URL and the repo has no privacy policy: draft `docs/privacy-policy.md` from the privacy posture that already ships (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Every App Store submission requires a privacy-policy URL — a field App Store Connect asks for even on "Data Not Collected" apps, on the M5 shipping path the queued runbook (`docs/m5-release.md`) walks. Nothing in the repo backs that field today: `git ls-files | grep -i privacy` finds only `DrumPad/PrivacyInfo.xcprivacy` (the manifest) and `PrivacyPromiseWordingTests`, and grep for "privacy policy" across `docs/`, `PLAN.md`, and `BRIEF.md` finds nothing. The manifest, the Info.plist usage strings, and the brief already pin the app's privacy facts; this plan turns them into one hostable draft so the user pastes/hosts it and the M5 pass has something to put in the URL field.

**Approach.**
- New `docs/privacy-policy.md`, a draft (header says so, with a date/contact placeholder for the user to fill — hosting and the URL are the user's) with four sections, each grounded in an artifact that already ships:
  1. Data collected: none — "Data Not Collected", matching the brief, the empty `NSPrivacyTrackingDomains`/`NSPrivacyCollectedDataTypes` arrays in `DrumPad/PrivacyInfo.xcprivacy`, and PLAN.md §12 criterion 6.
  2. Permissions: Microphone — "only while you hold a pad to record a replacement sound", mirroring `DrumPad/Info.plist`'s `NSMicrophoneUsageDescription` and the promise `RootView.micPromptMessage` pins ("Nothing is saved or shared.", via `PrivacyPromiseWordingTests`); Bluetooth — "only to discover and receive MIDI from your wireless pad", mirroring `NSBluetoothAlwaysUsageDescription`.
  3. What stays on the device: settings (remap bindings, master volume, haptics toggle) in UserDefaults via `RemapStore`; recorded sounds are in-memory only and vanish at relaunch (R5, `RecordingSession`); no accounts, no analytics, no network calls at all (verified 2026-12-11: grep of `Sources/` finds no `URLSession`, `NWConnection`, or Network import).
  4. Required-reason API uses, mirroring the manifest's two `NSPrivacyAccessedAPITypes` entries so the hosted policy and `PrivacyInfo.xcprivacy` cannot drift apart in spirit: UserDefaults (CA92.1) for on-device settings; system uptime (35F9.1) for `AppState.defaultClock` and `MicCapture`'s capture deadline.
- `docs/ios-app.md`: one bullet for `docs/privacy-policy.md` in the "What is where" list, next to the `DrumPad/PrivacyInfo.xcprivacy` bullet (the queued m5-release plan puts its own bullet elsewhere in the same list — a different spot in the same file).

**Files touched.** New `docs/privacy-policy.md`; one bullet in `docs/ios-app.md`'s "What is where". No source changes.

**Acceptance criteria.**
- `docs/privacy-policy.md` exists with all four sections above, contains the exact phrase "Data Not Collected", names both permission purposes in wording that matches the two `*UsageDescription` strings in `DrumPad/Info.plist`, and states that recorded sounds are never persisted while settings are stored on-device.
- Every factual claim in the policy greps to a shipped artifact: the manifest's empty arrays and two categories, both usage-description keys, `RootView.micPromptMessage`'s "Nothing is saved or shared.", and the absence of any network API in `Sources/` (the policy asserts no network calls; the criterion verifies it by grep).
- The document contains no markdown link to a file that is not tracked in git; `docs/m5-release.md` is referenced in backticks only (that plan is queued/claimed and may not have merged when this one lands).
- `docs/ios-app.md`'s "What is where" section lists `docs/privacy-policy.md`.
- `swift test` stays green: no test reads `docs/*.md` contents (verified 2026-12-11: `InvariantsIndexTests`/`TestTreePolicyTests` filter `hasPrefix("invariants")`; the only `docs/ios-app.md` mentions under `Tests/` are failure-message strings in `AssetGeneratorMirrorTests`).

### M5 release runbook: `docs/m5-release.md` turns the last milestone's shipping pass into one checklist, with every PLAN.md §12 criterion mapped to how it gets verified (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** M5 (PLAN.md §11: "licenses pass, privacy labels, TestFlight with a real kid + real SMC-PAD"; exit: "§12 acceptance criteria pass") is the last milestone, and its artifacts already ship and are pinned — `docs/licenses.md`, `DrumPad/PrivacyInfo.xcprivacy`, the two Info.plist permission keys (`ShippingManifestTests`), the icon/launch generators in `Tools/` — but no procedure ties them into one release pass, and the seven §12 criteria have no per-criterion map of what is verifiable in-app today versus what needs the real SMC-PAD versus what is the user's call. This plan adds that runbook so one release pass uses every shipped artifact and leaves the user a complete M5 checklist.

**Approach.**
- New `docs/m5-release.md` with four sections:
  1. Versioning: bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in both configurations of `DrumPad.xcodeproj/project.pbxproj` (both currently `1.0` / `1`); `CURRENT_PROJECT_VERSION` must be unique per TestFlight upload; `AppVersion.summary(from:)` reads `CFBundleShortVersionString` then `CFBundleVersion` for the About-section read-out.
  2. Pre-flight (all team-verified today): run the headless build exactly as `.github/workflows/ci.yml` does (`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO`); `swift test` green; privacy manifest current (`docs/ios-app.md`: any new required-reason API must be added to `DrumPad/PrivacyInfo.xcprivacy` — `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest` enforces it); licenses record current (`docs/licenses.md` re-verify commands); icon/launch assets fresh (`swift Tools/make_app_icon.swift` / `swift Tools/make_launch_screen.swift` after any `KitPalette` change; `AssetFreshnessTests`).
  3. Archive and TestFlight: Xcode product → Archive with the checked-in signing values (`DEVELOPMENT_TEAM`/`PRODUCT_BUNDLE_IDENTIFIER = com.znation.drumpad.app` — the values `docs/ios-app.md` says stay the user's to change), Validate, Upload; App Store Connect privacy report answers "Data Not Collected" (§12 criterion 6) backed by `PrivacyInfo.xcprivacy`'s empty tracking/collected arrays.
  4. §12 criteria board: one row per criterion with its verification path — criteria 3/4/5/6 "in-app today" (first-launch playability; record → replay → relaunch restores defaults; the grown-ups sheet's About latency read-out (`GrownUpsSheetWording.latencyRow`) for criterion 5; privacy report for criterion 6) and criteria 1/2/7 "real SMC-PAD" via the M0 capture session the queued runbook documents — referenced in backticks as `docs/m0-capture.md`, never as a markdown link (that file may not have merged when this one lands; a dangling link fails the criteria below).
- `docs/ios-app.md`: one bullet for `docs/m5-release.md` in the "What is where" list (the queued m0-capture plan adds its pointer to the "Bluetooth MIDI notes" section — a different spot in the same file).

**Files touched.** New `docs/m5-release.md`; one bullet in `docs/ios-app.md`'s "What is where". No source changes.

**Acceptance criteria.**
- `docs/m5-release.md` exists with all four sections above, and every §12 criterion (1–7) appears on the board with a verification path; each "in-app today" path names a location that exists — grepping `Sources/DrumPadApp/` finds `latencyRow`, and `DrumPad/PrivacyInfo.xcprivacy` + both `NSMicrophoneUsageDescription`/`NSBluetoothAlwaysUsageDescription` keys are named.
- The pre-flight xcodebuild command matches the `run:` line in `.github/workflows/ci.yml` verbatim, and the bundle id, version keys (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`), Tools script paths, and `PrivacyInfo.xcprivacy` path each grep to a match in the repo.
- The document contains no markdown link to a file that is not tracked in git (in particular no link to `docs/m0-capture.md` while that plan is still queued); every other relative link resolves.
- `docs/ios-app.md`'s "What is where" section lists `docs/m5-release.md`.
- `swift test` stays green: no test enumerates non-invariants `docs/` files (verified 2026-12-11: `InvariantsIndexTests`/`TestTreePolicyTests` filter `hasPrefix("invariants")`; `PlanTreeSyncTests` scans `Sources/` only).

### M0 real-hardware capture runbook: `docs/m0-capture.md` turns the user's SMC-PAD session into a consistent, team-actionable result (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The remaining milestone work the team cannot do itself is M0's exit — "Pad note port + note ranges identified on real hardware; quirks documented" (PLAN.md §11) — plus §12 criteria 1/2 (all 16 pads sound correctly over Bluetooth-only and USB) and §13's Settings-pairing quirk. The app already ships every capture instrument (the Controller activity rows, the Connection row, and the `MIDIDiagnostics` os_log mirror of every decoded event under subsystem `com.drumpad.DrumPadApp`, category `MIDI`), but nothing tells the user how to run the session or in what shape to return results — "quirks documented" has no defined output today. This plan adds the runbook so one hardware session yields what the team can act on (auto-map hardening, quirk documentation).

**Approach.**
- New `docs/m0-capture.md` with five sections:
  1. What to bring back: endpoint names as seen over USB-C and over Bluetooth (the sheet's Connection row reads "Connected controller: <name>" / "No controller connected" — `GrownUpsSheetWording.controllerRow(name:)`), the note number each of the 16 pads sends per SMC-PAD preset/bank, and observed quirks.
  2. In-app strike pass: grown-ups sheet → Controller activity; strike each pad once in reading order; read each strike's endpoint/note/velocity/pad from the activity rows (formatter `GrownUpsSheetWording.activityRow(_:)`, empty state `emptyActivityRow`); note that the on-screen monitor keeps only the newest 32 events (`MIDIActivityLog.capacity`), so a full capture uses the system-log pass below.
  3. Full system-log capture: a Console.app / `log collect` procedure filtered to subsystem `com.drumpad.DrumPadApp`, category `MIDI` (the exact `Logger(subsystem:category:)` values in `Sources/DrumPadApp/MIDIDiagnostics.swift`), and what each mirrored line means — decoded event (endpoint, note, velocity, routed pad or nil), endpoint appear/disappear, and a refused MIDI start with its `OSStatus` (the four `MIDIDiagnostics` methods).
  4. Bluetooth pass per the shipped help and §13: never pair in iOS Settings, pair inside the app; if discovery fails, follow the in-app "How to connect" recovery steps (`RootViewWording.helpTitle`/`stepBluetoothPairing`/`stepSettingsRecovery`/`stepUSBFallback`); then the same 16-pad strike pass, recording whether each strike sounds and flashes its on-screen pad.
  5. Result template: a markdown table (one row per preset/bank, note numbers for pads 1–16), endpoint-name fields for both transports, a quirks list, and where to return results (the director; or an answer on the QUESTIONS.md M0 entry when one is open).
- `docs/ios-app.md`: one pointer line to `docs/m0-capture.md` in the "Bluetooth MIDI notes" section.

**Files touched.** New `docs/m0-capture.md`; one link line in `docs/ios-app.md`. No source changes.

**Acceptance criteria.**
- `docs/m0-capture.md` exists, and every UI string it quotes matches a shipped constant verbatim — "Connected controller: "/"No controller connected" (`GrownUpsSheetWording.controllerRow(name:)`), "Listening for pads… N/16" (`RootViewWording.statusText`), and the activity-row wording (`GrownUpsSheetWording.activityRow(_:)`): grepping each quoted string in `Sources/DrumPadApp/` finds it.
- The log-capture procedure names the subsystem `com.drumpad.DrumPadApp` and category `MIDI` exactly as `MIDIDiagnostics.swift` constructs its `Logger`, and gives at least one copy-pasteable capture command (`log collect` or a Console.app filter recipe).
- The result template covers all 16 pads per preset/bank, endpoint-name fields for both USB-C and Bluetooth, and a quirks list — enough to fill M0's exit ("note port + note ranges identified … quirks documented") as a form a non-developer can complete.
- `docs/ios-app.md`'s "Bluetooth MIDI notes" section links to the runbook.
- `swift test` stays green: the new file is untouched by the docs tests (verified 2026-12-11: the only `docs/` enumerations in `Tests/` are `InvariantsIndexTests`/`TestTreePolicyTests`, both filtering `hasPrefix("invariants")`, and `PlanTreeSyncTests` scans `Sources/` only).

### Pin the pad fill-color precedence: extract `RootView.padFillColor`'s decision into a pure static and test it (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The pad's fill color encodes its state — solid red while the pad
records, accent while flashing, otherwise the kit sound's hue, dim gray for a
pad with no kit sound (`docs/invariants-appstate.md`: "flashing keeps
`Color.accentColor`, recording keeps solid red with the countdown read-out").
The decision lives in the private `RootView.padFillColor(_:)` and no test pins
its precedence: a swapped branch (e.g. a pad whose pre-record strike flash is
still active showing the accent instead of red the moment `recordingPad` is
set, or the gray fallback swallowing a kit pad) would ship silently. The
existing pins (`testKitSoundForPadFollowsDefaultKit` et al.) cover
`AppState.kitSound(forPad:)`, not the view-side ordering.

**Approach.** Follow the established `RootViewWording.swift` pattern (pure
statics, view body read-verified — no host-side SwiftUI tests exist): add a
`PadFillRole` enum (`.recording`, `.flashing`, `.kitColor`, `.noKitSound`)
and a static `RootView.padFillRole(recording: Bool, flashing: Bool,
hasKitSound: Bool) -> PadFillRole` that encodes the precedence: recording
first, then flashing, then kit color, then the no-kit fallback. Change
`RootView.padFillColor(_:)` to call the static and map the role to its
`Color` (the mapping stays in the view; the decision is the pinned part).
Pin the precedence with new tests in `RootViewStatusTests.swift`. Update the
`docs/invariants-appstate.md` kitSound bullet in the same commit to name the
new pin, per the invariants rule.

**Files touched.** `Sources/DrumPadApp/RootViewWording.swift`,
`Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/RootViewStatusTests.swift`,
`docs/invariants-appstate.md`.

**Acceptance criteria.**

1. `swift test` passes with new `RootViewStatusTests` cases pinning the
   observable precedence: a pad that is both recording and flashing (a strike
   flash still active when the record gesture arms) resolves to the recording
   role — red, not accent; flashing-without-recording resolves to the flashing
   role; neither resolves to the kit-color role when a kit sound exists, and
   to the no-kit fallback role when it does not.
2. `RootView.padFillColor(_:)` delegates the decision to the static and only
   maps role → `Color` — verifiable by reading `RootView.swift` (the rendered
   colors themselves are unchanged; the recording red, flash accent, kit hue,
   and gray fallback each still render exactly as before).
3. The `docs/invariants-appstate.md` bullet that states the fill guarantee
   names the new test(s) as its pin.

### The brief's zero-baggage shipping guarantees are pinned only by prose and a one-time manual pass: `swift test` never fails when a third-party package dependency lands in `Package.swift` or a bundled audio file appears under the shipping directories — the brief forbids both ("No third-party audio SDKs, no backend, no analytics, no accounts"; "Prefer procedurally synthesized or CC0 sounds; no licensing baggage"), `docs/licenses.md` records both as verified 2026-12-11 (no audio-extension files tracked; imports allowlisted by `SourceImportManifestTests`), and both are green today (verified 2026-12-11: `git ls-files | grep -Ei '\.(wav|aif|aiff|mp3|m4a|flac|ogg|aac)$'` is empty; `Package.swift` contains no `.package(` or URL literal; every file under `Sources/`, `DrumPad/`, `Tools/` is `.swift`, `.png`, `.json`, `.plist`, or `.xcprivacy`) — a feature that adds an SPM dependency or drops a recorded sample into `Sources/` or `DrumPad/` builds green and ships the app the brief says it will not be (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Make the brief's zero-baggage guarantees fail `swift test` on drift, in the same
manifest-text-pin style `PackageSettingsTests`, `ShippingManifestTests`, and
`SourceImportManifestTests` already use — so the "no third-party audio SDKs" and "no licensing
baggage" lines stop resting on a one-time manual verification.

**Approach.**

1. New `Tests/DrumPadAppTests/LicenseBaggageTests.swift`, using `readRepoText` /
   `repoRoot` from `RepoRootTestSupport.swift`. Two pin tests, each with a pure helper behind
   it (the `*MarkerReportsViolation` helper-test shape `ShippingManifestTests` uses) so the
   violation paths are unit-tested over synthetic input without editing repo files:
   - `testPackageDeclaresNoExternalDependencies` — helper: given the manifest text, return
     every line containing `.package(` or a remote-path URL literal (`url:` followed by a
     quoted string). Empty is the contract; non-empty fails with the offending lines quoted
     and a message naming the brief's "No third-party audio SDKs" constraint and pointing at
     `docs/licenses.md` §3 as the place an accepted dependency must be recorded. Today the
     manifest has no package-level `dependencies:` parameter at all, so the pin is green.
   - `testNoAudioAssetsInShippingDirectories` — helper: given a directory URL and the audio
     extension set `{wav, aif, aiff, mp3, m4a, flac, ogg, aac}` (the same set
     `docs/licenses.md` §1's verification command uses), return the relative paths of files
     whose extension matches case-insensitively. Run it over `Sources/`, `DrumPad/`, and
     `Tools/` (the directories whose contents ship or generate shipped artifacts; a repo-wide
     walk would traverse `.build/` and `.git/`). Empty is the contract; non-empty fails
     listing the offending paths and naming `docs/licenses.md` §1 (kit sounds are
     synthesized at runtime, never stored).
   Deliberately NOT pinned: png/json/plist/xcprivacy assets (already covered by
   `AssetFreshnessTests`, `ShippingManifestTests`, and the generator-mirror pins), and the
   import allowlist (`SourceImportManifestTests` pins that; this plan adds no import checks).
2. `docs/invariants-app-layer.md`: one bullet in the text-pin guard cluster near the
   `ShippingManifestTests` / `PackageSettingsTests` / `CIWorkflowTests` bullets (~lines
   400–445), naming `LicenseBaggageTests` as the pin for the no-dependency and no-audio-file
   guarantees. Two queued plans also append bullets to this cluster; put this bullet at the
   cluster's end to keep merge conflicts trivial if they land first.
3. No `Sources/`, `Package.swift`, or workflow changes; the directory-based test target
   picks the new file up with no manifest edit.

**Files touched.** New: `Tests/DrumPadAppTests/LicenseBaggageTests.swift`.
Edited: `docs/invariants-app-layer.md` (one pin-cluster bullet).

**Acceptance criteria.**

1. `swift test` passes on the tree as it stands (verified green inputs 2026-12-11: no
   external package declaration, no audio-extension files under the three directories).
2. Adding a `.package(url: "…", …)` or `.package(path: "…")` line to `Package.swift`
   turns the suite red, with the failing test quoting the offending line and naming the
   brief's no-third-party-SDKs constraint; removing it turns the suite green again.
3. Creating a file such as `Sources/DrumPadCore/take.wav` (or any of the eight extensions,
   in any case) under `Sources/`, `DrumPad/`, or `Tools/` turns the suite red with the
   failing test naming the file's relative path; deleting it turns the suite green again.
4. The two helpers' violation cases are covered by unit tests over synthetic manifest text
   and synthetic directory listings (one offending line, one offending file, both clean) —
   no test edits `Package.swift` or the shipping directories at runtime.
5. `docs/invariants-app-layer.md` gains the bullet in the same change, and
   `InvariantsIndexTests` stays green (line cap intact; the file is at 456 lines before the new bullet).
6. `SourceImportManifestTests`, `ShippingManifestTests`, and `AssetFreshnessTests` stay
   green — this plan adds one test file and one doc bullet and asserts nothing they pin.

### PLAN.md §6's architecture tree is pinned only by care: nothing fails `swift test` when a `Sources/` file is added, renamed, or removed without updating it — the clean role already had to repoint stale AppState-split pointers by hand after the extension split (5fc44ac), and the tree's 54 filenames currently match the on-disk listing exactly (set-diff of `Sources/DrumPadCore` + `Sources/DrumPadApp` against the fenced tree block, verified 2026-12-11), so a green pin is available today (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Make architecture-doc drift fail `swift test`: every `.swift` filename under `Sources/DrumPadCore` and `Sources/DrumPadApp` appears in PLAN.md §6's fenced architecture tree, and every `.swift` filename the tree lists exists on disk.

**Approach.** Add `Tests/DrumPadAppTests/PlanTreeSyncTests.swift`, following the existing text-pin pattern (`RepoRootTestSupport.swift`'s `repoRoot` / `readRepoText` helpers, as `ShippingManifestTests` and `SourceImportManifestTests` use them): read `PLAN.md`, extract the fenced code block in §6 (the tree block — the only fenced block in the file), pull every `*.swift` token from it, and compare that set against the union of filenames in the two `Sources/` directories (directory enumeration via `FileManager`, no new dependency). Put the comparison in a pure helper (set of tree names vs set of disk names → list of missing/extra names) so synthetic drift is unit-tested without editing PLAN.md, mirroring `ShippingManifestTests`'s `*MarkerReportsViolation` helper-test shape. Failure messages name the missing and extra filenames.

**Files touched.** `Tests/DrumPadAppTests/PlanTreeSyncTests.swift` (new); `docs/invariants-app-layer.md` (one bullet in the text-pin guard cluster next to the `ShippingManifestTests` / `SourceImportManifestTests` / `CIWorkflowTests` bullets — the file is at 445 lines, under the 700-line cap).

**Acceptance criteria.**
1. `swift test` is green on the tree as it stands (verified in sync 2026-12-11).
2. A test fails when a `.swift` file exists under either `Sources/` target but its name is absent from PLAN.md §6's tree block, with the failure naming the missing file; a companion test fails the reverse direction (tree lists a name not on disk), naming the extra file.
3. The pure helper's drift cases (one missing, one extra, both, neither) are covered by unit tests over synthetic tree text — no test edits PLAN.md or `Sources/` at runtime.
4. Renaming a file (delete + add) is caught by the same set comparison — the two direction tests cover it; no separate rename logic.
5. `docs/invariants-app-layer.md` gains the pin bullet in the same change, and `InvariantsIndexTests` stays green (line cap intact).

### The Xcode project's shipping-critical wiring is pinned only by prose: `swift test` never reads `DrumPad.xcodeproj/project.pbxproj` (grep of `Tests/` finds the string only in `CIWorkflowTests` comments about the workflow's command line), yet the project file carries four guarantees the docs and the brief make — the app target consumes the pinned `DrumPad/Info.plist` (`INFOPLIST_FILE = DrumPad/Info.plist` + `GENERATE_INFOPLIST_FILE = NO`, the file whose two permission keys `ShippingManifestTests.testPermissionUsageDescriptionKeysPinned` pins), the target stays iPad-only (`TARGETED_DEVICE_FAMILY = 2`, the brief's "No iPhone layout yet"), the deployment floor stays 17.0 (`IPHONEOS_DEPLOYMENT_TARGET = 17.0`, which `docs/ios-app.md` states and the unguarded `.accessibilityAction` calls in `RootView.swift`/`GrownUpsSheet.swift` rely on), and `Sources/DrumPadApp` stays a `PBXFileSystemSynchronizedRootGroup` (`docs/ios-app.md`: "new files are picked up automatically, no project.pbxproj edits") — an Xcode-side edit that repoints the Info.plist, widens the device family, lowers the floor, or drops the synchronized group builds green on the macOS check and ships an app whose permissions, device support, or source set silently changed; the same file's signing step has already drifted once (the user's commit c39704e set `PRODUCT_BUNDLE_IDENTIFIER = com.znation.drumpad.app` and `DEVELOPMENT_TEAM = YT36C89H6N`, while `docs/ios-app.md` still says the bundle id is `com.drumpad.app` and signing "cannot be pre-configured in the repo") (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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
Edited: `docs/invariants-app-layer.md` too — the pin registry gained one bullet naming
`XcodeProjectWiringTests` (the entry scoped two files; the guarantee registry is part of
landing a new pin).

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
   (no overlap: this plan adds one test file and the doc/registry edits above; the queued test-split
   plan touches different files).

### The two largest test files are oversized monoliths: `PadSessionTests.swift` (1723 lines, 75 test functions, 25 test MARK sections) and `AppStateRecordTests.swift` (1640 lines, 57 test functions, 20 MARK sections) each violate the "small enough to read in one sitting" principle and are 2.3× the 700-line cap the project pins for `docs/invariants*.md` (`InvariantsIndexTests.testEveryInvariantsFileStaysUnderTheLineCap`) — the Sources side already has a split planned (the AppState.swift extension-file split, queued separately), but nothing covers the test tree, and `docs/invariants*.md` cites both filenames 48 times by path (26× in invariants-padsession.md alone, plus bare `(PadSessionTests.swift)` forms), so a move that leaves citations stale silently breaks the docs' test pins — the clean role had to repoint 4 such references by hand after the docs split (d620fbe) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Bring the Tests tree under the same read-in-one-sitting bar as the rest of the repo:
split each oversized test file into themed test classes over a shared fixture-support file,
repoint every doc citation to the new homes, and pin both invariants (per-file line cap, citation
freshness) with one new test file so the split cannot rot.

Touches only `Tests/` and `docs/` — fully independent of the queued AppState.swift Sources split
(no file overlap; that plan's `SourceSizePolicyTests` pins `Sources/`, this one pins `Tests/`).

**Approach.**

1. New `Tests/DrumPadCoreTests/PadSessionTestSupport.swift` (the `AppStateTestSupport.swift`
   pattern): move the file's private fixtures here as internal declarations — `Clock` (verified
   the only `Clock` in DrumPadCoreTests), the `endpoint`/`endpointB` `MIDIEndpointInfo` lets,
   and the helpers `makeSession`, `autoMap`, `autoMapMergedFallback`, `makeMappedSession`,
   `armRecordingOnPad3`, `assertOutcomesEqual`, `assertSilentUnmappedStrikes`,
   `assertEmptyBuffer`, `assertInitThrowsSampleRateOutOfRange` (verified none of these names is
   declared elsewhere in the target). Free functions/classes, no XCTestCase.
2. Split `PadSessionTests.swift`'s test sections into seven themed `final class …: XCTestCase`
   files, methods moved verbatim (counts verified 2026-12-11, sum 75):
   - `PadSessionStrikeTests.swift` — Zero-config flow (2), Releases and unmapped notes (1),
     Direct pad strike (1), Garbage discovery stream (3), Live-endpoint strike gate (3) = 10
   - `PadSessionFlashTests.swift` — soundless flash seam (4), Flash expiry (1) = 5
   - `PadSessionEndpointTests.swift` — Multi-port (4), Endpoint lifecycle (6), Disconnect panic (3) = 13
   - `PadSessionRecordTests.swift` — Record-gesture integration (6), applyRecordingOverride/
     recordingPad (4), Record gesture release (2), resetOverrides (1), recordedPads (3),
     Record countdown read-out (1) = 17
   - `PadSessionRemapTests.swift` — Remap persistence (3), Clear remap (5), Bank-switch re-arm (4),
     Stale-remap read-out (4) = 16
   - `PadSessionVolumeTests.swift` — Master volume (6) = 6
   - `PadSessionVoiceTests.swift` — VoicePool construction failure (5), VoicePool.hasOverride (1),
     Outcome reflects session override (1), Voice-buffer seam (1) = 8
3. New `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`: move the record-private fixtures
   here as internal — `FakeMic`, `FakePermission`, `GatedThrowingFakeMic`, `RecordKit`, `makeKit`,
   `longPress`, `releasePastMinimumDuration`, `armPad3PastFloor`, `suspendGatedRelease`,
   `assertLostCaptureEndsWithoutCommit`, `assertFreshGestureArmsAndCommits`. `GatedThrowingFakeMic`
   stays distinct from `AppStateTestSupport.swift`'s `GatedFakeMic` (it throws after the gate
   opens; that one returns `stopResult`) — do not merge the two. The support decls need explicit
   `@MainActor`: the old fixtures were members of a `@MainActor` class, and as free functions
   they lose that isolation (`MicCapture` is `@MainActor`, so `makeState`/`discover` calls and
   state reads fail to compile without it).
4. Split `AppStateRecordTests.swift`'s 20 sections into three themed files:
   - `AppStateRecordGestureTests.swift` — Arm + manual stop with commit, Accidental
     micro-recording discarded, Release before threshold, Background abort, Abort announcements,
     Refusal while learn mode armed, Auto-cap (7 sections)
   - `AppStateRecordCaptureTests.swift` — Capture-start failure, Nil capture result, Capture
     finalization failure reported, Non-blocking capture finalization, Invalid capture buffer,
     Real capture backend shape (6 sections)
   - `AppStateRecordStateTests.swift` — Audition on commit, Audio seam default, Permission gates,
     Restore pad sounds, Recorded-pads mirror + Recordings-section wording, Countdown read-out
     mirror, Record gesture mutes playback (7 sections)
5. Delete both original files once every method has moved out.
6. Repoint every citation: each `…(Tests/…/PadSessionTests.swift)` / `…AppStateRecordTests.swift`
   in `docs/invariants-padsession.md` (30), `docs/invariants-appstate.md` (11, including the three
   bare `(PadSessionTests.swift)` / `(AppStateRecordTests.swift)` forms),
   `docs/invariants-app-layer.md` (3), and `docs/invariants.md` (4) names the file that now holds
   the test it cites. Edits stay line-count-neutral (path swaps, no reflow) so no invariants file
   crosses the 700-line cap — invariants-appstate.md sits at ~677.
7. Update the stale comments that name the old files — five, not two (three more found by
   grep during the split): `AppStateTestSupport.swift`'s header consumer list,
   `AppStateStrikeTests.swift`'s "pinned by PadSessionTests" line,
   `AppStateAnnounceTests.swift`'s header, `GrownUpsSheetWordingTests.swift`'s header,
   and `AppStateTestSweepTests.swift`'s ArmedTestMic comment.
8. New `Tests/DrumPadAppTests/TestTreePolicyTests.swift` (mirrors `InvariantsIndexTests`; uses
   `repoRoot`/`readRepoText` from `RepoRootTestSupport.swift`):
   - `testEveryTestsFileStaysUnderTheLineCap` — every `Tests/**/*.swift` file is under 700 lines.
   - `testEveryCitedTestsFileExists` — every token in `docs/invariants*.md` matching
     `[A-Za-z0-9_+]+Tests\.swift` (covers both the full-path and bare-name citation forms)
     names a file that exists under `Tests/` (recursive search by base name); the failure
     message quotes the doc file, the line, and the missing name.

No `Sources/` changes. `Package.swift` needs no edit — both test targets are directory-based.

**Files touched.** New: `Tests/DrumPadCoreTests/PadSessionTestSupport.swift`, the seven
`PadSession*Tests.swift` files, `Tests/DrumPadAppTests/AppStateRecordTestSupport.swift`, the three
`AppStateRecord*Tests.swift` files, `Tests/DrumPadAppTests/TestTreePolicyTests.swift`.
Deleted: `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`. Edited: `docs/invariants-padsession.md`,
`docs/invariants-appstate.md`, `docs/invariants-app-layer.md`, `docs/invariants.md`,
`Tests/DrumPadAppTests/AppStateTestSupport.swift` (header comment),
`Tests/DrumPadAppTests/AppStateStrikeTests.swift` (comment),
`Tests/DrumPadAppTests/AppStateAnnounceTests.swift` (header comment),
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` (header comment),
`Tests/DrumPadAppTests/AppStateTestSweepTests.swift` (comment).

**Acceptance criteria.**

1. `swift test` passes, and the sorted inventory of `func test…` names under `Tests/` is
   identical before and after the split — captured with
   `grep -rhoE 'func test[A-Za-z0-9_]+' Tests | sort` before the move and compared after:
   no test lost, renamed, or duplicated. (Pre-split counts verified 2026-12-11: 75 in
   PadSessionTests.swift, 57 in AppStateRecordTests.swift.)
2. `TestTreePolicyTests.testEveryTestsFileStaysUnderTheLineCap` passes: no file under `Tests/`
   exceeds 700 lines — the 1723- and 1640-line violators are gone, and a deliberately bloated
   test file would fail the suite.
3. `TestTreePolicyTests.testEveryCitedTestsFileExists` passes, and no citation in
   `docs/invariants*.md` names `PadSessionTests.swift` or `AppStateRecordTests.swift` after the
   split (both files are deleted, so a stale citation fails the test, not just review).
4. Pure relocation: a reviewer diffing any moved test method against its pre-split body finds it
   identical apart from fixture-visibility changes (`private` → internal in the support files) —
   no assertion, helper, or fixture logic altered.
5. Each shared fixture is declared exactly once: `grep -rn 'func makeKit\|struct RecordKit\|class FakeMic\|func makeSession\|func autoMap' Tests` shows one declaration site each, in a support file.
6. `InvariantsIndexTests` stays green — the citation edits are line-neutral, so no
   `docs/invariants*.md` file crosses the 700-line cap.

### AppState.swift is a 1002-line single-class file — the project's largest source file, several times the app-target median (next largest: RootView.swift at 327 lines) — against the PRINCIPLES "small enough to read in one sitting" rule: the audio bring-up cluster was already extracted to the AudioBringUp seam (PLANS-DONE, done 2026-12-11) but later merges grew the file back past 1000 lines, and it still holds four responsibilities in one class body — MIDI routing/lifecycle, the record-gesture forwarding lifecycle, grown-up controls (learn mode, test sweep, remap reset, volume, haptics), and the sync() mirror — with `private` stored dependencies and helpers that force every reader to scroll past unrelated clusters (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `Sources/DrumPadApp/AppState.swift` keeps one readable core — the stored
state, `init`, `launch`, `sync()`, and the audio forwarders — while the behavior
clusters move, bodies and doc comments unchanged, into same-class extension files.
Pure reorganization: no behavior change, no call-site change, no test edit.

**Approach.** Swift extensions of the same class in sibling files; stored properties
cannot move (Swift restriction), so the main file keeps every stored property and the
extension files hold methods only.

- `Sources/DrumPadApp/AppState.swift` keeps: all stored properties (the `@Published
  private(set)` mirrors, the `private let` dependency seams — `session`, `recording`,
  `remapStore`, `volumeStore`, `hapticsStore`, `haptics`, `announcer`, `bluetooth`,
  `midiDiagnostics`, `bringUp`, `kitSoundMap`, `now`, `testSweepInterval` — and the
  `parsers`/`midiLog`/`echoGuard`/`testSweepTask` storage), `init`, the `launch`
  factory, `sync()`, and the four audio forwarders (`startEngine`, `holdAudioRetry`,
  `retryAudio`, `restartAudioIfStopped`).
- New `Sources/DrumPadApp/AppState+Routing.swift` — `feed(note:velocity:)`,
  `strike(pad:velocity:)`, `kitSound(forPad:)`, `routeStrike(_:from:)`,
  `routedOutcome(_:from:)`, `playStrike(_:)`, `tickFlashExpiry()`,
  `midiData(endpointID:endpointName:bytes:)`, `midiEndpointAppeared(id:name:)`,
  `midiEndpointDisappeared(id:)`, `noteMIDIStartFailure()`, `retryMIDILink()`,
  `clearMIDIActivity()`.
- New `Sources/DrumPadApp/AppState+Recording.swift` — `recordPress(pad:)`,
  `recordRelease()`, `tickRecordGesture()`, `abortRecordGesture()`,
  `refreshCountdownMirror()`, `requestMicPermission(completion:)`,
  `restorePadSounds()`.
- New `Sources/DrumPadApp/AppState+GrownUps.swift` — `startLearning(pad:)`,
  `stopLearning()`, `runTestSweep()`, `toggleTestSweep()`, `stopTestSweep()`,
  `clearRemap()`, `setMasterVolume(_:)`, `setHapticsEnabled(_:)`.
- Access relaxation is the only visibility change, and only where a member's caller
  lands in a different file: the stored dependencies and `parsers`/`midiLog`/
  `echoGuard`/`testSweepTask` go `private` → internal, `sync()` goes private →
  internal (every cluster calls it), and the five `@Published private(set)` mirrors
  whose setters are written from moved methods (`midiStartFailed`,
  `recordingSecondsRemaining`, `learningPad`, `isTestSweeping`, `hapticsEnabled`)
  drop `private(set)` — `private(set)` is same-file-only in Swift, so a cross-file
  extension could not write them (implemented 2026-12-11; the build required it).
  Helpers that move together with their callers
  (`routeStrike`, `routedOutcome`, `playStrike`, `refreshCountdownMirror`) stay
  `private` — file-local to their new extension file. No `public` symbol appears;
  every moved signature stays byte-identical.
- New `Tests/DrumPadAppTests/SourceSizePolicyTests.swift` — walks
  `Sources/DrumPadCore/` and `Sources/DrumPadApp/` (directory-walk precedent:
  `ShippingManifestTests`; root via `repoRoot` from `RepoRootTestSupport.swift`,
  file reads via `readRepoText`) and fails if any `.swift` file exceeds 700 lines,
  naming the file and its count — the same bound `InvariantsIndexTests` pins on the
  invariants corpus. A size regression (any future cluster bolted back onto the
  coordinator) fails the suite instead of re-growing a 1000-line file.
- No `project.pbxproj` edit is needed — `Sources/DrumPadApp` is a
  `PBXFileSystemSynchronizedRootGroup` (verified for `MicPermission.swift` and
  `AudioBringUp.swift` in prior extractions).
- Docs: a pure move changes no guarantee, so no invariants file needs an edit — but
  grep `docs/invariants*.md` for each moved symbol name and, where a bullet names a
  symbol's owning file, update the file name to the extension file that now holds it.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — shrinks to the core above
- `Sources/DrumPadApp/AppState+Routing.swift`, `AppState+Recording.swift`,
  `AppState+GrownUps.swift` — new
- `Tests/DrumPadAppTests/SourceSizePolicyTests.swift` — new
- `docs/invariants*.md` — file-name updates only if a bullet names a moved symbol's file
- Tests: the existing suite must pass with zero test-file edits (criterion 2)

**Acceptance criteria.**

1. `swift build` and `swift test` pass with zero edits to any existing test file:
   the suite drives `feed`/`strike`/`recordPress`/`toggleTestSweep`/`clearRemap`/
   `setMasterVolume` and the `@Published` mirrors exactly as today — signatures and
   bodies are unchanged, only their files move.
2. Each moved method body exists in exactly one file: grep `Sources/` for
   `runTestSweep`, `routeStrike`, `abortRecordGesture`, `midiData`, `sync()` finds
   the definition once (in its extension file / the main file) plus call sites;
   `AppState.swift` contains no `// MARK: - Test sweep`, `// MARK: - Record gesture
   lifecycle`, or `// MARK: - Learn mode` section afterwards.
3. The size pin is real: `SourceSizePolicyTests` passes on the split tree, and fails
   with the file named when any `Sources/` file exceeds 700 lines — the implementer
   proves it by temporarily adding a 701-line file (or lowering the bound to a count
   an existing file exceeds), observing the named failure, then restoring.
4. AppState.swift is under 600 lines after the move (measured 1002 before), and no
   file under `Sources/` exceeds 700 lines.
5. Plausible-bug guard: an extension file that duplicates a moved method instead of
   moving it (or a missed `private` → internal relaxation that compiles only because
   a second copy exists) would break criterion 2's grep and criterion 1's suite —
   the implementer confirms the grep finds one definition per symbol.

### The checked-in app-icon and launch-screen assets are pinned only by prose: nothing fails `swift test` when they drift from the `Tools/` generators' output — `AssetGeneratorMirrorTests` pins the scripts' mirrored *constants* (`padCount`/`saturation`/`brightness`/hue-formula line) against `KitPalette`, but any rendering-code change (margins, gutter, corner radius, background color, the icon `entries` list, launch-screen layout) leaves those constants untouched, the mirror test green, and the committed `DrumPad/Assets.xcassets` PNGs stale until a human remembers the docs/ios-app.md "Regenerate … after any KitPalette change" prose (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Make the committed assets a checked contract: `swift test` fails when any file under
`DrumPad/Assets.xcassets/AppIcon.appiconset/` or `LaunchScreen.imageset/` differs from what the
generators produce today.

**Approach.**

1. New test file `Tests/DrumPadAppTests/AssetFreshnessTests.swift`:
   - For each of `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift`: copy the script
     into a fresh subdirectory of a unique temp dir (`NSTemporaryDirectory()` + UUID), then run
     `/usr/bin/env swift <copied-script-path>` through `Foundation.Process`, redirecting
     stdout/stderr to files rather than Pipes (the deadlock-avoidance pattern already used by
     `Tests/DrumPadCoreTests/GridSessionStateTrapProbe.swift`), and assert termination status 0.
     The scripts anchor their output directory to their own `#filePath`, so the copied script
     writes under the temp dir and never touches the repo (verified 2026-12-11: running a temp
     copy produces output byte-identical to the committed files, and two runs are identical).
   - For every file each script wrote — the nine `Icon-*.png` plus `Contents.json` in
     `AppIcon.appiconset`, and `LaunchScreen.png` plus `Contents.json` in
     `LaunchScreen.imageset` — compare against the checked-in file at the same repo-relative path
     (repo root located by walking up from `#filePath`, the same shape as
     `Tests/DrumPadAppTests/RepoRootTestSupport.swift`'s `repoRoot`). `Contents.json` compares
     byte-for-byte. PNGs compare by decoded pixels: load both through `CGImageSource`, assert
     equal pixel dimensions, draw each into an identical-size RGBA8 `CGContext`, and compare the
     buffers — robust to PNG-encoder metadata drift across macOS versions while still catching any
     rendering drift.
   - On mismatch, the failure names the drifted file and the fix: re-run
     `swift Tools/make_app_icon.swift` (or `swift Tools/make_launch_screen.swift`) and commit the
     regenerated files.
2. `docs/invariants.md`: extend the asset-generator bullet in the "KitAssignment + KitPalette"
   section to name `AssetFreshnessTests` as pinning the checked-in assets against generator output
   (if the per-subsystem invariants split has landed by implementation time, edit whichever file
   now holds that section).

**Files touched.** `Tests/DrumPadAppTests/AssetFreshnessTests.swift` (new),
`docs/invariants.md` (one bullet). No `Sources/` changes.

**Acceptance criteria.**

1. On the merged tree `swift test` passes with the new test: both generators exit 0 from their
   temp copies, and every generated file matches its checked-in counterpart (pixel-equal PNGs,
   byte-equal `Contents.json`).
2. The test demonstrably fails on drift: temporarily change one rendering constant in
   `Tools/make_app_icon.swift` (e.g. the `margin` in `drawMaster`), run `swift test`, observe
   `AssetFreshnessTests` fail naming the icon files, then restore the script — the failure text
   must name the regeneration command.
3. The test never writes to the repo: after a full `swift test` run, `git status` is clean.
4. Plausible-bug guard: a helper that compared only pixel dimensions, or that compared a generated
   file against itself, would pass on a stale asset of the same size — criterion 2's constant edit
   exists to prove the comparison is real; the implementer confirms the edited-constant run actually
   flips the test red before restoring.

### docs/invariants.md is one 2074-line / 139 KB file against the project's own "small enough to read in one sitting" principle: split its three oversized section clusters into per-subsystem files behind an index, and pin the split with a test (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** PRINCIPLES.md: "Keep each file focused on one responsibility, and small enough to read
in one sitting." `docs/invariants.md` is the repo's largest file by far (2074 lines, 139 KB) and
every role is told to "read the matching section before changing that code" — today that means
diving into a 671-line AppState section inside a 139 KB file. Split the three oversized section
clusters into their own files so each invariants file is one-sitting sized, with
`docs/invariants.md` becoming a short index plus the sections that already fit. No guarantee,
test pin, or wording changes — this is a pure relocation plus an index plus a drift test.

**Approach.** Move these sections verbatim (title lines and all; content untouched) out of
`docs/invariants.md`:

1. `## AppState (app-target state bridge)` (~671 lines) → new `docs/invariants-appstate.md`.
2. The four PadSession sections — `## PadSession (event-routing core)`,
   `## PadSession record integration`, `## PadSession endpoint lifecycle`,
   `## PadSession remap persistence` (~355 lines together, one subsystem) → new
   `docs/invariants-padsession.md`.
3. `## RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch (Sources/DrumPadApp/…)` (~440
   lines) → new `docs/invariants-app-layer.md`.

Anchor on the section titles above, not line numbers. Each new file gets a one-line header comment
naming the subsystem and pointing back to the index. `docs/invariants.md` keeps its existing
preamble (updated to say the file is an index and lists where each section lives), gains an
`## Index` section listing **every** `##` section title across all `docs/invariants*.md` files —
moved ones as relative links (`[title](invariants-appstate.md)`), the rest as plain titles that
stay below — and keeps every remaining section inline unchanged, including the `## Coverage index`
section. No other section moves: everything else is ≤ ~200 lines. Source and test comments that
say "docs/invariants.md's <section>" are left as they are — the index keeps every title
navigable; nothing reads the file mechanically (the only references in `Tests/` and
`Sources/DrumPadApp/MIDILink.swift` are comments, verified by grep).

New test `Tests/DrumPadAppTests/InvariantsIndexTests.swift`, following the existing repo-text pin
precedent (`ShippingManifestTests.swift`, `CIWorkflowTests.swift`, via `repoRoot` /
`readRepoText` in `RepoRootTestSupport.swift`, plus `FileManager` to enumerate `docs/`):

- every file matching `docs/invariants*.md` is listed in the `## Index` section, and every
  `invariants-*.md` link target in the index exists on disk;
- each `## ` section title appears in exactly one invariants file across the whole set (no
  duplicated or orphaned sections), and every such title is listed in the index;
- every `docs/invariants*.md` file is under 700 lines (the moved AppState cluster lands ~675,
  the remainder of the index file ~650 — the cap leaves room for growth but fails drift).

**Files touched.**

- `docs/invariants.md` — edit: preamble, new `## Index`, remove the three moved clusters.
- `docs/invariants-appstate.md`, `docs/invariants-padsession.md`, `docs/invariants-app-layer.md`
  — new: the moved sections verbatim.
- `Tests/DrumPadAppTests/InvariantsIndexTests.swift` — new: the pins above.
- Nothing else: no Swift source or existing test changes.

**Acceptance criteria.**

1. Given the merged tree, every `docs/invariants*.md` file is under 700 lines (before: the single
   `docs/invariants.md` was 2074).
2. Every guarantee sentence and test-name pin from the three moved sections is present verbatim in
   the new files — e.g. `grep -r 'testManualBindingsBlockBankSwitchRemap' docs/invariants*.md`
   finds it in `docs/invariants-appstate.md`, and no `## ` title from the pre-split file is lost:
   the set of section titles across `docs/invariants*.md` equals the pre-split set (the new test
   pins this going forward).
3. `swift test` passes with the new test in place, and the test demonstrably fails on drift: an
   index entry naming a missing file, an unlisted invariants file, a section title present in two
   files, or a file grown past 700 lines each fails `InvariantsIndexTests` (plausible bug this
   catches: a typo'd link target in the index silently orphaning a subsystem's guarantees).
4. `git diff --stat` for the change touches only `docs/invariants*.md` and the one new test file —
   no Swift source under `Sources/` changes, so no behavior and no existing pin moves.

### Recorded session pads look identical to kit pads on the grid: every other pad state is visible on the main screen — learn mode arms an accent border, recording turns the pad solid red with its countdown, the test sweep flashes each pad, and mapping/connection read out in the status area — but a pad holding a session recording differs only inside the ⚙️ sheet ("Recorded this session" row) and in VoiceOver's label ("Pad N, recorded", `RootViewWording.padAccessibilityLabel(pad:recorded:)`): a sighted grown-up cannot see at a glance which pads still hold today's recordings on the product's whole surface, the 4×4 grid (grep of `RootView.swift` finds no recorded-state visual cue beyond the accessibility label, and docs/invariants.md pins "colors never change when a pad is recorded" with no additive marker) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A pad holding a session recording carries a small always-visible corner marker on the main-screen grid, so a grown-up can see which pads sound replaced until relaunch restores the kit defaults.

**Approach.** In `Sources/DrumPadApp/RootView.swift`'s pad cell (the `ForEach(PadLayout.readingOrder(), id: \.self)` block), add one trailing-top overlay rendered only when `appState.recordedPads.contains(index)`: a small filled circle (10×10 pt, `Color.white` fill with a 1 pt `Color.black.opacity(0.35)` stroke so it reads on light kit hues), inset 6 pt from the corner via `.overlay(alignment: .topTrailing)` with `.padding(6)`. The corner placement cannot collide with the centered number overlay, the centered recording countdown, or the edge-hugging learn border, so the three existing overlays stay as they are; the marker is static (no animation attached), so Reduce Motion needs no branch. The pad's fill stays `padFillColor(index)` — the invariants guarantee "colors never change when a pad is recorded" keeps holding, the marker is purely additive. `recordedPads` already mirrors `PadSession.recordedPads()` live through `sync()` and is pinned by `AppStateRecordTests` (commits refresh it to `[3]`, "Restore pad sounds" clears it to `[]`), so no `AppState` change ships; the VoiceOver label and the sheet's recorded-pads row are untouched.

**Files touched.**
- `Sources/DrumPadApp/RootView.swift` — one conditional corner overlay on the pad cell.
- `docs/invariants.md` — extend the palette bullet that pins "colors never change when a pad is recorded" with the additive corner-marker guarantee, and the RootView + GrownUpsSheet section's main-screen read-out bullet.

**Acceptance criteria.**
1. Verifiable by reading `RootView` (no host-side SwiftUI tests exist): a pad whose index is in `appState.recordedPads` renders the white corner circle with its dark stroke; a pad not in it renders nothing; the marker overlays the unchanged `padFillColor` fill and does not touch the number overlay, the recording countdown, the learn border, the flash fill, or any gesture.
2. Given a committed recording and then "Restore pad sounds", the marker appears on commit and disappears on restore — the `recordedPads` mirror behind it is already pinned by `AppStateRecordTests`; `swift test` must still pass with no new AppState test.
3. The marker carries no animation, so Reduce Motion behavior is unchanged.
4. `swift build` and `swift test` pass, and `docs/invariants.md` states the marker guarantee beside the unchanged-colors sentence.

### The privacy manifest's required-reason promise is docs-only: nothing fails `swift test` when a source file starts using an API Apple requires declared in `DrumPad/PrivacyInfo.xcprivacy` — `docs/ios-app.md` says "Any new required-reason API (e.g. file timestamps) must be added here before submission", and `ShippingManifestTests` pins the manifest's own contents (empty tracking/collected arrays, the two declared categories with reasons), but no test ever reads `Sources/` for required-reason API usage — so a future `.contentModificationDateKey` or disk-space call ships green and surfaces at App Store review, the exact failure mode the manifest pin was built to prevent one level over (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### A child's strike fights the diagnostic: an in-flight "Test all pads" sweep keeps sounding and flashing after the grid is actually being played — the sweep's Task is cancelled by `toggleTestSweep`/`stopTestSweep`, sheet dismissal, backgrounding (`DrumPadApp`'s phase check), and the record press (`AppState.recordPress` calls `stopTestSweep()` before pressing), but a hardware strike (`AppState.feed(note:velocity:)` → `routeStrike`) and an on-screen tap (`AppState.strike(pad:velocity:)`) never touch `testSweepTask` — so while the grown-up's diagnostic cycles all 16 pads, a child's strike plays its own sound yet the sweep keeps firing kit sounds and flashing pads the child never struck, competing with the brief's whole product (strike → sound → matching flash); the two merged "ends an in-flight sweep" plans (record press, backgrounding) established the pattern and strike is the one play path still missing it (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### Correct the stale all-release-stream "Known gap" note in docs/invariants.md and pin the real behavior with a store-level test (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role


**Goal.** The PadSession section of `docs/invariants.md` (the bullet pinned by
`testZeroConfigFlow`, `testReleaseOnlyStreamDoesNotCompleteMapping`,
`storeIgnoresReleasesTowardQualificationCount`, and `collectorIgnoresVelocityZeroReleases`)
ends with: "Known gap: an all-release stream never creates the endpoint's collector at
all, so the collector-level guard cannot bind it; the mapper's own velocity-0 guard
(`testReleaseEventsDoNotCountTowardAutoMap`) is the backstop." That sentence misdescribes
the shipped code. `EndpointNoteStore.observe(_:from:)`
(Sources/DrumPadCore/DiscoveryState.swift) creates and appends a `NoteCollector` for an
endpoint id on its first event regardless of velocity — the collector then ignores the
release inside `NoteCollector.observe` — so an all-release stream DOES create an empty
collector, and the collector-level velocity-0 guard does bind it. The gap note predates
the current store behavior and would send a future reader (or role) looking for a
protection that already exists, or "fixing" behavior that is already correct.

**Approach.**

1. `docs/invariants.md`, PadSession section: replace the "Known gap" sentence with an
   accurate statement of the shipped behavior: an all-release stream creates an empty
   collector for the endpoint (`EndpointNoteStore.observe` creates the collector on the
   first event of any kind), the collector's velocity-0 guard keeps its note set empty,
   so the stream can never complete the auto-map or cross `PortSelector`'s 16-distinct-note
   qualification; the mapper's velocity-0 guard remains a second line of defense.
   Keep the existing pin list and add the new test's name to it.
2. `Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`: add one test
   (e.g. `releaseOnlyStreamCreatesEmptyCollectorThatNeverQualifies`) that observes 16
   distinct velocity-0 events from one endpoint and pins: the store holds exactly one
   collector (`collectorCount == 1`), that collector's `connection().notes` is empty,
   and `PortSelector.select(from: store.connections())` yields no qualifying connection
   (merged fallback over the single empty connection — `select` returns all connections
   when none qualifies, so the selection holds the empty-note connection and it can
   never route a strike). Derive expectations from the contract (empty note set ⇒ no
   qualification), not from running the code.

**Files touched.** `docs/invariants.md`, `Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`.

**Acceptance criteria.**

1. `docs/invariants.md` no longer claims an all-release stream fails to create a
collector; the corrected bullet states the collector is created empty and the
collector-level guard binds it, and names the new test among its pins.
2. The new test passes: after 16 distinct velocity-0 events from one endpoint,
   `collectorCount == 1`, the connection's notes are empty, and no endpoint qualifies
   under `PortSelector.select`.
3. A plausible bug the test would catch: if `EndpointNoteStore.observe` were changed to
   skip collector creation for velocity-0 events, `collectorCount == 1` fails;
   if the collector's velocity guard were removed, the notes would be non-empty and
   qualification would flip — both fail the test.
4. `swift build` succeeds and the full test suite passes; no production code changes.

### Sync the brief docs' permission line to the shipped two-key permission surface (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The shipped app declares two usage-description keys — `NSMicrophoneUsageDescription`
and `NSBluetoothAlwaysUsageDescription` (merged 2026-12-11, BUGS-FIXED.md; pinned by
`ShippingManifestTests.testPermissionUsageDescriptionKeysPinned`) — but two checked-in brief
docs still describe the permission surface as mic-only:

- `BRIEF.md`, Constraints bullet: "Microphone is the only permission."
- `PLAN.md` §12 acceptance criterion 6: "the only permission is Microphone."

The user answered the recorded question (QUESTIONS.md, "Answered 2026-12-11"): Option 1 —
amend the brief to "Microphone and Bluetooth are the only permissions". This plan lands that
wording in the two role-owned files.

**Approach.** Two one-line doc edits; no code, tests, plists, or project changes:

1. `BRIEF.md` Constraints privacy bullet: replace "Microphone is the only permission" with
   "Microphone and Bluetooth are the only permissions" (the exact wording the recorded
   recommendation proposed and the user accepted).
2. `PLAN.md` §12 criterion 6: "the only permission is Microphone" → "the only permissions are
   Microphone and Bluetooth", keeping "Data Not Collected" — BLE MIDI is local discovery, so
   the privacy label is unaffected (as the question's context recorded).

Explicitly out of scope: the README.md brief block (between the `tumwater:prompt` markers) is
a user-side edit — the user holds it; do not touch it. `docs/ios-app.md` already describes both
usage strings accurately. `docs/invariants.md` already records the approved widening. Do not
re-ask the question in QUESTIONS.md.

**Files touched.** `BRIEF.md`, `PLAN.md`.

**Acceptance criteria.**

1. `BRIEF.md` states Microphone and Bluetooth are the only permissions, and no sentence in
   `BRIEF.md` or `PLAN.md` claims Microphone is the only permission (grep for "only permission"
   outside README.md's brief block, QUESTIONS.md history, and the `docs/invariants.md` widening
   note returns nothing stale).
2. `PLAN.md` §12 criterion 6 still reads "Data Not Collected" and names both permissions; the
   two names match the `*UsageDescription` keys `DrumPad/Info.plist` declares and
   `testPermissionUsageDescriptionKeysPinned` pins.
3. README.md, docs/, Sources/, Tests/, and both plists are unchanged; `swift build` succeeds
   and the test suite passes unchanged (no test pins the brief wording — verified by grep).
4. The QUESTIONS.md entry stays in ## Answered with the user's decision; no new question is
   filed.

Note for the reviewer: this is an md-only content edit. The parked BUGS.md ## Open entry (merge
gate false-failing md-only settlements) concerns BUGS.md entry moves; if the gate flags this
change, that is the known harness-side issue, not a defect in the edit.

### A failed recording is silent to VoiceOver: all three capture-failure paths in `RecordingGesture.handle` (a thrown `mic.start()`, a thrown `mic.stop()`, and the pool rejecting the captured buffer) end on `onCaptureFailure()`, which only raises `AppState.lastCaptureFailed` — a read-only grown-ups-sheet row VoiceOver reads only when focus sits there — while the record gesture's arm ("Recording Pad N"), commit ("Pad N sound replaced"), and abort ("Recording Pad N stopped — not saved") outcomes all announce through the seam; a blind grown-up who armed a recording via the pad's named "Record" accessibility action and whose capture failed hears the arm and then nothing about the outcome (grep of the `onCaptureFailure` closure in `AppState.swift` finds no `announcer.announce`) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Announce a failed recording capture exactly once per real failure through the existing `AccessibilityAnnouncer` seam — naming the failed pad, 1-based — so a VoiceOver user hears the gesture's outcome, not just its arm. The `lastCaptureFailed` flag and the sheet's failed-recording row stay exactly as they are.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add to `AccessibilityAnnouncement` — `static func recordingFailed(pad: Int) -> String { "Recording Pad \(pad + 1) failed — that pad still plays its original sound" }`. 1-based pad naming, matching the seam's convention (`learnArmed`, `recordAborted`). Update the file's header comment to include the capture-failure outcome in the enumerated transitions.

2. `Sources/DrumPadApp/RecordingGesture.swift`: change `onCaptureFailure` from `() -> Void` to `(Int) -> Void` — the failed pad. All three call sites in `handle(_:)` already have the pad in scope: the `catch` of `.recordingStarted(let pad)` (thrown `mic.start()`), the `catch` around `mic.stop()` inside `.stopped(let pad, ...)`, and the `commitRejected` branch of `.stopped` — pass that `pad` at each. Update the property's doc comment (it describes the zero-argument callback) and `handle`'s doc comment. The `.stopped(reason: .tooShort)` path keeps calling nothing: an intended micro-recording discard is not a failure (the existing comment pins that contract).

3. `Sources/DrumPadApp/AppState.swift`, the `recording.onCaptureFailure` closure: `{ pad in self?.lastCaptureFailed = true; self?.announcer.announce(AccessibilityAnnouncement.recordingFailed(pad: pad)) }`. Flag semantics unchanged: raised on failure, cleared only by a new non-nil pad republish or a successful commit. The announcement rides the existing callback and inherits its ordering relative to pad republish — a newer gesture armed during the finalization await still hears its own arm, then the older gesture's failure naming the older pad. Each failure event announces once: the callback fires exactly once per failure (start-throw, stop-throw, and pool-rejection each call it once).

4. Tests (`Tests/DrumPadAppTests/AppStateRecordTests.swift` — `makeKit(announcer:)` already accepts an announcer and `RecordingAnnouncer` lives in `AppStateTestSupport.swift`, the pattern `testRecordArmAndCommitAnnouncePads` uses): extend the three existing failure tests — `testCaptureStartFailureEndsGestureWithoutCommit` (`kit.mic.startError = MicCaptureError.unavailable`), `testOversizedCaptureBufferEndsGestureWithoutCommit`, `testNonFiniteCaptureBufferEndsGestureWithoutCommit` — to install a `RecordingAnnouncer` and assert the last announcement is `recordingFailed` with the 1-based name (arm on pad index 3 → "Recording Pad 4 failed — that pad still plays its original sound"). Extend `testTooShortReleaseDiscardsCaptureWithoutCommit` to assert the announcement list is exactly `[AccessibilityAnnouncement.recordingArmed(pad: 3)]` — the discard stays silent. Pin the formatter's endpoints (0 → "Pad 1", 15 → "Pad 16").

**Plausible-bug guard.** The realistic failure is a 0-based pad name: announcing "Pad 3" for pad index 3 while the grid overlay shows 4 — the arm-then-fail assertion fails on it. A second: announcing on the too-short discard path (speech on every accidental release) — the extended `testTooShortReleaseDiscardsCaptureWithoutCommit` fails on it.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/RecordingGesture.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a capture that fails to start (thrown `mic.start()`), arming a record on pad index 3 and ending the gesture yields `recordingArmed(pad: 3)` then `recordingFailed(pad: 3)` ("Recording Pad 4 failed — that pad still plays its original sound") and `lastCaptureFailed` true; a formatter that used 0-based names fails this.
2. Given a capture whose `mic.stop()` throws or whose buffer the pool rejects (over-length or non-finite), the same two-announcement sequence lands, the pad keeps its kit voice (`voiceIsOverride` false), and the audio seam is never asked to swap.
3. Given a too-short release (intended micro-recording discard), only the arm announcement lands — the discard stays silent and `lastCaptureFailed` stays false.
4. The grown-ups sheet's failed-recording row is unchanged: `captureFailedRow(captureFailed:)` still returns the pinned wording, and the flag is still cleared only by a new arm or a successful commit.
5. `docs/invariants.md`'s VoiceOver announcement seam bullet ("the ten grown-up state transitions…") counts the capture-failure announcement among the announced transitions, updated in the same commit.
6. `swift build` and the test suite pass.

### Test sweep plays silent: the "Test all pads" diagnostic has no visual feedback — `AppState.runTestSweep()` calls `audio.play(pad:gain:)` for each pad but never flashes the grid, so a grown-up testing a remap or diagnosing a dead pad hears each sound but cannot see which pad triggered it (the pad numbers are visible on the grid, but without a flash there is no confirmation that the sound came from the expected pad; grep of `runTestSweep` finds no `session.flash` or `grid.flash` call) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Add visual feedback (pad flash) to the "Test all pads" sweep so a grown-up can see which pad is being tested, not just hear it. This helps diagnose issues (pad flashes but no sound = audio problem) and confirms remaps work correctly.

**Approach.**

1. `Sources/DrumPadCore/PadSession.swift`: add a public method `flash(pad: Int)` that validates the pad index (via `PadLayout.isValid`) and calls `grid.flash(pad: pad, at: now())`. This exposes the flash mechanism without going through the full `strike` pipeline (which also plays sound and does other checks). The method silently ignores invalid pad indices (no crash, no throw).

2. `Sources/DrumPadApp/AppState.swift`, `runTestSweep()`: after `audio.play(pad: pad, gain: masterVolume)`, call `session.flash(pad: pad)` to flash the pad as its sound plays. The flash duration (0.2s, from `GridSessionState.defaultFlashDurationSeconds`) is shorter than the sweep interval (0.28s default), so flashes won't overlap. Update the doc comment to mention the visual feedback.

3. Tests in `Tests/DrumPadCoreTests/PadSessionTests.swift`: pin that `flash(pad:)` marks the pad as flashing (via `isFlashing(pad:)`), that the flash expires after `defaultFlashDurationSeconds` (via `advance(now:)`), and that an invalid pad index (e.g., -1 or 16) is silently ignored (no crash, `isFlashing` stays false).

4. Tests in `Tests/DrumPadAppTests/AppStateTestSweepTests.swift`: extend the existing sweep tests to verify that each pad flashes as the sweep plays it. The existing `testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume` can be extended to check `state.flashingPads` after each pad plays (or use a clock to verify the flash timing).

5. `docs/invariants.md`: update the test sweep description to mention that each pad flashes as its sound plays, providing visual feedback alongside the audio.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`, `Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. When the test sweep runs, each pad flashes as its sound plays — `state.flashingPads` contains the current pad immediately after `audio.play` is called for it.
2. The flash completes before the next pad plays (flash duration 0.2s < sweep interval 0.28s default) — no overlapping flashes under normal settings.
3. The sweep still announces start and end via VoiceOver (`testSweepStarted`, `testSweepEnded`) — announcements unchanged.
4. The sweep can still be cancelled mid-sweep — `Task.isCancelled` check unchanged, flash call is before the sleep so cancellation lands between pads.
5. `PadSession.flash(pad:)` silently ignores invalid pad indices (e.g., -1, 16) — no crash, no throw, `isFlashing` stays false for those indices.
6. Existing sweep tests still pass with the added flash calls.
7. `swift build` and the full test suite pass.

### A record abort discards the in-flight capture with no word to VoiceOver: the three abort paths (scene backgrounding via `DrumPadApp`'s phase check, an audio-interruption Began hook, and the merged disconnect-abort in `AppState.midiEndpointDisappeared`) all end on `AppState.abortRecordGesture()`, which discards the armed capture without committing — while the announcement seam speaks the record gesture's arm (`recordingArmed`: "Recording Pad N") and commit (`recordingCommitted`: "Pad N sound replaced") but never the abort (grep of the abort paths in `AppState.swift` finds no `announcer.announce`) — so a blind grown-up who armed a recording and whose SMC-PAD link then drops hears only "Controller disconnected" and never learns whether the recording was kept, the feedback half the disconnect-abort plan (PLANS-DONE, done 2026-12-11) deliberately left out (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Announce a record-gesture abort exactly once when a real armed capture is discarded — through the existing `AccessibilityAnnouncer` seam, same shape as the record arm/commit announcements — and stay silent on idle aborts, pending-candidate aborts, and too-short discards.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `static func recordAborted(pad: Int) -> String { "Recording Pad \(pad + 1) stopped — not saved" }` — 1-based pad naming matching `recordingArmed` and `RootView.padAccessibilityLabel`.
2. `Sources/DrumPadApp/AppState.swift`, `abortRecordGesture()`: capture `let abortedPad = recordingPad` BEFORE `await recording.abort()`, and after `refreshCountdownMirror()` announce `AccessibilityAnnouncement.recordAborted(pad: abortedPad)` when `abortedPad` is non-nil. The `recordingPad` mirror is non-nil only while the capture is armed — a pending long-press below the 0.6 s threshold keeps it nil (pinned by `testAbortClearsPendingCandidateWithoutPoisoningTheSession`) and idle keeps it nil (pinned by `testAbortOnIdleSessionIsANoOp`) — so those paths stay silent with no extra guard. All three callers inherit the announcement from the single hook; on a background abort the announcement fires while the app leaves the foreground and is typically not spoken — harmless, and it keeps one hook instead of caller-side duplication. Extend `abortRecordGesture()`'s doc comment to say the abort now announces the discarded pad. The too-short discard (`.stopped(reason: .tooShort)` on the release path) is untouched and stays silent — it is an intended discard, not an abort.
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`, on the existing `RecordKit`/`makeKit(announcer:)`/`longPress`/`FakeMic` harness (`RecordingAnnouncer` lives in `AppStateTestSupport.swift`; the existing abort tests keep the `SilentAnnouncer` default, so no existing expectation changes): with `RecordingAnnouncer` installed — (a) `longPress` then `abortRecordGesture()` yields exactly `[recordingArmed(pad: 3), recordAborted(pad: 3)]` and `recordingPad` nil; (b) a pending candidate (press + tick at 0.3 s, `recordingPad` nil) then abort announces nothing beyond what already fired; (c) an idle abort announces nothing; (d) the disconnect path — arm via `longPress`, then `midiEndpointDisappeared(id:)` with no endpoint remaining — produces `controllerDisconnected` and `recordAborted(pad: 3)` exactly once each (do not pin their relative order: the abort runs as a task while `sync()`'s connection-flip announcement is synchronous), and a disconnect with no gesture armed produces only `controllerDisconnected`.
4. `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`: extend `testAnnouncementWording` with `recordAborted(pad: 0)` pinned to exactly "Recording Pad 1 stopped — not saved".
5. `docs/invariants.md`: append a record-abort clause to the "VoiceOver announcement seam" bullet — the abort announces `recordAborted` once per real armed discard, silent on idle and pending-candidate aborts and on too-short discards. The in-flight learn-bind entry edits the SAME bullet — append the clause, do not rewrite the bullet. In the RecordingGesture/AppState abort area (the "A record gesture never outlives the foreground" guarantee from the disconnect-abort plan), note that the abort now announces the discarded pad.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a `RecordingAnnouncer` installed, arming a record on pad 3 and calling `abortRecordGesture()` yields exactly two announcements — `recordingArmed(pad: 3)` then `recordAborted(pad: 3)` ("Recording Pad 4 stopped — not saved") — and `recordingPad` is nil afterwards; a formatter that used 0-based pad names, or an announce placed before the discard completes, fails this.
2. An idle abort and a pending-candidate abort (below the 0.6 s threshold) announce nothing — the announce fires only when `recordingPad` was non-nil before the abort.
3. The disconnect path with an armed gesture announces `controllerDisconnected` and `recordAborted(pad: 3)` exactly once each; a disconnect with no gesture armed announces only `controllerDisconnected` — no `recordAborted`.
4. The record arm/commit announcements and the existing abort-behavior pins (`mic.stopCalls` counts, empty `replaceCalls`/`calls`, cleared countdown) are unchanged, and `swift build` and the suite pass.
5. `docs/invariants.md`'s announcement-seam bullet names the record-abort transition and its silence rules.

### Remap learn lands silently: when a hardware note binds to a pad, the strike is consumed — `AppState.routedOutcome` returns a nil outcome (no playback, no flash) and `learningPad` goes nil with no `announcer` call — while the announcement seam speaks the learn arm ("Remap learn armed for Pad N") and stop but never the bind itself, so a blind grown-up who armed "Start remap" and struck the SMC-PAD gets no audible confirmation the note landed (the sheet's bindings list is read only when VoiceOver focus sits there; grep of AppState.swift's `announcer.announce` call sites finds none on the learn-bind path) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Announce a successful learn-mode bind through the established `AccessibilityAnnouncer` seam — once per real bind, silent on echo copies, velocity-0 releases, and failed binds — the same shape as the merged connection-flip and mapping announcements.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `AccessibilityAnnouncement.learnBound(pad:)` — `static func learnBound(pad: Int) -> String { "Pad \(pad + 1) remapped" }` — 1-based pad naming matching `RootView.padAccessibilityLabel` and the sibling learn constants.
2. `Sources/DrumPadApp/AppState.swift`, `routedOutcome(_:from:)`: inside the `do` block, after `learningPad = nil` (so only when both `session.remap` and `remapStore.save` succeeded), call `announcer.announce(AccessibilityAnnouncement.learnBound(pad: pad))`. Placement keeps the `catch` path (bind refused: stays armed, plays nothing) and the pre-remap guards (velocity-0 release, invalid note) silent, and `routeStrike`'s dual-transport echo guard runs before `routedOutcome`, so an echo copy never announces. Update `routeStrike`'s doc comment ("consumes the strike — nil outcome, no playback, no flash") to say the bind now announces.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift` using the file's existing `RecordingAnnouncer`/`makeState` harness (its current tests arm/stop only — no existing expectation changes): arm pad 3, `feed(note:velocity:)` a valid note-on → announcements are `[learnArmed(pad: 3), learnBound(pad: 3)]` and `learningPad` is nil; a velocity-0 note-on while armed announces nothing; a second `stopLearning` after the bind (already disarmed) announces nothing; an echo case following `AppStateEchoGuardTests`' dual-endpoint pattern — two copies of the same note-on from different endpoints within `dualTransportEchoWindowSeconds` — yields exactly one `learnBound`; the file's wording test pins `learnBound(pad: 0)` to exactly "Pad 1 remapped".
4. `docs/invariants.md`: extend the "VoiceOver announcement seam" bullet with the learn-bind transition and its silence rules (echo copies, releases, and refused binds announce nothing). The in-flight mapping-complete sibling entry edits the same bullet — append the new clause, do not rewrite the bullet.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a recording announcer installed (the connection flip pre-spent via `midiEndpointAppeared`, per L14), arming remap learn on pad 3 and feeding one valid note-on yields `learnArmed(pad: 3)` then `learnBound(pad: 3)` after the connection announcement, and `learningPad` is nil afterwards; a formatter that used 0-based pad names fails this.
2. A velocity-0 note-on while learn is armed, and any bind that hits the `catch` path, announce nothing — the announce-then-nothing split is by placement inside the `do` block after `learningPad = nil`.
3. An echo copy of the bound note (second endpoint within the echo window) produces no second `learnBound` — exactly one announcement per real bind.
4. The learn arm/stop, sweep, reset, restore, and connection announcements are unchanged, and `swift build` and the suite pass.
5. `docs/invariants.md`'s announcement-seam bullet names the learn-bind transition and its silence rules.

### A refused MIDI start leaves the main screen silent about why no controller can connect: `MIDILink.onStartFailure` raises `AppState.midiStartFailed` (docs/invariants.md: the flag is raised on a refused CoreMIDI client/input-port start and cleared only by a successful `retryMIDILink()` on foreground return), and the grown-ups sheet names the cause (`GrownUpsSheet.midiStartFailedRow(midiStartFailed:)`, rendered above the Bluetooth blocker row), but the main screen shows only "Disconnected — Listening for pads… 0/16" — while a degraded audio stack already gets a main-screen explanation (`RootView.degradedAudioNote(audioDegraded:)` renders the status-area orange footnote "so the user can tell a broken audio stack from a muted one" — the same "tell the user why it's silent" contract applies to a refused MIDI start, whose sheet row is the only place the root cause is visible) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When `midiStartFailed` is raised, the main screen shows an orange status-area footnote naming the failure and its automatic retry, so a grown-up learns why no controller can connect without opening the ⚙️ sheet — mirroring the merged `degradedAudioNote` pattern.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: add `static func midiStartFailedNote(midiStartFailed: Bool) -> String?` returning main-screen wording for the failure — `"Could not start MIDI — no controller can connect; retrying on the next foreground return"` — and `nil` when the flag is clear. Wording is RootView's own (the sheet row's wording says nothing sheet-specific but lives in `GrownUpsSheetWording`; like `degradedAudioNote`, each surface owns its pinned sentence — do NOT share the string across the two files). In the body, render it beside the existing `degradedAudioNote` footnote block: `if let note = Self.midiStartFailedNote(midiStartFailed: appState.midiStartFailed) { Text(note).font(.footnote).foregroundColor(.orange) }` — same style, own slot, so a degraded-audio launch and a refused MIDI start can each show their note and both can show at once (the status area is a VStack of footnotes; no exclusivity between notes). Gate on the flag alone, no connection-status gate: `retryMIDILink()` clears the flag only on a live link, so a connected session never shows it (a retry that succeeds clears before the next render).
2. Tests in `Tests/DrumPadAppTests/RootViewStatusTests.swift`, following the file's existing pure-static formatter pins (L13: no host-side SwiftUI tests — the call site is "verifiable by reading RootView"): pin `midiStartFailedNote(midiStartFailed: true)` to the exact wording above and `midiStartFailedNote(midiStartFailed: false)` to `nil`; a read-verified step names the `appState.midiStartFailed` call site in `RootView`'s body beside the `degradedAudioNote` block.
3. `docs/invariants.md`: in the RootView status-area section (the one pinning `degradedAudioNote`), add the MIDI start-failure footnote bullet — raised flag renders the note, clear flag renders nothing, the flag's raise/clear contract stays `MIDILink.onStartFailure`/`retryMIDILink()` — and in the MIDI-link section's `midiStartFailedRow` bullet, note that the main screen now mirrors the cause with its own wording.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootViewStatusTests` pins `midiStartFailedNote(midiStartFailed: true)` to exactly `"Could not start MIDI — no controller can connect; retrying on the next foreground return"` and the false case to `nil` (a formatter that swapped the branches, or returned the sheet's wording, fails this).
2. Reading `RootView` shows the footnote rendered from `appState.midiStartFailed` in the status area with `.footnote`/`.orange` styling matching the `degradedAudioNote` block, independent of it — with `audioDegraded` and `midiStartFailed` both true, both notes render (a bug that made the two notes mutually exclusive fails a read-verified step naming both call sites).
3. `docs/invariants.md`'s RootView status-area section names the MIDI start-failure footnote and its raise/clear flags, and the MIDI-link section's sheet-row bullet points at the main-screen mirror; `swift build` and the suite pass.

### The main screen never says why no pads are found when Bluetooth blocks discovery: the grown-ups sheet's Connection section carries the Bluetooth blocker row (`GrownUpsSheet.bluetoothBlockerRow(_:)`, gated `appState.connectionStatus != .connected`), but the main screen shows only "Disconnected — Listening for pads… 0/16" (`RootView.statusText`) — a parent whose first launch finds nothing must open the ⚙️ sheet to learn Bluetooth is off or denied, while degraded audio already gets a main-screen explanation (`RootView.degradedAudioNote(audioDegraded:)` renders the status-area orange footnote "so the user can tell a broken audio stack from a muted one" — the same "tell the user why it's silent" contract applies to a Bluetooth-blocked discovery) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When Bluetooth definitively blocks pad discovery and no controller is connected, the main screen itself explains it — the same status-area treatment degraded audio gets — so a grown-up sees the reason without opening the grown-ups sheet.

**Approach.** Mirror the `degradedAudioNote` pattern exactly (pure static wording function in `RootView`, rendered as an orange `.footnote` in the status area, `RootView.body` right after the degraded-audio note):

1. `Sources/DrumPadApp/RootView.swift`: add `static func bluetoothBlockerNote(connection: ConnectionStatus, blocker: BluetoothBlocker?) -> String?` returning nil unless `connection != .connected` and the blocker is definitive — `.denied` → exactly `"Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings → DrumPad)."`, `.poweredOff` → exactly `"Bluetooth is off on this iPad. Turn Bluetooth on."`. The sheet's rows (`GrownUpsSheetWording.bluetoothBlockerRow`) keep their existing wording untouched — they end "…then close and reopen this sheet", which is wrong outside the sheet, so the main screen gets its own two lines reusing the sheet's first sentences verbatim. `RootView.body` renders the note when non-nil, same orange footnote style as `degradedAudioNote`; both notes can render together (they are independent facts).
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: pin the wording function the way `testDegradedAudioNote`/`testDegradedAudioNoteOnlyWhenDegraded` pin the audio note — exact strings for `.denied` and `.poweredOff` while disconnected; nil while `.connected` even with a blocker (a connected session is never second-guessed — the sheet row's contract); nil for no blocker.
3. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section (where `degradedAudioNote` is pinned) gains the main-screen Bluetooth-blocker note bullet naming the gating rule and the tests; the Connection section's blocker-row bullet cross-references it.

**Files.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With Bluetooth denied and no controller connected, the main screen shows the orange footnote exactly "Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings → DrumPad)."; with the radio powered off, exactly "Bluetooth is off on this iPad. Turn Bluetooth on." — pinned by new `RootViewStatusTests` cases on the pure wording function (no host-side SwiftUI test needed, per the view-wiring pattern).
2. While `connectionStatus == .connected`, the note is absent even with a definitive blocker; with no blocker it is absent; the status text, connection dot, and the sheet's blocker row are unchanged.
3. A degraded-audio launch with a Bluetooth blocker shows both notes (each renders independently).
4. `docs/invariants.md`'s RootView section names the note, its gating, and its tests; `swift build` and the suite pass.

### VoiceOver users are never told when auto-map completes: the `AppState.isMapped` false→true flip changes only the status label ("Listening for pads… n/16" → "Ready", `RootView.statusText`), and `sync()`'s mapping-mirror guard (`if mapped != isMapped` in AppState.swift) makes no `announcer` call — the announcement seam speaks the learn/record/sweep/reset/restore/connection transitions but not mapping completion, and the status label is read only when VoiceOver focus happens to sit on it, so a blind grown-up striking the controller's first 16 distinct notes gets no signal that mapping completed and the pads went live (grep of AppState.swift's `announcer.announce` call sites finds none on the mapping path) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Announce the auto-map completion flip through the established `AccessibilityAnnouncer` seam, once per real flip, silent on launch and no-op syncs — same shape as the merged connection-flip announcement.

**Approach.**

1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add `AccessibilityAnnouncement.mappingComplete` — `static let mappingComplete = "All 16 pads mapped"` — matching the seam's short declarative wording style ("Controller connected", "Pad sounds restored").
2. `Sources/DrumPadApp/AppState.swift`: inside the existing `if mapped != isMapped` guard in `sync()`, announce only the false→true direction (`if mapped { announcer.announce(AccessibilityAnnouncement.mappingComplete) }`). Do NOT announce true→false: `clearRemap` already announces "Remap reset to auto-map" in the same action, and the bank-switch re-map path (`PadSession.accumulateBankSwitchEvidence`) clears and re-feeds 16 evidence notes within one event, so `isMapped` never observably flips false there — a false-direction announcement would either double-read with `clearRemap` or fire on no real change. `init` assigns the mirrors directly (bypassing `sync()`), so launch stays silent — same guard pattern as the connection-flip announcement directly below it.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, following the file's existing recording-announcer harness: use the `discover(with:)` helper (AppStateTestSupport.swift, feeds notes 1…16) to drive real completion.
4. `docs/invariants.md`: update the "VoiceOver announcement seam" bullet ("the seven grown-up state transitions") to include the mapping-completion flip and its one-direction rule.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With a recording announcer installed, driving discovery with the `discover(with:)` helper yields exactly one announcement, `"All 16 pads mapped"`, on the feed that completes the 16th distinct note; the 15 discovery feeds before it announce nothing.
2. Further feeds, strikes, and no-op `sync()` passes while `isMapped` stays true announce nothing — the announcement fires once per real flip, never per sync (a bug that announced on every `mapped == true` sync would fail this).
3. `clearRemap` announces only `"Remap reset to auto-map"` — no mapping announcement in that action; a later re-completion of discovery then announces `"All 16 pads mapped"` once.
4. A default-constructed `AppState` (SilentAnnouncer) completes discovery without speaking, and launch with a saved remap (`isMapped` true from `init`) announces nothing.
5. `testAnnouncementWording` pins `AccessibilityAnnouncement.mappingComplete` to exactly `"All 16 pads mapped"`.
6. `docs/invariants.md`'s announcement-seam bullet names the mapping-completion transition and its false→true-only rule; `swift build` and the suite pass.

**Implementation note (feature, 2026-12-11).** Files touched grew by one: `Tests/DrumPadAppTests/AppStateRecordTests.swift` — `testRecordArmAndCommitAnnouncePads` and `testRestorePadSoundsWithoutRecordingsAnnouncesNothing` drive discovery with a `RecordingAnnouncer` and now see `mappingComplete` after the connection announcement; their expected sequences include it. Criterion 3's "later re-completion" is realized inside `clearRemap` itself: `session.clearRemap()` re-derives the auto-map from the retained note store, so `isMapped` never observably drops — pinned by `testClearRemapIsSilentOnMappingAndLaterCompletionAnnouncesOnce` (fresh reset, then completion) and `testClearRemapAfterCompletionReMapsSilentlyWithoutExtraAnnouncement` (silent in-action re-map).

### VoiceOver users cannot tell which pads hold a session recording: the grid pad's accessibility label is identity-only (`RootView.padAccessibilityLabel(pad:)` returns "Pad N" for every pad), while `AppState.recordedPads` already mirrors the recorded-pad set live (refreshed by `sync()` on commit and emptied by `restorePadSounds()`), and the grown-ups sheet's "Recorded this session" row is the only place a blind grown-up can learn which pads were replaced — the commit announcement ("Pad N sound replaced") is transient and gone once focus moves (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Make a pad's VoiceOver label carry its recording state, so a blind grown-up browsing the grid hears "Pad 3, recorded" for a pad holding a session recording and "Pad 3" for a kit-sound pad — without opening the grown-ups sheet.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: change the pure static to `static func padAccessibilityLabel(pad index: Int, recorded: Bool) -> String` returning `"Pad \(index + 1)"` when `recorded` is false and `"Pad \(index + 1), recorded"` when true — keeping the 1-based wording and appending the state clause. Update the pad cell's `.accessibilityLabel(Self.padAccessibilityLabel(pad: index))` call site to pass `recorded: appState.recordedPads.contains(index)`. `recordedPads` is a `@Published` mirror, so the label re-renders the moment a recording commits or a restore clears it — no new AppState wiring.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: update `testPadLabelMatchesVisibleNumberOverlay` to the new signature (`padAccessibilityLabel(pad: 0, recorded: false) == "Pad 1"`, `(pad: 15, recorded: false) == "Pad 16"` — pinning both ends against an off-by-one) and add pins for the recorded variant: `(pad: 2, recorded: true) == "Pad 3, recorded"` and `(pad: 2, recorded: false) == "Pad 3"`. The exact wording is the contract (VoiceOver reads it verbatim), so it is pinned. The view wiring itself has no host-side SwiftUI test (docs/invariants.md) — verified by reading `RootView`; the `recordedPads` mirror's live-refresh contract is already pinned by `AppStateRecordTests`.
3. `docs/invariants.md`: update the pad-label bullet in the RootView section ("Each grid pad carries an accessibility label from `RootView.padAccessibilityLabel(pad:)`") to state the recorded-state clause and its pin.

No behavior changes: strike, learn-retarget, record gestures, flash, and the named record rotor action are untouched; the label is additive accessibility metadata.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.padAccessibilityLabel(pad: 2, recorded: true)` returns exactly "Pad 3, recorded"; with `recorded: false` it returns exactly "Pad 3" — pinned in `RootViewStatusTests`.
2. A pad cell's `.accessibilityLabel` passes `appState.recordedPads.contains(index)` — reading `RootView` shows the call site; when pad 3 holds a recording, VoiceOver on that pad reads "Pad 3, recorded", and after "Restore pad sounds" it reads "Pad 3" again (the mirror empties in `restorePadSounds()`, already pinned).
3. `swift build` and `swift test` pass with the updated pins.

### "Restore pad sounds" is the one grown-up state transition VoiceOver users get no confirmation of: `AppState.restorePadSounds()` is the only grown-up action whose result is never announced through the `AccessibilityAnnouncer` seam — learn arm/stop, record arm/commit, the test sweep, `clearRemap`, and the MIDI connection flip all announce (docs/invariants.md's "VoiceOver announcement seam" bullet), but a restore only reverts audio and clears the `recordedPads` mirror, with no visual or spoken change; the sheet's row is already VoiceOver-operable (gated-row accessibility actions), so a blind grown-up can invoke the reset and hear nothing confirm it (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Activating the grown-ups sheet's "Restore pad sounds" row announces the result through the existing announcement seam — "Pad sounds restored" — when the session actually held recordings, and stays silent when it held none (the seam's pinned "no-op paths announce nothing" contract).

**Approach.**
1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add one pure static to `AccessibilityAnnouncement` — `static let recordingsRestored = "Pad sounds restored"` (echoes the control's name, matching the wording-statics pattern the other eight constants use).
2. `Sources/DrumPadApp/AppState.swift`, `restorePadSounds()`: capture `let hadRecordings = !session.recordedPads().isEmpty` BEFORE `session.resetOverrides()` (the reset empties it), then `if hadRecordings { announcer.announce(AccessibilityAnnouncement.recordingsRestored) }` before the existing `sync()` — the same announce-then-sync order `clearRemap` uses. Update the method's doc comment to say the restore announces when it reverts at least one recording. No other behavior changes: remap bindings, master volume, haptics, flash state, and an in-flight recording gesture are untouched (the existing pinned contracts).
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`'s existing "Restore pad sounds" section, which already owns the private `makeKit(announcer:)`, `longPress(_:)`, and `releasePastMinimumDuration(_:)` helpers and `RecordingAnnouncer` (AppStateTestSupport): (a) record pad 3 through the gesture helpers with `RecordingAnnouncer`, then `restorePadSounds()` — the announcements the restore adds are exactly `["Pad sounds restored"]` (the gesture’s own arm/commit and discovery’s connection flip precede them), and `state.recordedPads` is empty; (b) restore on a session with no recordings — zero announcements (this is the no-op contract; the existing `testRestorePadSoundsWithoutRecordingsChangesNothing` covers the state half); (c) a second consecutive restore after (a)'s restore is silent. Pin the wording in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`'s `testAnnouncementWording`: `AccessibilityAnnouncement.recordingsRestored == "Pad sounds restored"`.
4. `docs/invariants.md`: extend the AppState-section "VoiceOver announcement seam" bullet ("the six grown-up state transitions") to include `restorePadSounds` — it announces `recordingsRestored` exactly once when the reset reverts at least one recording, and a no-recordings restore (and any repeat restore) announces nothing — and name the pinning tests.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. `AccessibilityAnnouncement.recordingsRestored` is `"Pad sounds restored"`, pinned by `testAnnouncementWording`.
2. Given a session where a recording committed on a pad (through the record-gesture test helpers), calling `restorePadSounds()` produces exactly one announcement, `"Pad sounds restored"`, and `appState.recordedPads` becomes empty — pinned by the new `AppStateRecordTests` case.
3. `restorePadSounds()` on a session with no recordings announces nothing, and a second consecutive restore announces nothing — pinned by the new cases; the existing restore behavior tests (`testRestorePadSoundsRevertsStrikeToKitDefaultPath`, `testRestorePadSoundsWithoutRecordingsChangesNothing`, `testRestorePadSoundsPreservesRemapVolumeAndFlash`) pass unchanged.
4. The announcement fires before `sync()` and never when a guard-less call reverts nothing; remap, volume, haptics, flash, and an in-flight recording gesture are unaffected (existing pinned contracts hold).
5. `swift build` and `swift test` pass, and the invariants bullet names the pinning tests.

### VoiceOver users cannot record: the record gesture is a zero-distance drag on each pad (`RootView`'s `DragGesture(minimumDistance: 0)` routed through `beginRecord(onPad:)`), and VoiceOver has no drag or long-press — a pad's double-tap fires only the tap gesture (strike, or learning retarget). The grown-ups sheet's gated rows were already made VoiceOver-operable with named/default accessibility actions (docs/invariants.md's "VoiceOver operability" bullet), and the pads carry identity labels only (`padAccessibilityLabel` + `.isButton`, zero `accessibilityAction` calls in `RootView.swift` by grep) — so a blind grown-up can never arm a recording at all, while the record arm/commit announcements already exist for when one is armed by touch (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A VoiceOver grown-up can record any pad with the same arm/stop semantics the touch drag has: a named rotor action on each pad arms the record gesture (through the existing mic pre-prompt gate), and while any recording is in flight that action on any pad ends it — committing exactly as release-on-pad does. Touch behavior is untouched.

**Approach.**
1. `Sources/DrumPadApp/RootView.swift`: add a pure static next to `padAccessibilityLabel` — `static func padRecordActionName(recording: Bool) -> String` returning `"Record"` for `false` and `"Stop recording"` for `true`, matching the host-testable statics pattern (`GrownUpsSheet.remapRowTitle`'s Start/Stop wording is the precedent). On each pad cell, chain `.accessibilityAction(named: Self.padRecordActionName(recording: appState.recordingPad != nil)) { ... }` after the existing `.accessibilityAddTraits(.isButton)`: the closure is `if appState.recordingPad != nil { Task { await appState.recordRelease() } } else { beginRecord(onPad: index) }` — the in-flight gesture is app-wide single (`recordingPad` is one mirror), so the stop branch ends whichever pad holds it. `beginRecord` already routes through `RecordPromptGate` (the pre-prompt shows on the first press while `.notDetermined`; the alert's answer path `promptGate.answer(granted:)` returns the pending pad without needing a live drag, so the VoiceOver-armed press survives the prompt), and `recordRelease()` ends the in-flight gesture on whichever pad holds it — the same call the drag's `.onEnded` makes. The 8 s auto-cap remains the backstop if the action is never invoked again.
2. Learn-mode safety needs no new code: `AppState.recordPress`'s existing `learningPad == nil` guard refuses the arm while remap learn is armed, and the sheet-dismissal path clears `learningPad` — the named action inherits both.
3. Tests: the wording static is pinned in `Tests/DrumPadAppTests/RootViewStatusTests.swift` alongside the existing `padAccessibilityLabel` pins (`padRecordActionName(recording: false) == "Record"`, `(recording: true) == "Stop recording"`). The view wiring itself has no host-side SwiftUI test (docs/invariants.md): verified by reading `RootView`, and the arm/stop contracts it calls (`recordPress`, `recordRelease`, the `RecordPromptGate` routes) are already pinned by `AppStateRecordTests` and `RecordPromptGateTests`.
4. `docs/invariants.md`: extend the RootView-section "VoiceOver operability" area (currently the sheet's gated rows) with the pad sibling — each pad cell exposes a named rotor action whose wording follows `recordingPad` ("Record" / "Stop recording"): activating it arms the record gesture through `beginRecord`/`RecordPromptGate` when none is in flight, and ends the in-flight gesture through `recordRelease` when one is; the default double-tap action (strike / learning retarget) and all touch gestures are unchanged. Name the pinning wording test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. `RootView.padRecordActionName(recording:)` returns `"Record"` when no recording is in flight and `"Stop recording"` when one is, pinned by the new `RootViewStatusTests` cases.
2. With VoiceOver on, each pad exposes the named rotor action; activating it while no recording is in flight routes through `beginRecord(onPad:)` — permission `.granted` arms the gesture via `recordPress` (existing pinned contract), `.notDetermined` shows the pre-prompt whose Allow answer presses the same pad, `.denied` does nothing.
3. While `appState.recordingPad != nil`, activating the action on any pad calls `recordRelease()`: the in-flight gesture commits exactly as the touch drag's release does (existing `AppStateRecordTests` contract), and the pad's countdown mirror clears.
4. With remap learn armed, the named action arms nothing (`recordPress`'s existing `learningPad` guard refuses); after the sheet is dismissed, it arms normally.
5. Touch behavior is unchanged: tap strikes (or retargets learning), drag records, and the default VoiceOver double-tap on a pad still strikes — the named action is additive rotor metadata, verified by reading `RootView`.
6. `swift build` and `swift test` pass, and the invariants bullet names the pinning test.

### A controller disconnect mid-recording still commits the child's half-words as the pad's new sound: the record gesture ends on pad release or the 8 s auto-cap (`RecordingGesture`'s `.stopped` commit path), but when the SMC-PAD's Bluetooth link drops the release note never arrives, so the auto-cap fires on the severed stream and `applyRecordingOverride` commits whatever the mic captured in the last seconds — room noise, or silence-shaped garbage the quiet-capture rejection may not catch — as the pad's sound (abort paths already exist for backgrounding — `DrumPadApp`'s `RecordAbort` modifier — and audio interruptions — `bringUp.onRecordGestureAbort`, both calling `AppState.abortRecordGesture()`; grep of `Sources/DrumPadApp/AppState.swift` for a disconnect hook finds none: `midiEndpointDisappeared(id:)` clears parser state and calls `sync()` but never touches `recording`) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When the last MIDI endpoint disappears while a record gesture is armed, the in-flight capture is discarded without committing — exactly like the background and interruption aborts — while disconnects with no gesture armed, and endpoint losses that leave the session still connected (another endpoint remains), change nothing.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift`, in `midiEndpointDisappeared(id:)` — the only path that can flip `ConnectionStatus` to `.disconnected` (endpoint removal is the sole disappearance event; `session.endpointDisappeared` feeds the `ConnectionTracker`) — after the existing `session.endpointDisappeared` / `midiDiagnostics.logEndpointDisappeared` / `parsers.removeValue` lines and before `sync()`: when `session.connectionStatus == .disconnected` and `recordingPad != nil`, `await abortRecordGesture()`. The status check keeps a multi-endpoint loss inert (status stays `.connected`); the `recordingPad != nil` guard keeps the idle case a no-op (no await needed, and `abortRecordGesture()` on idle is already pinned harmless by `testAbortOnIdleSessionIsANoOp`). `abort()` disarms first and routes the session release, so the armed capture is stopped and the half-captured buffer is never committed — the same discard the interruption test `testInterruptionAbortDiscardsArmedCaptureAndFreshGestureCommits` pins.
2. Update `abortRecordGesture()`'s doc comment: it currently says the abort exists because "the app is going to the background" — extend it to name the disconnect path too, keeping the comment true to both call sites.
3. Tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift`, on the existing `RecordKit`/`makeKit`/`longPress`/`FakeMic` harness (all `@MainActor`, controllable clock): connect an endpoint (`state.midiEndpointAppeared(id:name:)`) so the status is `.connected`; arm a gesture with `recordPress` + `tickRecordGesture` past the 0.6 s threshold; call `state.midiEndpointDisappeared(id:)` and assert `recordingPad` and `recordingSecondsRemaining` are nil, `kit.mic.stopCalls == 1`, and `kit.audio.replaceCalls`/`kit.audio.calls` are empty (nothing committed, no strike sound) — mirroring `testAbortDiscardsArmedCaptureWithoutCommitting`. Plus: a disconnect with no gesture armed performs no abort (idle no-op); and a second endpoint still present when one disappears leaves an armed gesture running (`connectionStatus == .connected`, capture still armed, `stopCalls == 0`).
4. `docs/invariants.md`: extend the "RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch" section's "A record gesture never outlives the foreground" bullet area with the sibling guarantee — a disconnect that drops the session to `.disconnected` ends an in-flight record gesture through `abortRecordGesture()` — naming the new tests; the AppState section's `midiEndpointDisappeared` description (if it enumerates its effects) gains the conditional abort.

**Files touched:** `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria:**
1. With an armed gesture (fake mic started once) and the session connected, `midiEndpointDisappeared(id:)` for the last endpoint ends the gesture: `recordingPad == nil`, `recordingSecondsRemaining == nil`, the mic was stopped exactly once, and no override was committed (`replaceCalls` empty, no strike playback).
2. A fresh long-press after the disconnect-abort arms and commits normally — the session is not poisoned.
3. With no gesture armed, a disconnect changes nothing observable: no mic calls, no audio calls, mirrors untouched.
4. With two endpoints connected and one disappearing (status stays `.connected`), an armed gesture is untouched: capture still armed, `stopCalls == 0`.
5. `swift build` and `swift test` pass, and the invariants bullet names the pinning tests.

### VoiceOver users are never told when the controller connects or disconnects: the announcement seam speaks five grown-up state transitions (remap learn arm/stop, record arm/commit, test sweep, remap reset), but a connection flip only updates the status-dot label silently — VoiceOver reads that label only when focus happens to sit on it, so a blind grown-up gets no signal that the SMC-PAD arrived or left (grep of `Sources/DrumPadApp/AppState.swift` `sync()` shows the `connectionStatus` mirror flip with no `announcer` call, and `AccessibilityAnnouncement` carries no connection wording) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When the MIDI connection flips connected ↔ disconnected, VoiceOver speaks it exactly once per flip; nothing is spoken at launch, on no-op syncs, or on re-registered endpoints.

**Approach.**
1. `Sources/DrumPadApp/AccessibilityAnnouncer.swift`: add to `AccessibilityAnnouncement` a `static func controllerConnected(name: String?) -> String` returning `"Controller connected"` for nil and `"Controller connected: \(name)"` otherwise, plus `static let controllerDisconnected = "Controller disconnected"` — matching the existing pure-static wording style the tests pin.
2. `Sources/DrumPadApp/AppState.swift`: in `sync()`'s existing `if status != connectionStatus` branch — the single place the mirror flips (`midiData`, `feed`, `midiEndpointAppeared`, `midiEndpointDisappeared` all end in `sync()`) — announce the new status: `.connected` → `controllerConnected(name: session.connectedControllerName)`, `.disconnected` → `controllerDisconnected`. A re-appeared already-registered endpoint leaves status unchanged, so it announces nothing; `init` assigns the mirrors directly (bypassing `sync()`), so launch never speaks.
3. Tests in `Tests/DrumPadAppTests/AppStateAnnounceTests.swift` (existing `RecordingAnnouncer` + `makeState(clock:announcer:)` pattern): `midiEndpointAppeared(id:name:)` yields exactly one `"Controller connected: <name>"` and `connectionStatus == .connected`; further `midiData` feeds and a second `midiEndpointAppeared` for the same id add no announcements; `midiEndpointDisappeared(id:)` yields exactly one `"Controller disconnected"` and `connectionStatus == .disconnected`, and a second disappearance is silent; extend the wording test to pin both new constants (named and nil forms); a default-constructed `AppState` (SilentAnnouncer default) announces nothing across the same connect/disconnect sequence.
4. `docs/invariants.md`: extend the "VoiceOver announcement seam" bullet — connection flips announce through `sync()`'s status guard exactly once per flip, launch and no-op syncs are silent; pinned by the named tests.

**Files touched.** `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateAnnounceTests.swift`, `docs/invariants.md`, plus `Tests/DrumPadAppTests/AppStateRecordTests.swift`: criterion 5 requires a green suite, and its `RecordingAnnouncer`-injected test now also hears the connection-flip announcement that `discover()`'s first simulated feed causes — the plan did not anticipate that, so the test's expected sequence gained the leading `controllerConnected` entry.

**Acceptance criteria.**
1. With a `RecordingAnnouncer` injected, `midiEndpointAppeared(id: "e1", name: "SMC-PAD")` produces exactly one announcement equal to `"Controller connected: SMC-PAD"` and `connectionStatus == .connected`.
2. Subsequent `midiData` bytes from e1 and a second `midiEndpointAppeared` for e1 produce no further announcements.
3. `midiEndpointDisappeared(id: "e1")` produces exactly one `"Controller disconnected"` and `connectionStatus == .disconnected`; repeating it is silent.
4. A default-constructed `AppState` announces nothing across the same connect/disconnect sequence.
5. `swift build` and `swift test` pass; the invariants bullet names the pinning tests.

### The same controller connected over both Bluetooth MIDI and USB-C at once strikes every pad twice: `MIDILink.start` connects every current MIDI source and the session routes notes from all eligible connections, so the SMC-PAD's Bluetooth and USB-C endpoints — the multi-port confusion PLAN.md §13 lists as a risk — each deliver every strike, double-triggering the voice pool and double-flashing the pad tens of milliseconds apart (BLE transport latency is documented at ~10–30 ms, PLAN.md §13; grep of `Sources/` for any cross-endpoint note guard finds none — the note store dedupes note numbers, not repeated strikes) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

> Note (2026-12-11, feature role): trimmed a duplicated Files-touched list and an
> output-ducking "Acceptance criteria." block that had been pasted into this entry
> from the output-ducking plan; the plan role may want to restore them there.

**Goal.** One physical strike sounds and flashes once even when the controller is connected over both transports at the same time, while genuine rapid re-hits and single-transport sessions behave exactly as today.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift`: a private `static let dualTransportEchoWindowSeconds: Double = 0.05` (covers the documented ~10–30 ms BLE latency with margin) and a private `lastNoteOnByNote: [Int: (endpointID: String, time: Double)]`, keyed by note number so it stays bounded at ≤128 entries like the note store. `routeStrike(_:from:)` is the single chokepoint every hardware note passes through (`midiData` and `feed` both call it): before calling `routedOutcome`, a note-on with velocity > 0 whose note number's last accepted note-on came from a **different** endpoint id within the window is an echo — skip routing (nil outcome) but still run the existing `midiLog.append` and `midiDiagnostics.logEvent` calls, so the echo is recorded with `pad: nil` and the M0 "every decoded event mirrored" guarantee is untouched. An accepted note-on records `(endpoint.id, now())` for its note; velocity-0 releases need no guard (`PadSession.handle` drops them — `guard event.velocity > 0`). The guard runs before learn-mode handling, so an echo can never bind to `learningPad` after the first copy already did.
2. No change to `MIDILink`, `PortSelector`, or the note store: qualification counts distinct notes, so echoes never affect auto-map; `feed` (the simulated single "simulated" endpoint) is unaffected because the guard's different-endpoint condition never holds there.
3. Timing uses the already-injected clock (`private let now: () -> Double`, monotonic `defaultClock`), so tests are deterministic.
4. Tests in a new `Tests/DrumPadAppTests/AppStateEchoGuardTests.swift`, driving `midiData(endpointID:endpointName:bytes:)` with raw note-on bytes (`[0x90, UInt8(note), velocity]`, the existing `noteOnBytes` pattern in `AppStateTests.swift`) and a fake clock: a first note-on from "usb" triggers the mapped pad; the same note from "ble" 20 ms later returns nil and triggers/flashes nothing yet still lands in `midiActivity` with a nil pad; the same note from "usb" again 20 ms later (genuine re-hit) triggers; the same note from "ble" 60 ms later (beyond the window) triggers and becomes the new recorded note-on; a note never seen from "ble" before routes normally; a single-endpoint session's strikes all trigger.
5. `docs/invariants.md`: one bullet in the "AppState (app-target state bridge)" section pinning the echo guard to the new tests.

**Files touched:** `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateEchoGuardTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria:**
1. With a mapped session and a fake clock, a note-on for note N from endpoint "usb" returns an outcome for the mapped pad, and a second note-on for note N from endpoint "ble" 20 ms later returns nil and plays/flashes nothing — one strike per physical hit.
2. The echoed note-on still appears in `midiActivity` (and reaches the injected diagnostics fake) with `pad == nil`, so the every-decoded-event-logged guarantee holds.
3. A genuine re-hit — the same note from the same endpoint within the window — triggers; the same note from a different endpoint after the window triggers and updates the recorded note-on.
4. A note-on that is the first event for its note number from any endpoint never returns nil because of the guard.
5. A velocity-0 release never reaches routing decisions differently than today, and `feed`-based strikes (single simulated endpoint) behave exactly as before.
6. Single-transport behavior is unchanged: the guard's different-endpoint condition never holds, every existing AppState test passes unmodified, and `swift build` and `swift test` pass.
7. The window is the pinned constant `dualTransportEchoWindowSeconds` (0.05 s) and every timing test drives the injected clock — no wall-clock dependence.

### A record gesture hears the iPad's speakers in its own capture: while a recording is armed every struck pad still sounds — and the recorded pad itself sounded its kit voice at note-on — so strike audio bleeds into the mic recording; no duck or output mute exists anywhere (grep of `Sources/`, `Tests/`, `docs/` for `setOutputMuted`/`duck` finds only unrelated master-volume and hardware-mute-switch mentions) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** While a record gesture is armed, playback output is silenced so the capture records only the child's voice; output returns the moment the gesture ends, and the commit audition stays audible.

**Approach.**
1. `Sources/DrumPadApp/AudioPlayback.swift`: extend the `PadAudio` protocol with `func setOutputMuted(_ muted: Bool)` and `var isOutputMuted: Bool { get }`, both with defaults in the existing protocol extension (setter no-op; getter `false`) so `SilentAudio` and every test fake keep compiling untouched. `AudioPlayback` stores `private(set) var isOutputMuted = false`; `setOutputMuted` sets the flag and `engine.mainMixerNode.volume = muted ? 0 : 1` (the mixer is the only place `AudioPlayback` touches output level — `play` sets per-node gain, never the mixer's).
2. `Sources/DrumPadApp/AppState.swift`: in the existing `recording.onRecordingPadChange` closure in `AppState.init` — the single point the `recordingPad` mirror toggles; `RecordingGesture` re-publishes through it on every arm (`recordingStarted`), every end (`.stopped`, `abort()`, capture-start failure via `session.release`, background/interruption end) — add `self?.audio.setOutputMuted(pad != nil)`. Mute on arm; un-mute when the mirror clears. The `onOverrideCommit` audition (`audio.play`) runs after the un-mute, so the committed recording's audible confirmation is preserved.
3. Tests: extend the `RecordingAudio` fake in `Tests/DrumPadAppTests/AppStateTestSupport.swift` to record `setOutputMuted` calls (following its `calls`/`replaceCalls` pattern). New tests in `Tests/DrumPadAppTests/AppStateRecordTests.swift` (mirroring the existing controllable-clock record tests): arming past the threshold sets muted true exactly once and `recordingPad` is the pad; `recordRelease()` ends with muted false; a capture-start failure (the gated fake mic throwing) ends with muted false; plain strikes never call `setOutputMuted`. In `Tests/DrumPadAppTests/AudioPlaybackTests.swift`: `isOutputMuted` flips true then false across `setOutputMuted` on a freshly built (never started) playback — host-safe like `testIsRunningIsFalseBeforeStart`.
4. `docs/invariants.md`: extend the "Audio seam (app-target playback, plan part 3/5)" section — while the record-gesture mirror is armed, output is muted via `PadAudio.setOutputMuted`; every gesture-end path un-mutes; the commit audition follows the un-mute; pinned by the named tests.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`, `Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateTestSupport.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`, `Tests/DrumPadAppTests/AudioPlaybackTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With the `RecordingAudio` fake injected, `recordPress(pad:)` past the arming threshold results in exactly one `setOutputMuted(true)` and `recordingPad` equals that pad; after `recordRelease()`, the last mute call is `setOutputMuted(false)`.
2. A capture that fails to start ends the gesture and leaves output un-muted (last mute call `false`), and `lastCaptureFailed` still reports the loss.
3. Strikes with no recording armed never call `setOutputMuted`; a committed recording's audition still calls `play(pad:gain:)` after the last un-mute.
4. `AudioPlayback.isOutputMuted` flips true then false across `setOutputMuted` without the engine started; the protocol defaults keep `SilentAudio` a no-op with `isOutputMuted == false`.
5. `swift build` and `swift test` pass; the invariants bullet names the pinning tests.

### Grown-up state transitions are silent to VoiceOver users: arming/disarming remap learn, arming a record gesture, committing a recording, resetting the remap, and the "Test all pads" sweep are visible only through on-screen color, border, or row title, so a blind grown-up gets no announcement that a gated action took effect — every interactive control now carries a label (pads, status dot, slider, gated rows), but no state transition is ever announced (grep of `Sources/` for `UIAccessibility` finds no hits) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** VoiceOver announces the four grown-up-facing state transitions that are currently visual-only, so a blind grown-up knows remap learn armed, a recording committed to pad N, the remap reset, and when the kit sweep starts and ends.

**Approach.**
1. New `Sources/DrumPadApp/AccessibilityAnnouncer.swift` — the repo's only file referencing `UIAccessibility`, following the `PadHaptics.swift`/`ScreenAwake.swift` seam pattern: `protocol AccessibilityAnnouncer { func announce(_ text: String) }`, a no-op `SilentAnnouncer` default, and a `SystemAnnouncer` under `#if canImport(UIKit)` that calls `UIAccessibility.post(notification: .announcement, argument: text)` (macOS host stays silent — no availability break on this host's build). Each transition's wording is a pure static string constant so tests pin it.
2. `AppState.init` gains `announcer: AccessibilityAnnouncer = SilentAnnouncer()` (mirroring `hapticsStore: HapticsStore = NoHapticsStore()`), stored private; the production construction site — `AppState.launch` in `Sources/DrumPadApp/AppState.swift`, the one passing `UserDefaultsHapticsStore()` — passes `SystemAnnouncer()` (the entry originally named `DrumPadApp.swift`; corrected during implementation).
3. Fire announcements only on real state changes:
   - `startLearning(pad:)` after the validity guard passes: armed announcement naming the pad.
   - `stopLearning()` when `learningPad != nil`: stopped announcement (no announcement when already disarmed).
   - The `recording.onRecordingPadChange` closure when the pad is non-nil: recording announcement naming pad N (1-based, matching `padAccessibilityLabel`); the `recording.onOverrideCommit` closure: "pad N sound replaced" announcement.
   - `runTestSweep()`: start announcement at entry; end announcement in the existing `defer` (however the sweep ends).
   - `clearRemap()`: reset announcement.
4. Tests in `Tests/DrumPadAppTests/`: a recording fake announcer (alongside the existing shared fakes in `AppStateTestSupport.swift`) pins which announcement fires for each transition and that no-op paths (invalid pad to `startLearning`, already-nil `stopLearning`, sweep guard refusal) announce nothing; wording tests pin each constant.
5. `docs/invariants.md`: extend the "AppState (app-target state bridge)" section — transitions announce exactly once on a real change, the default announcer is silent, and `UIAccessibility` is referenced only inside the seam file.

**Files touched:** new `Sources/DrumPadApp/AccessibilityAnnouncer.swift`, `Sources/DrumPadApp/AppState.swift` (init, transitions, and the `launch` production site), `Tests/DrumPadAppTests/` (fake + tests), `docs/invariants.md`.

**Acceptance criteria:**
1. With a fake announcer injected, arming remap learn announces the armed wording once, disarming announces the stopped wording once, and an invalid-pad arm or an already-disarmed stop announces nothing.
2. Arming a record gesture announces the pad being recorded (1-based), and committing a recording announces that pad N's sound was replaced.
3. Starting the "Test all pads" sweep announces its start, and — completion, cancellation, or backgrounding — announces its end exactly once via the existing defer.
4. A default-constructed `AppState` announces nothing; the production app wires `SystemAnnouncer`; grep of `Sources/` for `UIAccessibility` matches only `AccessibilityAnnouncer.swift`.
5. `swift build` succeeds on the macOS host (no UIKit import outside the `#if canImport(UIKit)` guard), and the new tests pin every announcement's wording and firing point.

### Reduce Motion still swells every struck pad: RootView's strike feedback animates scale and brightness unconditionally (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** A user with the system's Reduce Motion setting on (vestibular sensitivity) still sees every struck pad swell (`scaleEffect` 1.05), brighten (`brightness` 0.12), and animate over 0.12 s (`RootView`'s pad cell, the `scaleEffect`/`brightness`/`.animation(.easeOut(duration: 0.12), value: appState.flashingPads)` chain) — grep for `accessibilityReduceMotion`/`reduceMotion` across `Sources/`, `Tests/`, `docs/`, and both archives finds nothing, so no mode adapts it. The strike feedback should honor the setting: suppress the swell/brightness motion, keep the fill-color flash (`padFillColor` switching to `Color.accentColor` while the pad is in `flashingPads`) as the strike signal — a color change is not motion and stays in both modes.

**Approach.**

1. `Sources/DrumPadApp/RootView.swift`: add `@Environment(\.accessibilityReduceMotion) private var reduceMotion` to `RootView`, and a pure static next to `padAccessibilityLabel`/`connectionDotLabel` — `static func flashSwell(reduceMotion: Bool) -> (scale: Double, brightness: Double)` returning `(1.05, 0.12)` when `false` and `(1.0, 0.0)` when `true` — so the motion decision is host-testable like the other RootView statics (no SwiftUI host tests exist, per docs/invariants.md). The pad cell feeds the static's output into `scaleEffect`/`brightness`, and attaches the implicit animation only when motion is allowed (`reduceMotion ? nil : .easeOut(duration: 0.12)` on the existing `value: appState.flashingPads` animation — the entry's original ternary had the branches swapped; the prose and acceptance criterion 2 govern). The fill-color flash, learning border, countdown overlay, tap/learn/record gestures, and all `AppState` behavior are untouched — view-local change.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift`: add one test pinning both arms — `flashSwell(reduceMotion: false)` gives scale 1.05 / brightness 0.12, `flashSwell(reduceMotion: true)` gives 1.0 / 0.0.
3. `docs/invariants.md`: add a bullet to the RootView + GrownUpsSheet section beside the `padAccessibilityLabel` bullet: the struck-pad swell is suppressed under Reduce Motion (scale 1.0, brightness 0.0, no implicit animation), the color flash is unchanged, pinned by the new test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.flashSwell(reduceMotion: false)` returns scale 1.05 and brightness 0.12; `RootView.flashSwell(reduceMotion: true)` returns scale 1.0 and brightness 0.0 — pinned by the new test in `RootViewStatusTests.swift`.
2. Verifiable by reading `RootView`: the pad cell's `scaleEffect`/`brightness` come from that static, and the 0.12 s ease-out animation is not applied when `accessibilityReduceMotion` is true; the `padFillColor` accent flash while `flashingPads` contains the pad is identical in both modes.
3. Strike, learn-retarget, record gestures, countdown, and `AppState` behavior are unchanged (view-local); `swift build` and `swift test` pass.
4. `docs/invariants.md`'s RootView + GrownUpsSheet section carries the new bullet naming the pinning test.

### VoiceOver users cannot operate the grown-ups sheet's three long-press-gated rows: "Start remap"/"Stop learning", "Reset remap", and "Restore pad sounds" are bare `Text` with `.onLongPressGesture` and VoiceOver has no long-press gesture, so a blind grown-up can never arm, reset, or restore anything — while the rest of the app is already VoiceOver-labeled (status dot, ⚙️ button, volume slider, and the grid pads planned in the sibling entry) (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The sheet's only safety gate — the long-press that keeps a child's random touch from firing persisted or destructive actions — has also locked out the one user who could never trigger it by accident: a VoiceOver grown-up cannot perform a timed press, so the three `LongPressRow` actions are inoperable for them, unlike every other control in the app. Give each gated row a standard VoiceOver activation path, leaving the touch gate byte-for-byte as it is. (The `ReadoutRow`s need nothing — plain `Text` rows VoiceOver already reads.)

**Approach.** Accessibility-only change inside the private `LongPressRow` — touch semantics (long-press timing, optional tap) are untouched:

1. `Sources/DrumPadApp/GrownUpsSheet.swift`, in `LongPressRow.body`'s `Text(title)`: add `.accessibilityAddTraits(.isButton)` and a default accessibility action `.accessibilityAction { onLongPress() }` — VoiceOver's double-tap (magic tap) fires the row's gated action with no timing. The gate exists so a child's fingers cannot fire these actions; an intentional VoiceOver action is a grown-up act, so the closure fires as-is. Both APIs are in the SDK at the iOS 17 deployment target (`IPHONEOS_DEPLOYMENT_TARGET = 17.0` in `DrumPad.xcodeproj/project.pbxproj`; `accessibilityAction` family since iOS 15/macOS 12, so no availability guard, and the macOS host build is unaffected).
2. Rows that also carry a plain-tap action (the remap row's `onTap` = stop learning) get a second named rotor action `.accessibilityAction(named: "Stop") { onTap?() }`, so a VoiceOver user who armed learning can disarm it. The existing closures are already self-guarded (`startLearning` arms only when unarmed, the remap row's `onTap` stops only when armed), so no state needs threading through the row.
3. New pure static `GrownUpsSheet.stopActionName = "Stop"` beside the row-title statics (`remapRowTitle`, `testSweepRowTitle`), so the action wording is pinnable like the rest of the sheet's wording.
4. Tests: `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` pins `stopActionName == "Stop"` and leaves the existing row-title pins untouched; the trait/action wiring is view wiring with no host-side SwiftUI tests (`docs/invariants.md`) — verified by reading `LongPressRow`.
5. `docs/invariants.md`: extend the "RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch" section — each long-press-gated row announces as a button and is VoiceOver-operable (double-tap fires the gated closure; the "Stop" rotor action on rows with a plain-tap action), touch gate unchanged.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With VoiceOver on, each of the three gated rows announces as a button with its title, and a double-tap fires that row's gated action: "Start remap" arms learning, "Reset remap" clears the persisted bindings, "Restore pad sounds" discards this session's recordings — no timed press needed.
2. The remap row exposes a "Stop" rotor action that disarms learning, and the row title still toggles "Start remap" ↔ "Stop learning" with `learningPad`.
3. Touch behavior is unchanged: the long-press timing (`remapLongPressSeconds`), the optional-tap semantics, and the plain-tap-never-fires-a-gated-action guarantee all hold — the change adds accessibility metadata only, and the existing `GrownUpsSheetWordingTests` pins still hold.
4. `swift test` stays green with the `stopActionName` pin added; `docs/invariants.md` states the operability guarantee in the same commit.

**Plausible-bug guard.** The realistic failure is wiring the default action to `onTap?()` instead of `onLongPress()` — on "Reset remap" and "Restore pad sounds" (no `onTap`) a double-tap would then do nothing and the row would stay inoperable for VoiceOver; the read-verified step names the exact closure per row, and criterion 1's three-row enumeration catches a row wired to the wrong closure.

### The main screen's 16 pads are its only unlabeled interactive elements: the status dot, the ⚙️ button, and the volume slider all carry accessibility labels, but each grid pad cell has none — VoiceOver reads every pad as an unnamed shape while a visible number overlay reads "1"…"16" (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Give VoiceOver users the grid identity the eyes already have. `RootView`'s pad cells in the `LazyVGrid` expose only visual state — fill color, the "\(index + 1)" overlay text, flash scale/brightness, the learning-pad border — with no `.accessibilityLabel` and no button trait (grep of `Sources/` for `padAccessibilityLabel`/`accessibilityAddTraits`: no hits; the archived plan behind the dot's label covers only `connectionDotLabel`). Every other tappable control on the main screen is already labeled, so the pads are the accessibility hole in the app's core interaction surface.

**Approach.** Keep it a pure-static wording change plus two view modifiers, following the existing `RootView.connectionDotLabel`/`statusText` pattern:

1. `Sources/DrumPadApp/RootView.swift`: add `static func padAccessibilityLabel(pad index: Int) -> String` returning `"Pad \(index + 1)"` — 1-based, matching the grid's visible number overlay and `PadLayout.readingOrder` (top-left pad is index 0 → "Pad 1"). Pure statics stay host-testable; the view body stays read-verified (no host-side SwiftUI tests exist, per `docs/invariants.md`).
2. On each pad cell in the `LazyVGrid`'s `ForEach(PadLayout.readingOrder(), id: \.self)` block, chain `.accessibilityLabel(Self.padAccessibilityLabel(pad: index))` and `.accessibilityAddTraits(.isButton)` on the `RoundedRectangle`. No behavior changes: the tap gesture, learning retarget, zero-distance drag record gesture, flash scale/brightness, and countdown overlay stay exactly as they are; the accessibility label is additive metadata, not a visible change.
3. Tests: extend `Tests/DrumPadAppTests/RootViewStatusTests.swift` with `testPadLabelMatchesVisibleNumberOverlay` — `padAccessibilityLabel(pad: 0)` == "Pad 1" and `padAccessibilityLabel(pad: 15)` == "Pad 16", pinning both ends against an off-by-one; the existing dot/status/degraded-note pins stay untouched.
4. `docs/invariants.md`: extend the top-bar static-wording bullet (the one pinning `statusText`/`connectionDotLabel`/`degradedAudioNote`) with the pad-label guarantee: each grid pad carries `RootView.padAccessibilityLabel(pad:)` ("Pad 1"…"Pad 16", 1-based reading order) plus a button trait, pinned by `RootViewStatusTests`.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/RootViewStatusTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. With VoiceOver on, focusing any grid pad announces "Pad N" (N = 1…16, row-major reading order — the top-left pad announces "Pad 1") and announces as a button; the announcement matches the pad's visible number overlay.
2. Nothing about behavior changes: tap strikes, learn-mode retarget, long-press recording, the flash scale/brightness, and the recording countdown overlay all work exactly as before, and the pre-existing `RootViewStatusTests` pins (status line, dot label, degraded note) still hold.
3. `swift test` stays green with the two-endpoint label test (index 0 → "Pad 1", index 15 → "Pad 16") added.
4. `docs/invariants.md`'s RootView wording section states the pad-label guarantee in the same commit.

**Plausible-bug guard.** The realistic failure is an off-by-one: a 0-based label would announce "Pad 0"…"Pad 15" while the overlay shows 1–16, desynchronizing VoiceOver from the visible grid — the endpoint test (0 → "Pad 1", 15 → "Pad 16") fails on it.

### Haptic feedback is always on and a grown-up cannot turn it off: every mapped strike fires the same fixed haptic transient, with no store, toggle, or read-out anywhere (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The brief puts every configurable thing behind the grown-ups gesture, but haptics is the one feedback the grown-ups sheet cannot configure: `AppState.playStrike` fires `haptics.trigger()` unconditionally for every non-nil strike outcome, `SystemHaptics` runs a `CHHapticEngine` for the whole session on device, and nothing anywhere reads, gates, or persists a haptics preference (grep for `hapticsEnabled`/`HapticsStore`/haptics toggle across `Sources/`, `Tests/`, `docs/`, and both archives: no hits). A grown-up who wants the taps silent — battery, a sensitive child, a quiet room — has no way to ask. Add a persisted on/off toggle, defaulting to on because haptics-on-trigger is part of the brief's core experience.

**Approach.** Follow the `VolumeStore.swift` seam pattern exactly (protocol seam + `UserDefaults` backend + no-op test default):

1. New `Sources/DrumPadApp/HapticsStore.swift`: `protocol HapticsStore { func load() -> Bool?; func save(_ value: Bool) }`; `UserDefaultsHapticsStore` (suite `"drumpadapp"`, key `"hapticsEnabled"`) reading with `object(forKey:)` and an `NSNumber`/`Bool` cast so a missing key AND stored garbage both return nil (the `VolumeStore.load` missing-vs-mute comment is the precedent — nil must never read as "off"); `NoHapticsStore` (load nil, save no-op) as the tests/previews default.
2. `Sources/DrumPadApp/AppState.swift`: new init parameter `hapticsStore: HapticsStore = NoHapticsStore()` after `volumeStore`; `@Published private(set) var hapticsEnabled: Bool` initialized `hapticsStore.load() ?? true`; `func setHapticsEnabled(_ enabled: Bool)` assigns the flag and calls `hapticsStore.save(enabled)`; `playStrike` becomes `if hapticsEnabled { haptics.trigger() }` (the gate sits inside `playStrike`, so the nil-outcome silence contract is untouched); `launch` passes `hapticsStore: UserDefaultsHapticsStore()` alongside `volumeStore: UserDefaultsVolumeStore()`.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: in the `Section("Sounds")` block, add a plain-tap `Toggle("Haptic feedback", isOn: ...)` bound through `appState.setHapticsEnabled` — the same non-destructive plain-tap harmlessness class as the test-sweep button already in that section (flipping it stores a config bit and nothing else; no `LongPressRow` gate).
4. Tests: `Tests/DrumPadAppTests/AppStateTestSupport.swift`'s `makeState` gains `hapticsStore: HapticsStore = NoHapticsStore()` passed through like `volumeStore`; new `Tests/DrumPadAppTests/AppStateHapticsTests.swift` — a strike with the haptics spy counts 1 trigger while enabled and 0 while disabled (audio still plays either way); `setHapticsEnabled(false)` reaches the fake store's `save`; a store whose `load()` returns nil leaves the flag true; a store returning false starts the flag false; `HapticsStore` round-trip through a fake store; plus a `GrownUpsSheetWordingTests` pin that the Sounds section renders the "Haptic feedback" toggle label.
5. `docs/invariants.md`: add `HapticsStore.swift` (suite `"drumpadapp"`, key `"hapticsEnabled"`, nil-degrades-to-on) to the "App persistence seams" section, and add the toggle + gate bullet to the AppState / RootView+GrownUpsSheet sections.

**Files touched.** `Sources/DrumPadApp/HapticsStore.swift` (new), `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateTestSupport.swift`, `Tests/DrumPadAppTests/AppStateHapticsTests.swift` (new), `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. On a host with haptics available, a mapped strike fires the haptic transient by default; after a grown-up flips the toggle off, a strike still plays its sound but no haptic trigger fires — and the flag reads false again after relaunch, because `setHapticsEnabled` persisted it and `AppState`'s init reloads it (`HapticsStore.load() ?? true` is the only default path).
2. A fresh install (nothing ever stored) and a store holding garbage both come up haptics ON: the flag is `load() ?? true`, and the store's `object(forKey:)`-based load returns nil for both cases, pinned by tests that drive a fake store returning nil and a fake store returning false.
3. The toggle is a plain tap in the grown-ups sheet's Sounds section (no long-press gate), pinned by the wording test; the existing test-sweep, recording, and remap rows in the same sections are unchanged.
4. `swift test` stays green; the test sweep and recording paths gain no haptics behavior (the sweep plays sound only and never routes through `playStrike`'s gate change).

**Plausible-bug guard.** The realistic failures are a default flip (`?? false` would ship fresh installs with haptics off, contradicting the brief's core experience — criterion 2's nil-load test fails on it) and a gate placed above the nil-outcome check (which would change the silent-strike contract — the pinned strike tests catch a trigger-count change on nil outcomes).

### The documented headless xcodebuild flow never runs in CI: ci.yml's header says it is "deliberately absent until its open BUGS.md entry resolves", but the BUGS entry's own repro re-run (2026-12-11) recorded that the command now exits 0 with `** BUILD SUCCEEDED **` — the omission's premise is disproven, and nothing in CI ever compiles the Xcode project, its scheme, or its Info.plist (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Run the documented headless Xcode build in CI, so a change that breaks the Xcode project (scheme, synchronized group, Info.plist, signing config) turns GitHub red instead of only being caught when someone opens Xcode. Verified against main's tip: the command documented in `docs/ios-app.md` ("The shared scheme `DrumPad` also builds headlessly") succeeds — the open BUGS.md entry's own re-run note (2026-12-11) records exit 0 and `** BUILD SUCCEEDED **` on main f8970b2 with Xcode 27.2, and the synchronized-group commit c39704eb closed the build half. This plan does NOT touch the blocked BUGS.md entry — settling it to Fixed is the bugfix lane's call on that evidence.

**Approach.** Add one step to the existing `build-and-test` job in `.github/workflows/ci.yml`, after the `swift test` step:

```yaml
      - name: Xcode project build (headless)
        run: xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

No second job: `Tests/DrumPadAppTests/CIWorkflowTests.swift`'s `testRunnerIsMacOS` pins exactly one `runs-on:` key, and the Xcode build needs the same macOS runner anyway — a step in the one job keeps that pin true and runs the app-project build after the package check. Also update the ci.yml header comment (its "deliberately absent" sentence is now false) and the `docs/invariants.md` CI bullet ("The headless `xcodebuild` flow is deliberately not a CI job until its open BUGS.md entry resolves" — replace with the new guarantee: CI runs the headless xcodebuild build after the suite, pinned by `CIWorkflowTests`).

Tests: extend `Tests/DrumPadAppTests/CIWorkflowTests.swift` with a pin following the existing `testBuildThenTestRunSteps` pattern — a `run:` code line contains `xcodebuild`, `-project DrumPad.xcodeproj`, `-scheme DrumPad`, and `CODE_SIGNING_ALLOWED=NO`, and appears AFTER the `swift test` `run:` line (the app-project build is a second gate, not a replacement for the declared check). Keep the existing pins untouched.

**Files touched.** `.github/workflows/ci.yml`, `Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Pushing to `main` or opening a pull request runs `swift build`, then `swift test`, then the headless `xcodebuild` build, in that order, on the single macOS job; a change that breaks the Xcode project (e.g. removing the shared scheme or a synchronized-group source) marks the commit red on GitHub, while the in-repo artifact is only the workflow file.
2. `swift test` stays green and `CIWorkflowTests` gains a pin that fails if the `xcodebuild` step is deleted, if any of `-project DrumPad.xcodeproj`, `-scheme DrumPad`, or `CODE_SIGNING_ALLOWED=NO` is removed from it, or if it is moved before the `swift test` step; deleting the workflow file or moving the runner off macOS still fails the existing pins.
3. The workflow's step command is exactly the command documented in `docs/ios-app.md` (same project, scheme, destination, and `CODE_SIGNING_ALLOWED=NO` flag), so the docs and CI cannot drift; the ci.yml header comment and the docs/invariants.md CI bullet no longer claim the flow is absent from CI.
4. Nothing else changes: `Package.swift`, `Sources/`, the Xcode project, and every pre-existing test are untouched apart from the `CIWorkflowTests` addition.

**Plausible-bug guard.** The realistic failures are a pin that matches `xcodebuild` inside a comment (the existing `codeLines` filter excludes `#` lines — reuse it, do not reinvent) and an ordering pin that passes when the step is merely present somewhere (assert the index is strictly greater than the `swift test` run-line index, as `testBuildThenTestRunSteps` does for build-before-test).

**Implementation correction (2026-12-11, feature role).** The plan's premise "the documented command exits 0" held when written but broke after 7240ec8f merged: `AVAudioEngine.outputLatency` does not exist in ANY SDK (including iOS 27.2 — the member is `AVAudioSession.outputLatency`, `API_UNAVAILABLE(macos)`), so the `#if os(iOS)` override failed to compile for iOS. This run also changed `Sources/DrumPadApp/AudioPlayback.swift` (two lines inside the existing guard: `AVAudioSession.sharedInstance().outputLatency`) and the latency bullet in `docs/invariants.md`, so the new CI step lands green; verified exit 0 with `** BUILD SUCCEEDED **` on this tree.

### Strike-to-sound latency is invisible: PLAN.md's M1 exit ("latency measured <25 ms over USB") and §12 criterion 5 ("no perceptible latency") have no in-app measurement path, while `AVAudioEngine.outputLatency` sits unread (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Surface the audio engine's output latency as a grown-ups-sheet read-out, so the user with the real SMC-PAD and iPad can check the M1/§12 latency criteria on hardware instead of guessing. Measured 2026-12-11 on main's tip, before this plan was implemented: `grep -rn "outputLatency\|inputLatency\|preferredIOBufferDuration" Sources Tests` returns nothing; `grep -in latency PLANS-DONE.md BUGS-FIXED.md` matches nothing; no Planned entry covers it. Scope note: the read-out covers the app-measurable half of strike-to-sound latency (engine output); BLE transport latency (~10–30 ms, hardware-bound per PLAN.md §13) is not measurable in-app and stays out of scope — one theme, the engine read-out.

**Approach.** Follow the sheet's existing read-out pattern exactly (`ReadoutRow` + a pure static wording function pinned by `GrownUpsSheetWordingTests`, like `controllerRow(name:)` / `bluetoothBlockerRow(_:)`):

1. `Sources/DrumPadApp/AudioPlayback.swift`: add `var outputLatencyMilliseconds: Int? { nil }` to the `PadAudio` protocol via the existing `extension PadAudio` default (same shape as the `replace(pad:samples:)` default), so `SilentAudio` and every test fake keep compiling untouched. Override in `AudioPlayback`: read-through to `engine.outputLatency`, returning `nil` unless `isRunning` and the value is > 0 seconds, else `Int((engine.outputLatency * 1000).rounded())`. The `isRunning` guard means a stopped engine (interruption, backgrounding, degraded launch) reports no latency instead of a stale number — the row simply disappears, same read-out contract as the Bluetooth blocker row ("a connected session is working: never second-guess it"). Implementation correction (2026-12-11, feature role): the override is guarded `#if os(iOS)` — `AVAudioEngine.outputLatency` has no macOS API (verified against the macOS SDK header); other platforms keep the protocol's nil default.
2. `Sources/DrumPadApp/AppState.swift`: one computed passthrough `var audioLatencyMilliseconds: Int? { audio.outputLatencyMilliseconds }` beside the `audio` property. Computed (not a published mirror) because the sheet renders fresh each time it opens and re-renders on any published change; latency drift between renders is acceptable for a diagnostic row, and a mirror would need refresh wiring at four engine-swap sites (`onEngineStarted`, `retryAudio`, `restartAudioIfStopped`, `handleAudioRestartSuccess`) for no user-visible gain.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: new pure static `static func latencyRow(_ milliseconds: Int?) -> String?` — `"Audio latency: \(milliseconds) ms"` for a positive value, `nil` otherwise — and one `ReadoutRow(text: Self.latencyRow(appState.audioLatencyMilliseconds))` in the **About** section (after `Text(appState.appVersion)`), beside the kit name and version. Read-only and tap-free: the same harmlessness class as the activity log, so a child mashing pads cannot reach it.
4. Tests: `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` pins the wording static (`latencyRow(12) == "Audio latency: 12 ms"`, `latencyRow(nil) == nil`, `latencyRow(0) == nil`); `Tests/DrumPadAppTests/AudioPlaybackTests.swift` pins the seam contract that is host-pinnable — `outputLatencyMilliseconds` is `nil` before `start()` (the `isRunning` guard) and on `SilentAudio`; a new AppState-level test with a fake `PadAudio` reporting a fixed latency asserts the row text flows through `AppState.audioLatencyMilliseconds` (the fake is defined in the test file, following the existing fake-seam precedent). The positive-value path of the real `AVAudioEngine.outputLatency` is render/hardware-bound and not pinnable on the test host — the fix record carries a `real-run-needed` validation gap, like the retrigger-choke pin.
5. `docs/invariants.md`: in the "Audio seam (app-target playback, plan part 3/5)" section, a bullet pinning the guarantee: `PadAudio.outputLatencyMilliseconds` defaults to `nil`; `AudioPlayback` reports the engine's output latency in whole milliseconds only while the engine is running and positive; the grown-ups About section renders it through `GrownUpsSheet.latencyRow` and shows nothing when the value is `nil`.

**Files touched.** Sources/DrumPadApp/AudioPlayback.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/GrownUpsSheet.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, Tests/DrumPadAppTests/AudioPlaybackTests.swift, Tests/DrumPadAppTests/AppStateTests.swift (or the nearest existing AppState test file), docs/invariants.md.

**Acceptance criteria.**

1. With the audio engine running and reporting positive output latency, opening the grown-ups sheet's About section shows a row "Audio latency: N ms" where N is the engine's output latency in whole milliseconds (rounded); with the engine stopped, degraded, or the backend silent (tests, previews), no such row renders.
2. `GrownUpsSheetWordingTests` pins `latencyRow`: 12 → "Audio latency: 12 ms"; nil and 0 → nil. The wording is the contract; a quiet copy edit that changes it fails the suite.
3. A fake `PadAudio` reporting 7 ms flows through `AppState.audioLatencyMilliseconds` to exactly "Audio latency: 7 ms"; the default `SilentAudio` yields nil and no row.
4. `AudioPlayback.outputLatencyMilliseconds` is nil before `start()`; the existing `swift test` suite stays green with every pre-existing test untouched apart from the additions above.
5. docs/invariants.md's Audio-seam section names the guarantee and its pinning tests.

**Plausible-bug guard.** The realistic failure is a units/scale slip — reporting seconds as milliseconds ("Audio latency: 0 ms" for a 5 ms engine) or forgetting the `isRunning` guard so a stopped engine shows a stale number; criterion 1's whole-milliseconds wording and criterion 3's fake-latency pin (a fake that would expose a ×1000 error only if the passthrough re-scaled) exist for that reason, and the implementer should confirm the fake's value reaches the row verbatim.

### The repo has no CI: nothing on GitHub runs the test suite — the remote is github.com/znation/drumpadapp yet no `.github/` directory exists, so a broken build or test regression is caught only on someone's machine (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Add a GitHub Actions workflow that runs the project's declared checks on every
push to `main` and every pull request, so a red build or failing test shows up on GitHub
instead of only in a local `swift build`, and the team's ci role has a real workflow to run.

**Measured starting point.** The repo root has no `.github/` directory (`ls -a`),
`git log --all -- .github` is empty, and the remote is
`https://github.com/znation/drumpadapp.git`. No Planned entry and no PLANS-DONE.md entry
mentions a workflow (grep "GitHub Actions\|workflow" matches only the ci-role notes about
test fixes).

**Approach.**

1. New `.github/workflows/ci.yml`: one job, runner `macos-latest`, triggered by `push`
   (branch `main`) and `pull_request`; steps: `actions/checkout`, then
   `swift --version`, `swift build`, `swift test` (the declared check plus the suite, in
   that order). No third-party actions beyond checkout. No `xcodebuild` job: the
   documented headless xcodebuild flow carries an open BUGS.md entry ("The documented
   headless Xcode build fails"), so a job pinned to it would be red on arrival — it is
   out of scope until that entry resolves.
2. New `Tests/DrumPadAppTests/CIWorkflowTests.swift`, following the existing manifest-pin
   pattern (`ShippingManifestTests`/`SourceImportManifestTests`: walk up from `#filePath`
   to the repo root, read the file as text — the workflow's commands are the contract, so
   no YAML parser or dependency is needed): pin that `.github/workflows/ci.yml` exists,
   names a macOS runner, contains `swift build` and `swift test` as run steps, and
   triggers on both `push` to `main` and `pull_request`.
3. `docs/invariants.md`: add a bullet beside the `SourceImportManifestTests` pin (the
   RootView + GrownUpsSheet + DrumPadApp + AppStateLaunch section) stating the guarantee:
   CI runs `swift build` then `swift test` on macOS on every push to `main` and every pull
   request; pinned by `CIWorkflowTests`.

**Files touched.** new `.github/workflows/ci.yml`, new
`Tests/DrumPadAppTests/CIWorkflowTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Pushing to `main` or opening a pull request on GitHub runs the workflow; a failing
   `swift build` or `swift test` marks the commit red there (observable on GitHub; the
   workflow file is the only in-repo artifact).
2. `swift test` stays green and includes `CIWorkflowTests`; deleting
   `.github/workflows/ci.yml`, or removing either the `swift build` or `swift test` step,
   or moving the runner off macOS, fails `CIWorkflowTests`.
3. The workflow runs exactly the project's declared check and the suite, in the order the
   local toolchain runs them (`swift build` then `swift test`), and both are green on the
   implementer's machine before the workflow is pushed (the implementer confirms this with
   a local run; the plan role measured neither as a baseline).
4. Nothing else changes: `Package.swift`, `Sources/`, and every existing test are
   untouched — the diff is the workflow file, the pin test, and the invariants bullet.

**Plausible-bug guard.** The realistic failures are a pin test that passes on drift it
should catch (e.g. matching `swift build` inside a comment while the run step is gone) and
a workflow YAML that GitHub rejects only on push — the implementer should eyeball the
YAML's indentation and key names against the Actions schema, and the pin test should
assert against the step command lines specifically, not loose substrings anywhere in the
file.

### The test targets carry 55 Swift-6 concurrency warnings a plain build hides: both test targets build warning-free under `-strict-concurrency=complete` and the flag is pinned in Package.swift (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Measured 2026-12-11 on main's tip: `swift build --build-tests -Xswiftc -strict-concurrency=complete` exits 0 and emits warnings originating in `Tests/` that a plain build hides; every one is an error under Swift 6 language mode. Amended at implementation: the count had drifted from 55 to 72 — 58 in `Tests/DrumPadAppTests` (GrownUpsSheetWordingTests 25, RootViewStatusTests 13, PrivacyPromiseWordingTests 8, AppStateLaunchTests 12) plus 14 new ones in `Tests/DrumPadCoreTests` (global `let` fixtures holding DrumPadCore's non-Sendable `MIDIEndpointInfo`, introduced by merges after planning), and AppStateLaunchTests carried one extra class: `RunLoop.main.run(until:)` unavailable from an async context. The prod-side warnings belong to the pending sibling plan "…DrumPadCore and DrumPadApp build warning-free…" and are out of scope here.

**Approach.** Test-only isolation/message fixes plus a manifest pin; no product code changes.

1. Annotate the `GrownUpsSheetWordingTests` and `RootViewStatusTests` classes with `@MainActor` (the shape `AppStateLaunchTests` already uses). Test bodies, assertions and expected strings stay untouched.
2. `PrivacyPromiseWordingTests`: `@MainActor` on the class, and bind each pinned static to a local `let` before the `XCTAssertEqual` (the autoclosure stays nonisolated across the XCTest module boundary, so the local binding — not the annotation alone — is what clears those 8).
3. `AppStateLaunchTests`: make the optional interpolations explicit by wrapping each in `String(describing:)` (verified to reproduce the `Optional(…)` rendering exactly), and wrap the `RunLoop.main.run(until:)` spin in a synchronous private helper (identical behavior; the call is unavailable directly in an `async` context).
4. `Tests/DrumPadCoreTests/ConnectionTrackerTests.swift` and `EndpointNoteStoreTests.swift`: `@preconcurrency @testable import DrumPadCore` — the compiler-suggested suppression for the global-fixture Sendable warnings (drift that appeared after planning; test-only).
5. `Package.swift`: add `swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]` to both `.testTarget`s. The pending prod sibling plan pins the same flag on the two prod targets through the same mechanism.
6. Pin test: new `StrictConcurrencyManifestTests` in `Tests/DrumPadAppTests`, following `ShippingManifestTests`' `#filePath` → `URL(fileURLWithPath:)` repo-file pattern: read `Package.swift` and assert both test targets' declarations carry `-strict-concurrency=complete`.
7. docs/invariants.md: beside the `ShippingManifestTests` / `SourceImportManifestTests` pins, a bullet pinning the test-target flag to `StrictConcurrencyManifestTests`.

**Files touched.** Package.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, Tests/DrumPadAppTests/RootViewStatusTests.swift, Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift, Tests/DrumPadAppTests/AppStateLaunchTests.swift, Tests/DrumPadAppTests/StrictConcurrencyManifestTests.swift (new), Tests/DrumPadAppTests/PackageSettingsTests.swift (existing — its inverse "test targets stay unflagged" pin was removed and the flag count raised to four), Tests/DrumPadCoreTests/ConnectionTrackerTests.swift, Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift, docs/invariants.md.

**Acceptance criteria** (all met 2026-12-11).

1. `swift build --build-tests` emits no warning whose location names a file under `Tests/`.
2. `swift test` passes; every wording assertion and expected string in the wording test files is byte-identical to before — only class annotations, local bindings and message construction change.
3. Given a `Package.swift` in which either test target's declaration lacks `-strict-concurrency=complete`, `StrictConcurrencyManifestTests` fails (demonstrated: flag removed from the DrumPadAppTests target, the test failed quoting the declaration, flag restored).
4. The `XCTFail` message texts in `AppStateLaunchTests` are unchanged (`String(describing:)` reproduces the `Optional(…)` rendering — verified equal on `.success`/`.failure`/`nil` optionals).
5. docs/invariants.md names the new pin and its test.

**Plausible-bug guard.** The realistic failure here is the declaration slicer in `StrictConcurrencyManifestTests` grabbing the wrong span — e.g. a search starting at the match itself would find the current occurrence instead of the next target — which criterion 3's remove-the-flag demonstration catches (a wrong span would still report the flag present). A `String(describing:)` that changed the emitted failure text would fail criterion 4; the rendering was verified equal before the edit.

### The production build carries its two Swift-6 concurrency errors invisibly: DrumPadCore and DrumPadApp build warning-free under `-strict-concurrency=complete`, and the flag is pinned in Package.swift (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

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

### A failed MIDI link start says so: the Connection section reports a refused CoreMIDI client/port and retries on foreground (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `MIDILink.start()` (Sources/DrumPadApp/MIDILink.swift) swallows both of its failure paths — a refused client creation and a refused input-port creation each just `return`, leaving the link inert; the method's doc comment states the design: "failures leave the link inert (the app still runs — the dot simply stays disconnected)". The user then sees the same zero-signal state as every connection problem — "Disconnected — Listening for pads… 0/16" forever, with nothing in the grown-ups sheet naming the cause — the swallow class this project has been eliminating (launch audio-degradation note, capture-failure row, restart-failure hook). This plan makes a MIDI link start failure observable and recoverable: the Connection section says why no controller can connect, and a foreground return retries the link so a transient system refusal recovers without an app restart.

**Approach.** Follow the established hook/flag/row pattern (`AudioInterruptionRecovery.onRestartFailure`, `AppState.audioDegraded`, `GrownUpsSheet.captureFailedRow`):

1. `MIDILink`: add `var onStartFailure: (@MainActor (Int) -> Void)?` (default nil) carrying the refused call's `OSStatus`, and a public read-only `var isLive: Bool { client != 0 }`. Fire the hook with the failing status in both failure paths of `start()` before returning (`start()` is already `@MainActor`, so the call is synchronous); update `start()`'s doc comment so it no longer claims the failure is signal-free.
2. `AppState`: add `@Published private(set) var midiStartFailed: Bool = false` beside `audioDegraded`, `func noteMIDIStartFailure()` (sets it; idempotent — the hook fires on every failed attempt), an internal `var midiRetry: (() -> Bool)?`, and `func retryMIDILink()`: a no-op unless the flag is set; when the retry closure returns true (the link is live again) the flag clears.
3. `DrumPadApp.swift` launch wiring: set `link.onStartFailure = { _ in state.noteMIDIStartFailure() }` and `state.midiRetry = { link.start(); return link.isLive }` BEFORE `link.start()` so a launch-time refusal is caught; `AppStateLaunch.sceneBecameActive()` gains `if state.midiStartFailed { state.retryMIDILink() }` beside its audio retry. `start()` stays idempotent (`guard client == 0`, and both failure paths leave the client ref at 0), so a successful link is never disturbed by the retry.
4. `GrownUpsSheet`: `static func midiStartFailedRow(midiStartFailed: Bool) -> String?` returning the exact pinned wording `"DrumPad could not start its MIDI system, so no controller can connect. DrumPad retries on the next foreground return."` when raised, nil otherwise; the Connection section renders it through `ReadoutRow` directly after the controller row and above the Bluetooth blocker row (root cause first).
5. Tests: `MIDILinkStartTests` — new `testClientCreationFailureFiresTheStartFailureHookWithTheClientStatus` and `testPortCreationFailureFiresTheStartFailureHookWithThePortStatus` on the existing recorder fake (the existing failure tests' assertions stay unmodified), plus `testIsLiveIsFalseAfterAFailedStartAndTrueAfterASuccessfulOne`. `AppStateLaunchTests` — `testSceneBecameActiveRetriesAMIDILinkThatFailedToStart`: extract the state from `launch.result`, then (a) `noteMIDIStartFailure()` + `midiRetry = { true }` + `sceneBecameActive()` clears the flag; (b) the flag set again with `midiRetry = { false }` survives the transition; (c) `retryMIDILink()` with the flag unset never calls the closure. `GrownUpsSheetWordingTests` — `testMIDIStartFailedRowOnlyWhenFlagRaised` pins the exact wording. The hook-wired-before-`start()` ordering is verified by reading the launch task (host tests inject no failing CoreMIDI backend), matching the read-verified scenePhase-glue pattern.
6. docs/invariants.md: the MIDILink section's "failures leave the link inert … the dot simply stays disconnected" bullet gains the report-and-retry guarantee naming the tests; the RootView + GrownUpsSheet + DrumPadApp section's Connection bullets gain the new row (renders only while the flag is raised, above the Bluetooth blocker row).

**Files touched.** Sources/DrumPadApp/MIDILink.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/DrumPadApp.swift, Sources/DrumPadApp/GrownUpsSheet.swift, Tests/DrumPadAppTests/MIDILinkStartTests.swift, Tests/DrumPadAppTests/AppStateLaunchTests.swift, Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. Given a fake backend that refuses client creation, `MIDILink.start()` fires `onStartFailure` once with that status and `isLive` reads false; given a refused port creation, the same with the port status, while the existing dispose-and-retryable guarantees hold unchanged; given both calls succeed, `isLive` reads true and the hook never fires.
2. Given `midiStartFailed` set and a retry closure returning true, `sceneBecameActive()` clears the flag; given the closure returns false, the flag stays set; given the flag is unset, the retry closure is never called.
3. Given the flag raised, the grown-ups sheet's Connection section shows the exact pinned wording above the Bluetooth blocker row; given it is not raised, no row renders and the existing Connection rows are unchanged.
4. A launch whose backend refuses creation reaches the flag through the hook wired before `start()` — verified by reading the launch task; the flag-setting and retry behavior themselves are pinned by criteria 1–2.
5. `swift build` and `swift test` pass; docs/invariants.md names the new guarantee and its pinning tests.

### docs/licenses.md's zero-third-party import list is stale and nothing pins it: refresh §3 and pin the Sources import allowlist with a test (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `docs/licenses.md` §3 ("UI chrome — Apple system frameworks only") states the complete
set of non-`DrumPadCore` imports across `Sources/` is "Foundation, AVFoundation, CoreMIDI,
SwiftUI, UIKit, and CoreHaptics", and its header says "Verified against main 2026-12-09; every
command below was run at that tip." The tree has moved since: `Sources/DrumPadApp/BluetoothStatus.swift`
imports `CoreBluetooth`, and `AppState.swift`, `AudioBringUp.swift`, and `MIDIDiagnostics.swift`
import `os` (verified 2026-12-11: `grep -rh '^import' Sources/ | sort | uniq -c` shows
Foundation 32, DrumPadCore 7, AVFoundation 5, os 3, CoreBluetooth 1, CoreHaptics 1, CoreMIDI 1,
SwiftUI 3, UIKit 1). The doc's own quoted verification command therefore now prints modules the
prose does not list, so the provenance record a reviewer is told to check "against the tree with
the commands quoted here" self-contradicts. Nothing detects this class of drift: `ShippingManifestTests`
(Tests/DrumPadAppTests/ShippingManifestTests.swift) parses only the two plists; grep over Tests
finds no import-scanning test. No open or archived entry covers the import list (grep
PLANS-DONE.md/BUGS-FIXED.md for "licenses" finds only the completed 2026-12-09 licenses-pass plan).

**Approach.** Two parts, one theme — make the license record true and make its drift fail the
project's check:

1. **Pin the allowlist with a test.** New file
   `Tests/DrumPadAppTests/SourceImportManifestTests.swift`, host-side pure Foundation like
   `ShippingManifestTests` (same repo-root-walks-up-from-`#filePath` pattern). It collects every
   `import` line under `Sources/` (both targets) and compares the module-name set against the
   fixed allowlist `Foundation, AVFoundation, CoreBluetooth, CoreHaptics, CoreMIDI, SwiftUI, os, UIKit, DrumPadCore` (i.e. exactly the set above — `os` included, it is Apple's unified-logging
   framework). Keep the comparison in a small static helper that takes file-name→content and
   returns unexpected/missing module names, so the comparison itself is pinned by a test that
   feeds synthetic content (e.g. a line `import ThirdPartyKit` is reported unexpected; a missing
   allowlisted module is reported missing) without touching `Sources/`. On real drift the test's
   failure message must name the offending modules, not just fail.
2. **Refresh the doc.** In `docs/licenses.md`: add `CoreBluetooth` and `os` to the §3 expected
   list, and re-run every quoted verification command in the file (§1 audio-file grep, §3 import
   grep, §4 `.package(` grep) against the current tree, updating the "Verified against main …"
   date line to the date the commands actually pass. If any other section's prose no longer matches
   what its command prints, correct the prose only — do not widen the allowlist beyond the
   modules the tree actually imports.

In the same change, extend the `docs/invariants.md` section that pins `ShippingManifestTests`
(the shipping-manifest pinning section, grep "ShippingManifestTests") so it also names
`SourceImportManifestTests` and the guarantee: no module outside the allowlist is imported
anywhere under `Sources/`.

**Files touched.** `Tests/DrumPadAppTests/SourceImportManifestTests.swift` (new),
`docs/licenses.md`, `docs/invariants.md`. No production code changes.

**Acceptance criteria.**
- Given the current `Sources/` tree, `swift test` passes the new test: the set of imported module
  names equals the allowlist exactly (a run of the project's check, observed, not counted).
- Given synthetic content containing `import ThirdPartyKit` where the allowlist does not include
  it, the comparison helper reports `ThirdPartyKit` as unexpected — pinned by a test that feeds
  that synthetic input and asserts the reported name; likewise a dropped allowlisted module is
  reported missing. A plausible bug this catches: comparing sorted strings against an unsorted
  allowlist (off-by-set), or reading only `Sources/DrumPadApp` and missing a `DrumPadCore`
  import — the synthetic-input tests fail on both.
- `docs/licenses.md` §3's expected list, plus `import DrumPadCore`, equals exactly the output of
  the §3 quoted command `grep -rh '^import' Sources/ | sort -u` on the merged tree, and the
  file's verification-date line names a tip where all quoted commands were run and pass.
- `docs/invariants.md`'s shipping-manifest pinning section names `SourceImportManifestTests`.

### A "Test all pads" sweep never starts under a held pad: the toggle also refuses a pending long-press (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** Close the last bleed path between the grown-ups sweep and a child's recording. Today `AppState.toggleTestSweep()` refuses to start a sweep only while a recording is already armed (`recordingPad != nil`), but a long-press spends its first 0.6 s as a *pending candidate* (`RecordingSession.candidatePad`) during which `recordingPad` is nil. If a grown-up taps "Test all pads" inside that window, the sweep starts; the next tick crosses the threshold, the gesture arms, and the running sweep keeps playing pads into the open mic — the child's recording captures the sweep's sounds, exactly what the invariant "a sweep never bleeds into a child's recording" promises cannot happen. The counterpart direction (a record press ends an in-flight sweep, `AppState.recordPress` → `stopTestSweep()`) already landed; this is the missing half.

**Approach.** Expose the pending candidate as a read-only and extend the toggle's guard — no new state, no behavior change for any other path:

1. `RecordingSession` (Sources/DrumPadCore/RecordingSession.swift): add a read-only `pendingPad: Int?` returning `candidatePad` (it is only non-nil while `.idle` with a held candidate; `padUp` and the arming tick already clear it, so no staleness). Pin it in Tests/DrumPadCoreTests/RecordingSessionTests.swift: nil when idle with no gesture, the pad index while a candidate is held, nil after `tick` arms the recording, nil after `padUp` cancels.
2. `PadSession` (Sources/DrumPadCore/PadSession.swift): add a public read-only `pendingRecordPad: Int?` delegating to `recording.pendingPad`, beside the existing `recordingPad` read-out.
3. `AppState.toggleTestSweep()` (Sources/DrumPadApp/AppState.swift): extend the existing guard to `guard recordingPad == nil, session.pendingRecordPad == nil else { return }` — a sweep must never start under a press that is about to arm. Update the method's doc comment ("ignored while a recording gesture is armed" → armed or pending).
4. Tests/DrumPadAppTests/AppStateTestSweepTests.swift: new `testToggleTestSweepIsIgnoredWhileLongPressIsPending` — with the `ArmedTestMic` pattern and `testSweepInterval: 0.001`: `recordPress(pad: 3)` at clock 0 (below `RecordingSession.longPressThreshold`, gesture pending, `recordingPad` nil), then `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false; advancing the clock to the threshold and ticking then arms the recording (`recordingPad == 3`) with the sweep still refused. A dropped guard fails on the `calls` assertion. Also extend the existing armed-guard test's comment only if the wording needs it — no existing assertion changes.
5. docs/invariants.md: in the grown-ups sheet sweep bullet ("The toggle is ignored while a recording gesture is armed (`recordingPad != nil`)…"), widen to "while a record gesture is armed or pending (a held long-press below the 0.6 s threshold)", naming the new test; the record-gesture section near `testRecordPressEndsAnInFlightSweep` gains the matching sentence that the toggle refuses a pending candidate too.

**Files touched.** Sources/DrumPadCore/RecordingSession.swift, Sources/DrumPadCore/PadSession.swift, Sources/DrumPadApp/AppState.swift, Tests/DrumPadCoreTests/RecordingSessionTests.swift, Tests/DrumPadAppTests/AppStateTestSweepTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. Given a held long-press below the 0.6 s threshold (pending candidate, `recordingPad` nil), `toggleTestSweep()` starts nothing: the audio seam records zero calls and `isTestSweeping` stays false; a subsequent tick at the threshold still arms the recording normally (`recordingPad` becomes the pad).
2. Given an armed recording, the existing refusal is unchanged (existing `testToggleTestSweepIsIgnoredWhileRecordingIsArmed` still passes unmodified).
3. Given no gesture in flight, `toggleTestSweep()` still starts a sweep (existing sweep tests pass unmodified).
4. `RecordingSession.pendingPad` reads nil with no gesture, the pad index while a candidate is held, and nil again after arming or cancel — pinned in RecordingSessionTests.
5. `swift build` and `swift test` pass; docs/invariants.md's sweep bullet describes the widened guard and names the pinning tests.

### The connection help sends grown-ups to a "Control" screen the app does not have: step 1 reworded to the real pairing flow (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `HowToConnectView.stepBluetoothPairing` (Sources/DrumPadApp/RootView.swift) reads
"1. Open Control in this app's Bluetooth MIDI pairing and pair your SMC-PAD there — not in iOS
Settings." There is no "Control" screen, view, or tab anywhere in the app: grep over
`Sources/DrumPadApp/` finds no such surface — the app's only UI is `RootView` (grid + top bar),
`GrownUpsSheet` (its seven sections), and `HowToConnectView` itself. The grown-up's very first
step for connecting the controller therefore points at UI that does not exist, while the promise
the step carries — pair inside the app, not in iOS Settings (README brief; PLAN.md §7 "connect
**inside the app**, not iOS Settings"; §13's Settings-pairing quirk) — is exactly right and is
the thing `PrivacyPromiseWordingTests.testConnectionHelpKeepsSettingsPairingWarning` guards.
The broken reference shipped with the first MIDI wiring (commit 3150c7d) and was pinned verbatim
by the wording-pin plan (PLANS-DONE.md "Privacy-promise wording"); no open or archived entry
fixes the wording itself. Steps 2 and 3 are accurate and stay untouched.

**Approach.** Reword only the `stepBluetoothPairing` static to drop the phantom "Control"
reference and keep the pairing promise at the level the repo already documents (docs/ios-app.md:
pair and connect from inside the app; never Settings-level pairing). Pin the exact new wording:

```
static let stepBluetoothPairing = "1. With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it in iOS Settings."
```

No view-structure change: `HowToConnectView.body` already renders the three statics in order.
Update the test pin to the new exact string, keeping its guard message's intent (the step must
still say the pairing happens inside the app and not in iOS Settings). Keep
`stepSettingsRecovery` and `stepUSBFallback` byte-identical.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. The grown-ups sheet's "How to connect" step 1 no longer names a screen the app does not
   have: `HowToConnectView.stepBluetoothPairing` equals the exact string pinned above, and
   grep for "Control" over the string returns nothing.
2. The pairing promise is not weakened: the new step still directs pairing from inside the app
   and still forbids iOS Settings pairing ("never pair it in iOS Settings");
   `testConnectionHelpKeepsSettingsPairingWarning` is updated to assert the new exact string
   for step 1 and still asserts steps 2 and 3 byte-identical to their current wording.
3. `docs/invariants.md`'s RootView + GrownUpsSheet + DrumPadApp section: the line describing
   the three step lines ("pair inside the app — 'not in iOS Settings' …") is updated so the
   quoted promise matches the shipped wording.
4. `swift build` and `swift test` pass.

### A corrupted saved remap says so: the grown-ups sheet reports the cleared bindings and points at auto-map (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When the app launches with corrupt persisted remap bindings, the
bindings are rejected and cleared silently: `AppState.remapBindingsRejectedAtLaunch`
is set (mirrored from `PadSession.remapBindingsRejectedAtLaunch`) and the
garbage bytes are overwritten at init, but no view ever reads the flag — the
grown-up's manual bindings vanish with zero signal, the only launch-time loss
in the app no read-out names (every other loss path — capture failure, stale
remap, auto-map shortfall, Bluetooth blocker — has one). This plan adds the
missing read-out row to the sheet's Remap section.

**Approach.** One static read-out function plus its `ReadoutRow` wiring, the
exact shape the section already uses (`remapShortfallRow`, `staleRemapRow`):

1. In `Sources/DrumPadApp/GrownUpsSheet.swift`, add
   `static func corruptRemapRow(rejectedAtLaunch: Bool) -> String?` — nil
   when the flag is false, otherwise the exact pinned wording:
   "Your saved remap was corrupted and cleared — the pads are back on
   auto-map. Hold \"Start remap\" to bind pads manually." (names the loss and
   the recovery, matching `staleRemapRow`'s contract; the recovery gesture
   name must match the sheet's own `remapRowTitle` output).
2. In the sheet body's Remap section, beside the existing shortfall and
   stale-remap `ReadoutRow`s, add
   `ReadoutRow(text: Self.corruptRemapRow(rejectedAtLaunch: appState.remapBindingsRejectedAtLaunch))`.
   The flag is a `let` fixed at launch, so the row shows for the whole
   session after a corrupt load — by design: it is a launch-time read-out of
   a fact that stays true (the bindings were cleared; a later rebind does not
   un-corrupt the launch). No AppState change, no new state, no gesture.
3. Tests: add `testCorruptRemapRowOnlyWhenFlagRaised` to
   `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, pinning the exact
   wording and the nil-when-false case (the existing `testStaleRemapRowOnlyWhenFlagRaised`
   is the shape). The flag itself is already pinned by
   `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch` in
   `Tests/DrumPadAppTests/AppStateRemapTests.swift` — leave it unmodified.
4. `docs/invariants.md`: extend the RootView + GrownUpsSheet section's
   read-out list with the new row and its pinning test.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a launch whose `RemapStore` held bytes that fail
   `RemapPersistence.decodeBindingData` validation, opening the grown-ups
   sheet shows the pinned "Your saved remap was corrupted and cleared — …"
   row in the Remap section; given a clean or never-remapped launch, the row
   is absent. Pinned by the new `GrownUpsSheetWordingTests` case (wording is
   the contract) and the existing `testCorruptSavedBindingsAreRejectedAndClearedAtLaunch`
   (flag) unmodified.
2. The row is read-only: no gesture, nothing persisted, and the sheet's
   existing rows and long-press gates behave exactly as before (existing
   `GrownUpsSheetWordingTests` and `AppStateRemapTests` pass unmodified).
3. `docs/invariants.md`'s GrownUpsSheet section names the new row and its
   pinning test.
4. `swift build` and `swift test` pass.

### A recording that never started says so: a thrown `mic.start()` raises the grown-ups failed-recording row (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `RecordingGesture.handle`'s `.recordingStarted` case (Sources/DrumPadApp/RecordingGesture.swift)
catches a throwing `mic.start()` and ends the gesture — no commit, but also no
`onCaptureFailure()`: `AppState.lastCaptureFailed` stays false, and the grown-ups sheet's
failed-recording row (`GrownUpsSheet.captureFailedRow(captureFailed:)`) stays hidden. The
child held the pad, spoke, and nothing recorded; the pad silently keeps its kit sound and
the grown-up gets zero signal. The two adjacent recording-loss paths — a thrown `mic.stop()`
and a pool-rejected buffer — were made reportable by the robustness role 2026-12-11
(commit 89d452c); the start path is the last silent one. The done plan "A failed recording
says so" (PLANS-DONE.md) scoped its surfacing to the thrown-finalization flag only, and no
open or archived entry covers the start path.

**Approach.** In the `.recordingStarted` catch, after ending the gesture
(`await handle(session.release(at: now()))`), call `onCaptureFailure()` — the same callback
the two adjacent paths use. No AppState or view change: the flag is `@Published private(set)`,
cleared when a new gesture arms (`onRecordingPadChange` with a non-nil pad, AppState.swift)
or a later recording commits, and the sheet row already reads it — its wording ("The last
recording didn't take — that pad still plays its original sound. Hold the pad again to try
once more.") fits a failed start exactly. Update the `.recordingStarted` line of `handle`'s
doc comment to say the failure is reported, not just ended.

**Files touched.** `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a mic backend whose `start()` throws, after a long-press that crosses the threshold:
   the gesture ends with no commit (`recordingPad == nil`, `mic.stop()` never called, pad
   keeps its kit sound — the existing pins in
   `testCaptureStartFailureEndsGestureWithoutCommit` keep passing) AND
   `AppState.lastCaptureFailed` is true, so the grown-ups sheet's Recordings section shows
   the failed-recording row (the row follows the flag exactly as the pinned stop-throw path
   does; no view change).
2. After that failure, arming a new record gesture clears the flag — the existing arm-time
   clearing applies to this path too (new assertion or sibling test in
   `AppStateRecordTests.swift`).
3. The intended-discard and abort paths still raise no flag: the existing pins
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure` and the too-short-discard
   test pass unmodified.
4. `docs/invariants.md`'s RecordingGesture section: the "A failed `mic.start()` ends the
   gesture with no commit" sentence gains the reporting guarantee and names the pinning
   test(s).
5. `swift build` and `swift test` pass.

### A silent recording never replaces a pad's sound: a near-silent capture is rejected and the failure says so (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `VoicePool.setOverride` peak-normalizes every committed recording to
full scale. A recording that captured only the room (a child holds a pad for
the 8 s auto-cap in a quiet room, or the mic path returns a near-silent
buffer) therefore has its noise floor amplified to ±1.0: the pad's kit sound
is replaced by a loud hiss blast at master volume — startling for a 4–6-year-old
and destructive of the pad's sound. An all-zero buffer is stored as-is today
(a silently dead pad), and a denormal peak is normalized cleanly but is still
silence. A near-silent capture should be **rejected** like the other corrupt
captures: the pad keeps its current sound, and the grown-ups sheet reports the
lost recording through the existing `lastCaptureFailed` read-out — the pinned
wording "The last recording didn't take — that pad still plays its original
sound. Hold the pad again to try once more." is exactly true of this case.
The gesture-side half landed 2026-12-11: `RecordingGesture.handle`'s
`.stopped` branch no longer swallows the `applyRecordingOverride` throw —
the existing rejections (oversized, non-finite) already raise
`lastCaptureFailed`, reported after the mirror republish so a newer armed
gesture's republish cannot wipe the flag. Still open in this plan: the
quiet-rejection guard in `VoicePool` above. One contract throughout: a
recording that did not land is reported.

**Approach.**

- `Sources/DrumPadCore/VoicePool.swift`:
  - New `static let quietPeakThreshold: Double = 0.01` (≈ −40 dBFS: room tone
    on an iPad mic sits well below it; a child's voice or strike sound at toy
    distance peaks far above it — the threshold separates "said something"
    from "silence" with wide margin on both sides).
  - New case `VoicePoolError.quietRecording(peak: Double)`.
  - In `setOverride`, after the non-finite guard and before normalization:
    compute the peak (the existing `reduce`), and throw
    `.quietRecording(peak:)` when `peak < quietPeakThreshold`. This subsumes
    the all-zeros store-as-is branch (peak 0 < threshold) — delete that
    branch; a silent buffer must never become an override. The Double-domain
    scaling stays (it is the normal path for every accepted buffer); its
    overflow rationale note gains a sentence that peaks below the threshold
    are now rejected first.
  - `Sources/DrumPadCore/PadErrors.swift`: a one-line `errorDescription` for
    `.quietRecording` naming the peak and the threshold, matching the file's
    existing style.
- `Sources/DrumPadApp/RecordingGesture.swift`: in `handle`'s `.stopped`
  branch, where `applyRecordingOverride` is called through `try?`, keep the
  throw-swallowing commit but call `onCaptureFailure()` when the commit
  throws (the gesture state is already ended — `AppState` sets
  `lastCaptureFailed = true` through the existing callback; a successful
  commit still clears it via `onOverrideCommit`). The `.tooShort` discard
  path stays untouched and silent by design — it never reaches the commit.
- `Sources/DrumPadApp/GrownUpsSheet.swift`: doc-comment update only —
  `captureFailedRow`'s doc says "a thrown mic finalization is the one capture
  loss the sheet can name"; after this change a rejected commit (quiet,
  oversized, non-finite) is named too. The pinned wording string is unchanged.
- Tests:
  - `Tests/DrumPadCoreTests/VoicePoolTests.swift`: rewrite
    `testSetOverrideWithAllZeroBufferStoresItAsIs` and
    `testSetOverrideNormalizesDenormalPeakWithoutOverflow` to expect
    `.quietRecording` throws with the pad's previous voice untouched (both
    buffers are silence); add `testSetOverrideThrowsQuietRecordingBelowThreshold`
    (peak 0.005 → throws, kit voice intact) and
    `testSetOverrideAcceptsBufferAtThreshold` (peak exactly 0.01 → accepted,
    normalized to 1.0 at the peak sample — the boundary is `<`, not `<=`).
  - `Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift`: pin the new
    `.quietRecording` description's wording.
  - `Tests/DrumPadAppTests/AppStateRecordTests.swift`: extend
    `testOversizedCaptureBufferEndsGestureWithoutCommit` (and the adjacent
    non-finite-capture test) to also assert `lastCaptureFailed == true` —
    the rejected-commit path now reports; add a quiet-capture test: mic
    `stopResult` a near-silent buffer (e.g. all zeros or peak 0.001), long
    press, release past the 0.5 s floor → gesture ends, `recordingPad` nil,
    `voiceIsOverride == false`, `audio.replaceCalls` empty,
    `lastCaptureFailed == true`, and the grown-ups sheet's Recordings section
    shows the pinned capture-failed row (`GrownUpsSheet.captureFailedRow`).
    A quiet-commit test must also pin that a subsequent successful recording
    on another pad clears the flag (the existing supersede rule).
- `docs/invariants.md`: the VoicePool section's normalization bullet gains
  the quiet-rejection guarantee (threshold, subsumed all-zeros case, pinned
  tests); the "PadSession record integration" section gains a sentence that a
  rejected commit raises the app-layer failure flag, naming the extended
  AppStateRecordTests pins.

**Files touched.** `Sources/DrumPadCore/VoicePool.swift`,
`Sources/DrumPadCore/PadErrors.swift`,
`Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift` (doc only),
`Tests/DrumPadCoreTests/VoicePoolTests.swift`,
`Tests/DrumPadCoreTests/PadErrorDescriptionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. `setOverride` with a buffer whose peak is below `quietPeakThreshold`
   (including an all-zero buffer) throws `.quietRecording(peak:)` and leaves
   the pad's previous voice untouched (`hasOverride` unchanged, kit sound
   plays); a buffer whose peak is at or above the threshold is normalized and
   installed exactly as before. Pinned by the new/rewritten VoicePoolTests.
2. Given a long-press recording whose mic finalization returns a near-silent
   buffer, after the release: the gesture ends, the pad does not hold an
   override (`voiceIsOverride == false`), the audio seam is never asked to
   replace or play, `AppState.lastCaptureFailed` is true, and the grown-ups
   sheet's Recordings section shows the pinned "The last recording didn't
   take…" row. Pinned by the new AppStateRecordTests case.
3. Any rejected commit — quiet, over-length, or non-finite — raises
   `lastCaptureFailed` the same way (the existing oversized/non-finite tests
   extended), while a later successful commit on any pad clears the flag
   again (existing supersede behavior unchanged).
4. A too-short discard stays silent: no flag, no read-out (existing
   `GrownUpsSheetWordingTests` and tooShort pins pass unmodified).
5. The `.quietRecording` description is a single line naming the peak and
   the accepted minimum, pinned by `PadErrorDescriptionTests`.
6. `swift build` and `swift test` pass.

### Rapid re-hits of one pad choke the previous sound: every strike sounds at once (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `AVAudioEnginePlayback.play(pad:gain:)` (Sources/DrumPadApp/AudioPlayback.swift)
schedules each strike's buffer with `options: []`, so hits on the same pad line up in that
pad's `AVAudioPlayerNode` queue and play back-to-back. A child mashing one pad — the most
natural 4–6-year-old behavior — hears delayed, stacked hits instead of one hit per strike,
and a committed 8-second recording makes it worst: re-hitting the pad queues another copy
behind up to 8 s of audio, so the second strike is inaudible for seconds. Every pad has its
own player node, so strikes on different pads are unaffected. The fix is the platform's
purpose-built retrigger option: schedule with `AVAudioPlayerNodeBufferOptions.interrupts`
("The buffer interrupts any buffer already playing" — macOS SDK header
AVAudioPlayerNode.h), the standard drum-machine retrigger semantics: the latest strike
chokes whatever that pad was playing and sounds immediately.

**Approach.**

- `Sources/DrumPadApp/AudioPlayback.swift`:
  - In `play(pad:gain:)`, change the `scheduleBuffer` call's `options: []` to
    `options: .interrupts`. Keep the `node.volume = ...` assignment before the schedule:
    with interrupts the previous buffer stops when the new one starts, so the gain applies
    to the new hit only.
  - Update the doc comments that promise the old behavior: the `AudioPlayback` type doc
    ("`play(pad:gain:)` sets that node's volume to the gain and schedules the buffer
    immediately") and `play`'s own doc gain the retrigger contract — a strike on a pad
    interrupts any buffer already playing on that pad's node; strikes on different pads
    still sound together (separate nodes).
- Tests — `Tests/DrumPadAppTests/AudioPlaybackTests.swift` (real-backend edge-contract
  style, matching the file's existing tests): add one case that hammers a single pad —
  repeated `play(pad:gain:)` on the same pad, interleaved with `replace(pad:samples:)` —
  and asserts every call completes without trapping and leaves the pad playable. The choke
  semantics themselves are render-bound: the test host cannot start the engine (the file's
  existing tests pin "started or not" no-trap behavior only), so the guarantee is pinned in
  `docs/invariants.md` with an explicit real-run gap — a real-iPad audition (rapid re-hits
  sound at strike time; re-hitting a pad mid-recording chokes the recording) is the only
  confirmation, recorded in the fix's Validation gap line.
- `docs/invariants.md`: the "Audio seam (app-target playback…)" section gains a bullet
  pinning the retrigger-choke guarantee (same-pad strike interrupts the pad's playing
  buffer via `.interrupts`; distinct pads independent), naming the new test and the
  real-run gap.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`,
`Tests/DrumPadAppTests/AudioPlaybackTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. On a real device, striking the same pad twice in quick succession sounds two distinct
   hits, each at its strike time — the second chokes the first; it never queues behind it.
   Re-hitting a pad mid-way through an 8 s session recording chokes the recording and plays
   the recording again from its start. (Render-bound: confirmed by real-run audition; the
   fix's Validation gap records this, per the repo's existing hardware-behavior pattern.)
2. Strikes on different pads still sound together — the change is per-node; no shared state
   is touched. The existing multi-pad pins pass unmodified
   (`testAudioPlaybackPreloadsAndPlaysWithoutHardware` plays pads 0 and 7).
3. Repeated `play`/`replace` calls on one pad against the real backend complete without
   trapping (new `AudioPlaybackTests` case, real-backend edge-contract style).
4. `docs/invariants.md`'s Audio seam section states the retrigger-choke guarantee and names
   the pinning test and the real-run gap.
5. `swift build` and `swift test` pass.

### A record press ends an in-flight "Test all pads" sweep (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The sweep guard is half-built: `AppState.toggleTestSweep` refuses to start a sweep
while a recording gesture is armed — its doc says "a sweep must never bleed into a child's
armed recording" — but the reverse direction is unguarded. `AppState.recordPress(pad:)` checks
only `learningPad`, so a long-press during a running sweep arms the gesture while
`runTestSweep` keeps playing pads through the speaker; the mic captures the sweep's kit sounds
and commits them as the pad's "recording", permanently replacing the kit sound for the session
with contamination the grown-up cannot see. A record press is the child's explicit intent; the
sweep is the grown-up's diagnostic and one tap restarts it — so a record press ends the sweep.
(Refusing the press instead would silence a core R5 feature for a diagnostic; ending the sweep
matches every other sweep-ending path: sheet dismissal and `.background`.)

**Approach.** One line plus its doc: in `recordPress(pad:)`, after the `learningPad` guard and
before `recording.press(pad:)`, call `stopTestSweep()` — synchronous task cancel, already
idempotent and a pinned no-op when idle. `runTestSweep`'s `Task.sleep` throws on cancellation,
the loop's `Task.isCancelled` check breaks, and the `defer` clears `isTestSweeping`. The sweep
ends even if the gesture itself is later refused inside `RecordingGesture` (mic not granted):
a long-press is an explicit interruption of the diagnostic, and the grown-up restarts it with
one tap — no permission-state read is added to the guard.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Ordering note.** Independent of both waiting entries: it edits `AppState.swift` (the waiting
AudioBringUp split moves the audio cluster, not `recordPress`) and appends to the same test
file and invariants bullet as the waiting sweep-background plan without touching either's
code — merges are append-only overlaps in the test file and one invariants sentence.

**Acceptance criteria.**

1. Given a sweep in flight (`testSweepInterval: 1.0`, first pad played), when
   `recordPress(pad: 3)` is awaited with a granted-permission armed mic (the harness pattern of
   `testToggleTestSweepIsIgnoredWhileRecordingIsArmed`: `ArmedTestMic`), the sweep ends and
   cannot resume: `isTestSweeping` reads false once the sweep task winds down (follow
   `testCancelTestSweepEndsItEarly`'s settle pattern), the record gesture is armed
   (`recordingPad == 3`), and the audio fake records fewer than `PadLayout.padRange.count`
   plays — the remaining pads never sound. New test in `AppStateTestSweepTests` (e.g.
   `testRecordPressEndsAnInFlightSweep`).
2. A record press with no sweep in flight is unchanged: the gesture arms exactly as today
   (`stopTestSweep()` is the pinned idle no-op, `testStopTestSweepIsANoOpWhenIdle` passes
   unmodified), and a press while learn mode is armed still ends before touching the sweep
   (the `learningPad` guard stays first).
3. `toggleTestSweep`'s existing recording guard, `runTestSweep`'s defer, sheet dismissal, and
   the `.background` path are untouched; existing sweep and record tests pass unmodified.
4. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section's sweep bullet and
   the AppState record-gesture bullets gain a sentence that a record press ends an in-flight
   sweep through `stopTestSweep()` — the counterpart of `toggleTestSweep`'s armed-recording
   guard — naming the new test as the pin.
5. `swift build` and `swift test` pass.

### Backgrounding ends an in-flight "Test all pads" sweep (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The "Test all pads" sweep is the only session-owned behavior that ignores the
scene lifecycle: a record gesture aborts on `.background` via `RecordAbort`, the sheet's
dismissal stops the sweep (RootView's `onDismiss` — "closing the sheet must not leave the
kit playing on its own"), and `ScreenAwakeRearm` re-arms on `.active`. Backgrounding does
not stop it. The app holds no background-audio entitlement: iOS suspends the app mid-sweep
and interrupts `AVAudioEngine`; the sweep's `Task` suspends with it, and on foreground
`AppStateLaunch.sceneBecameActive()` restarts the engine — and the suspended sweep resumes,
playing the remaining pads after the grown-up walked away from the iPad. The backgrounding
transition should end the sweep exactly as sheet dismissal does.

**Approach.** No AppState change: `stopTestSweep()` already cancels `testSweepTask`, is
idempotent, and is a pinned no-op when idle, and `runTestSweep`'s `defer` clears
`isTestSweeping` however the sweep ends.

- `DrumPadApp.swift`: a new private `ViewModifier` `SweepStop`, modeled exactly on
  `RecordAbort` — `if #available(macOS 14, iOS 17, *)` gate, `content.onChange(of:
  scenePhase)`, `guard newPhase == .background`, `guard case .success(let appState) =
  launch.result`, then `appState.stopTestSweep()` — a synchronous cancel, so no `Task`
  wrapper is needed. Attach it beside the existing modifiers on the `WindowGroup`'s root.
  `.inactive` (a Control Center pull) changes nothing — the same reading `RecordAbort`'s
  doc gives.
- No `.active` counterpart is needed: `Task.isCancelled` survives suspension, so a sweep
  cancelled at `.background` cannot resume at foreground — unlike the record gesture's
  `captureArmed` case, no state can outlive the transition.

**Files touched.** `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateTestSweepTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a sweep in flight, when the scene transitions to `.background`, the sweep ends
   and cannot resume: `isTestSweeping` is false, no further `play` calls occur, and the
   later `.active` transition (which restarts the engine) has nothing left to play. The
   host-side SwiftUI `scenePhase` glue has no test path (existing precedent: `RecordAbort`
   — AppStateRecordTests does not exercise the glue, "this pins the abort the handler
   performs"); the `.background` handler calling `AppState.stopTestSweep()` is verifiable
   by reading `DrumPadApp.swift`.
2. New test in `AppStateTestSweepTests` (e.g. `testStopTestSweepEndsAnInFlightSweep`):
   with `testSweepInterval: 1.0`, after the first pad plays, `state.stopTestSweep()`
   completes the sweep, clears `isTestSweeping`, and leaves fewer than
   `PadLayout.padRange.count` audio calls — pinning the exact method the backgrounding
   wiring calls. (`testCancelTestSweepEndsItEarly` cancels the `Task` directly and
   `testStopTestSweepIsANoOpWhenIdle` covers only the idle state; neither goes through
   `stopTestSweep()` on a running sweep.)
3. `stopTestSweep()` on an idle state stays a pinned no-op
   (`testStopTestSweepIsANoOpWhenIdle` passes unmodified), and sheet-dismissal behavior is
   unchanged (RootView's `onDismiss` untouched).
4. Below the macOS 14 / iOS 17 floor the modifier attaches nothing, matching `RecordAbort`'s
   availability fallback — the macOS host build is unaffected.
5. `docs/invariants.md`: the RootView + GrownUpsSheet + DrumPadApp section's sweep bullet
   (the one describing `toggleTestSweep`/`runTestSweep`) gains a sentence that the
   `.background` scene transition ends an in-flight sweep through the same
   `stopTestSweep()` call, naming the new test and the read-verify of the `DrumPadApp`
   wiring.
6. `swift build` and `swift test` pass.

### Split AppState's audio bring-up cluster into an AudioBringUp seam (planned 2026-12-11 by the organize role) — done 2026-12-11 by the feature role

**Goal.** `Sources/DrumPadApp/AppState.swift` is 852 lines — several times the project's median source file — and holds two responsibilities: session coordination (routing, strikes, recording gesture, remap, volume, MIDI lifecycle) and audio bring-up / degraded-recovery. The audio cluster has its own failure contract ("never silent": log the failing stage, flip `audioDegraded`, retry on foreground return), its own stored state (`audioRetry`), and its own docs, and the app-target already groups the rest of the audio machinery into sibling seams (`AudioSessionConfig.swift`, `AudioPlayback.swift`, `AudioInterruptionRecovery.swift`). Extract the cluster into `Sources/DrumPadApp/AudioBringUp.swift` so AppState is a coordinator again and the audio responsibility has one home.

**Ordering note.** This entry sits behind the in-flight M0 MIDI-diagnostics entry, which also edits `AppState.swift` (init parameter, `launch` wiring, `routeStrike`/`midiData` call sites). Claim assignment takes entries in order, so implementing this after that merge avoids the collision; anchors below are symbol-based — re-grep before editing.

**Approach.** Same extraction pattern as `RecordingGesture` (docs/invariants.md "RecordingGesture" section): the `@Published` mirror stays on the coordinator, the extracted class is wired via callback properties set at the END of `AppState.init` (self cannot be captured before full initialization).

- New `Sources/DrumPadApp/AudioBringUp.swift` — `final class AudioBringUp` (@MainActor), moved verbatim from AppState (bodies and doc comments unchanged):
  - `audioRetry` closure storage (becomes private to the seam);
  - `startEngine(audioSession:sampleRate:sessionConfigTimeout:interruptionRecovery:)`;
  - `holdAudioRetry(audioSession:sampleRate:sessionConfigTimeout:interruptionRecovery:)`;
  - `retryAudio()`;
  - `restartAudioIfStopped()`;
  - `handleAudioRestartFailure(_:)` and `logAudioFailure(stage:error:)` (private to the seam).
- Callbacks the seam needs from AppState, set as properties at the end of init (no `self` capture inside `startEngine`'s hooks):
  - `onDegradedChanged: (Bool) -> Void` — sets `@Published private(set) audioDegraded` (replaces the direct assignments in `retryAudio`/`restartAudioIfStopped`/`handleAudioRestartFailure`);
  - `onEngineStarted: (any AudioPlaying) -> Void` — assigns `state.audio` (replaces `audio = playback` in `startEngine`);
  - `onRecordGestureAbort: () async -> Void` — calls `state.abortRecordGesture()` (replaces the `[weak self]` capture in the `SystemAudioInterruptionRecovery.onInterruptionBegan` hook);
  - `onRecoveryRetained: (AudioInterruptionRecovering) -> Void` — sets AppState's `audioInterruptionRecovery` property at the point `startEngine` assigns it today (the property stays on AppState: `AudioInterruptionRecoveryTests` reads `state.audioInterruptionRecovery` to pin the retention);
  - `currentEngine: () -> (any AudioPlaying)?` — returns `state.audio` for `restartAudioIfStopped`'s `AudioPlaybackRestarting` cast;
  - `voiceBuffers: () -> [Int: [Float]]` — the `PadLayout.padRange` × `session.voiceBuffer(forPad:)` gather `startEngine` builds before `AudioPlayback` start.
- AppState keeps: the `@Published private(set) audioDegraded` mirror (RootView's `degradedAudioNote` and tests read it), the `audio` engine property, the `audioInterruptionRecovery` stored property, and four one-line forwarding methods — `startEngine`, `holdAudioRetry`, `retryAudio()`, `restartAudioIfStopped()` — with signatures byte-identical to today's. `launch`'s audio catch is unchanged (`state.audioDegraded = true; state.holdAudioRetry(...)` still resolve).

**Files touched.**
- `Sources/DrumPadApp/AudioBringUp.swift` — new
- `Sources/DrumPadApp/AppState.swift` — six methods + `audioRetry` storage out; seam property, end-of-init callback wiring, four forwarders in
- `docs/invariants.md` — the "Audio seam" and "Audio session seam" bullets that name `AppState.startEngine` / `retryAudio()` / `restartAudioIfStopped()` (~lines 832–847, 885–911) gain the owning type (`AudioBringUp`, reached through AppState's forwarders); coverage index gains `AudioBringUp.swift`
- Tests: none — criterion 1 pins that

**Acceptance criteria.**

1. `swift build` and `swift test` pass with zero test-file edits: `AppStateLaunchTests`, `RootViewStatusTests`, `AudioInterruptionRecoveryTests`, and `AppStateRecordTests` drive the four forwarders and the `audioDegraded` mirror exactly as today.
2. The bodies of `startEngine`, `holdAudioRetry`, `retryAudio`, `restartAudioIfStopped`, `handleAudioRestartFailure`, `logAudioFailure`, and the `audioRetry` storage exist only in `AudioBringUp.swift` (grep AppState.swift for each name finds only the forwarders/property, no bodies); `AppState.swift` is under 800 lines (measured 780 after the extraction; the 660 bound assumed the 852-line pre-M0 baseline — the M0 diagnostics merge grew the file to 864 before this extraction landed).
3. Degraded-state semantics unchanged, pinned by the unedited tests: a failed launch logs the stage, sets `audioDegraded`, and a foreground `retryAudio()` clears it on success; a failed `restartAudioIfStopped()` logs and flips the flag; a successful restart clears it.
4. No `project.pbxproj` edit is needed — `Sources/DrumPadApp` is a `PBXFileSystemSynchronizedRootGroup` (verified 2026-12-11 for `MicPermission.swift`).

**Implementation correction (2026-12-11, feature role).** The seam also stores an `isDegraded: () -> Bool` read callback beyond the listed six: `retryAudio`/`restartAudioIfStopped` guard on the degraded flag, and keeping AppState's `@Published` mirror as the single source of truth (the seam reads it through the callback) lets `launch`'s catch stay unchanged, as the approach requires.

### M0 capture path: every MIDI event and endpoint change also mirrors to the system log (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** PLAN.md M0's exit criterion — "Pad note port + note ranges identified on real hardware; quirks documented" — needs the user to capture the full event history from the real SMC-PAD across presets/banks, over BLE and USB. The merged Controller activity monitor (PLANS-DONE, 2026-12-09) shows only the newest 32 events, in-sheet, vanishing at relaunch — too small to document 16 presets' note ranges and not capturable to a file. `os_log` is the device-side capture path (Console.app / Xcode devices / `log collect`), and it stays on-device, so "Data Not Collected" still holds. Add a small diagnostics seam mirroring every decoded MIDI event — the same event set the activity monitor records — plus endpoint appearance/removal (the multi-port enumeration M0 must identify). The sheet monitor stays exactly as-is: live viewing versus a capturable record, two audiences, one event source.

**Approach.** Follow the injected-seam pattern `PadHaptics`/`SilentHaptics` already uses:

- New `Sources/DrumPadApp/MIDIDiagnostics.swift`:
  - `protocol MIDIDiagnostics` with three methods: `logEvent(endpointName: String, note: Int, velocity: Int, pad: Int?)`, `logEndpointAppeared(id: String, name: String)`, `logEndpointDisappeared(id: String)`.
  - `SilentMIDIDiagnostics` — no-op; the init default (tests, previews, haptics-less hosts).
  - `OSLogMIDIDiagnostics` — `os.Logger(subsystem: "com.drumpad.DrumPadApp", category: "MIDI")`, events at `.debug` and endpoint changes at `.info`, fields marked `privacy: .public` (note numbers and endpoint names are not user content). Wrapped in `if #available(macOS 14, iOS 17, *)` exactly like `AppState.logAudioFailure` — below that floor nothing is logged (same availability floor; keeps `swift build` green on the macOS 13 host).
- `Sources/DrumPadApp/AppState.swift`: new init parameter `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` after `haptics`; `launch` passes `OSLogMIDIDiagnostics()`. Wiring at the existing single points, no new routing logic:
  - `routeStrike(_:from:)` — right after the `midiLog.append(...)` call, mirroring the same endpoint-name/note/velocity/outcome-pad values into `midiDiagnostics.logEvent(...)`.
  - `midiEndpointAppeared(id:name:)` and `midiEndpointDisappeared(id:)` — one log call each after the session call.
  - The seam is non-throwing and never touches routing, playback, or the activity log.
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` gains `midiDiagnostics: MIDIDiagnostics = SilentMIDIDiagnostics()` and passes it through, like `haptics`.
- New `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — a `RecordingMIDIDiagnostics` fake capturing calls, driven through the live-MIDI seams (`midiData(endpointID:endpointName:bytes:)` and the endpoint lifecycle methods) the way `AppStateTests` and `MIDIActivityLogTests` drive them.

**Files touched.**
- `Sources/DrumPadApp/MIDIDiagnostics.swift` — new
- `Sources/DrumPadApp/AppState.swift` — init parameter, `launch` wiring, the three call sites
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` pass-through
- `Tests/DrumPadAppTests/MIDIDiagnosticsTests.swift` — new
- `docs/invariants.md` — bullet + coverage index

**Acceptance criteria.**

1. With discovery completed and a mapped strike fed through `midiData(endpointID:endpointName:bytes:)` with endpoint name "SMC-PAD", the fake's recorded events include one entry whose endpointName is "SMC-PAD", whose note and velocity are the fed values, and whose pad equals the pad the strike routed to — the same values `midiActivity.first` holds. Pinned in MIDIDiagnosticsTests (e.g. `testMIDIDataEventMirrorsToDiagnostics`).
2. `midiEndpointAppeared(id:name:)` records one appeared call with the given id and name, and `midiEndpointDisappeared(id:)` one disappeared call; an event fed after an endpoint disappears still logs its event (the seam does not depend on endpoint lifecycle state). Pinned in MIDIDiagnosticsTests.
3. Default construction (no `midiDiagnostics` argument) routes strikes with `SilentMIDIDiagnostics`: every existing AppState test passes unchanged — the seam adds no observable behavior beyond the calls it receives.
4. Verifiable by reading `MIDIDiagnostics.swift` against `AppState.logAudioFailure`: the `OSLogMIDIDiagnostics` body sits inside the `#available(macOS 14, iOS 17, *)` guard, and below it nothing is logged; no host-side os_log assertion is made (the fake pins the contract).
5. `docs/invariants.md`: the "RootView + GrownUpsSheet + DrumPadApp" section gains a bullet — every decoded MIDI event and every endpoint appearance/removal mirrors to os_log (subsystem `com.drumpad.DrumPadApp`, category `MIDI`) while the sheet's Controller activity monitor stays capped, newest-first, and in-memory — naming MIDIDiagnosticsTests; the coverage index gains `MIDIDiagnostics.swift`.
6. `swift build` and `swift test` pass.

### A failed recording says so: the grown-ups sheet reports when the last recording did not take (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When a record gesture's mic finalization throws, `AppState.lastCaptureFailed`
is raised (via `RecordingGesture.onCaptureFailure`) and pinned by tests — but no view
reads it: a grown-up opening the sheet sees no signal, and the child's recording has
silently vanished while the pad keeps its kit sound. `RecordingGesture.swift`'s own doc
already promises "the app layer surfaces that instead of letting the child's recording
vanish silently"; this plan delivers the surfacing, the last read-out in the
permission/blocker/stale-flag row series (mic-denied row, Bluetooth blocker row, stale-remap
row). A too-short discard stays silent by design (PLANS-DONE: a discard is intended, not a
failure) — only the thrown-finalization flag renders.

**Approach.** No AppState or RecordingGesture change: the flag is already `@Published
private(set)`, cleared when a new gesture arms or a later recording commits, so the sheet
re-reads it at render like `permissionStatus`.

- `GrownUpsSheet`: add a read-only static `Self.captureFailedRow(captureFailed: Bool) ->
  String?` — `true` → "The last recording didn't take — that pad still plays its original
  sound. Hold the pad again to try once more.", `false` → nil. In the Recordings section,
  after the `recordedPadsRow` text and before the "Restore pad sounds" LongPressRow, render
  the row as tap-free `.secondary` text when non-nil, exactly like `recordingBlockedRow`.
  Plain text, no gesture — same harmlessness class as the other read-only rows.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given `lastCaptureFailed == true`, opening the grown-ups sheet shows the Recordings
   section row with the exact pinned wording above; given `false`, no row appears.
2. The row string is pinned as a static in `GrownUpsSheetWordingTests` (new test, e.g.
   `testCaptureFailedRowOnlyWhenFlagRaised`), mirroring `testStaleRemapRowOnlyWhenFlagRaised`;
   the row's render condition and placement are verifiable by reading `GrownUpsSheet` — no
   host-side SwiftUI tests exist.
3. The flag lifecycle is unchanged: `AppStateRecordTests`' capture-failure tests
   (`testThrowingCaptureStopEndsGestureAndFlagsTheFailure`,
   `testThrowingLateFinalizationRepublishesTheNewerPadAndKeepsTheFlag`,
   `testAbortWithThrowingFinalizationDoesNotFlagACaptureFailure`) pass unmodified — this
   plan adds no state change, only a read-out.
4. A too-short discard still renders no row: `testTooShortReleaseDiscardsCaptureWithoutCommit`
   leaves `lastCaptureFailed` false, so the row's condition never fires for discards.
5. `docs/invariants.md`: the app-layer capture-failure bullet gains a sentence that the
   flag surfaces as the GrownUpsSheet Recordings-section row, and the RootView +
   GrownUpsSheet + DrumPadApp section gains a bullet pinning the row wording to its test.
6. `swift build` and `swift test` pass.

### Grown-ups "Test all pads" sweep: the sheet plays all 16 pads in order so a grown-up can hear the kit (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** PLAN.md §12 criteria 1 and 3 (all 16 pads trigger the correct sounds; first launch needs zero setup) and the M0/M5 exits (pad ports identified on real hardware; TestFlight with a real kid and real SMC-PAD) all need a grown-up to verify every pad sounds after setup. Today that means striking hardware pads one by one with no read-out of what *should* sound. The grown-ups sheet already answers every other setup question (controller name, remap shortfall, recorded pads, activity log), but nothing plays the kit back in order. Add a plain-tap "Test all pads" button that plays pads 0–15 in reading order, once each, at the session master volume — sound only, no flash, no haptics — so a grown-up hears the whole kit (or this session's recorded overrides, which ride the same loaded buffers) in one gesture.

**Approach.** Sweep state lives in `AppState` (`@MainActor`), following the existing seam pattern:

- New init parameter `testSweepInterval: Double = AppState.defaultTestSweepInterval`, a new static constant `0.3` (16 pads ≈ 4.5 s sweep; tests inject a short interval).
- `@Published private(set) var isTestSweeping: Bool = false`; `private var testSweepTask: Task<Void, Never>?`.
- `func runTestSweep() async`: sets `isTestSweeping = true` (a `defer` clears it); loops `pad` in `0..<16`: `audio.play(pad: pad, gain: masterVolume)` — the same path a strike uses, and since `PadMapper.gain(for: 127)` is 1.0, `masterVolume` alone is the strike-equivalent gain; then `await Task.sleep` for the interval; then `if Task.isCancelled { break }` — sleep first, cancel-check after, so cancellation lands between pads, never mid-sequence. No flash, no haptics: sound only, one theme.
- `func toggleTestSweep()`: when `isTestSweeping`, cancel `testSweepTask`; else when `recordingPad != nil`, return (a sweep must never bleed into a child's armed recording); else `testSweepTask = Task { await runTestSweep() }`.
- `func stopTestSweep()`: cancels any in-flight sweep; idempotent and safe when idle.

Sheet wiring: a new `Section("Sounds")` after "Master volume" in `GrownUpsSheet`, holding a plain-tap `Button(Self.testSweepRowTitle(isSweeping:))` that calls `appState.toggleTestSweep()` — non-destructive, so the same harmlessness class as "How to connect", no `LongPressRow` gate. New static wording formatter `testSweepRowTitle(isSweeping:)` → "Test all pads" / "Stop test", beside `remapRowTitle`. Dismissal cancels: extend RootView's existing `.sheet(isPresented: $showingGrownUps, onDismiss: ...)` (which already calls `appState.stopLearning()`) with `appState.stopTestSweep()`.

**Files touched.**
- `Sources/DrumPadApp/AppState.swift` — sweep state, `runTestSweep` / `toggleTestSweep` / `stopTestSweep`, `testSweepInterval` init parameter, `defaultTestSweepInterval`
- `Sources/DrumPadApp/GrownUpsSheet.swift` — "Sounds" section, `testSweepRowTitle(isSweeping:)`
- `Sources/DrumPadApp/RootView.swift` — `stopTestSweep()` in the sheet's `onDismiss`
- `Tests/DrumPadAppTests/AppStateTestSupport.swift` — `makeState` passes `testSweepInterval` through
- `Tests/DrumPadAppTests/AppStateTestSweepTests.swift` — new
- `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — wording pins
- `docs/invariants.md` — RootView + GrownUpsSheet + DrumPadApp section bullet

**Acceptance criteria.**

1. A fresh state with the recording `PadAudio` fake, master volume 0.5, and an injected interval of 0.001 s: `await runTestSweep()` appends exactly 16 `play` calls — pads 0…15 in ascending order, every gain exactly 0.5 — and `isTestSweeping` is false afterwards. Pinned in AppStateTestSweepTests (e.g. `testTestSweepPlaysEveryPadOnceInOrderAtMasterVolume`), with the expected gain computed from the volume the test set, not pasted.
2. While a record gesture is armed (`recordingPad` non-nil, armed through the existing fake-mic helpers AppStateRecordTests uses), `toggleTestSweep()` leaves the fake audio's `calls` empty and `isTestSweeping` false. Pinned in AppStateTestSweepTests (e.g. `testToggleTestSweepIsIgnoredWhileRecordingIsArmed`).
3. Cancellation ends the sweep early: with interval 1.0 s, start `runTestSweep()` in a Task, wait until the fake records its first `play` call, cancel the Task and await it — the task completes, `isTestSweeping` is false, and `calls.count < 16` (a 1 s interval cannot reach 16 in the test). Pinned in AppStateTestSweepTests (e.g. `testCancelTestSweepEndsItEarly`).
4. `stopTestSweep()` on an idle state is a no-op: no audio calls, `isTestSweeping` stays false, no crash. Pinned in AppStateTestSweepTests.
5. Wording: `GrownUpsSheet.testSweepRowTitle(isSweeping: false)` == "Test all pads" and `(true)` == "Stop test", pinned in GrownUpsSheetWordingTests.
6. Verifiable by reading RootView: the sheet's `onDismiss` calls `appState.stopTestSweep()` next to the existing `stopLearning()`; verifiable by reading GrownUpsSheet: the "Sounds" button is a plain tap (not a `LongPressRow`) whose title comes from `testSweepRowTitle`.
7. `swift build` and `swift test` pass; docs/invariants.md's RootView + GrownUpsSheet + DrumPadApp section states the guarantee — the sweep plays pads 0–15 in order at master volume, sound only, is ignored while a recording is armed, and is cancelled on sheet dismissal — naming the pinning test.

### Bluetooth blocker read-out: the grown-ups sheet says why no pad is found when Bluetooth is denied or off (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** When the SMC-PAD cannot be discovered because Bluetooth is denied for
DrumPad or switched off on the iPad, the app currently gives zero signal: CoreMIDI
reports nothing at all, and the grown-ups sheet's Connection section shows only the
"no endpoint" row and the How-to-connect steps — so the app sits on "Listening for
pads… 0/16" forever and a grown-up has no way to learn the fix. Give that failure a
read-out: a Connection-section row that names the blocker and where to fix it, the
Bluetooth analogue of the merged mic-denied row.

**Approach.** Follow the app's established permission-seam pattern (`MicPermission.swift`):

- New file `Sources/DrumPadApp/BluetoothStatus.swift` (one seam per file, like
  MicPermission/RemapStore/VolumeStore): `enum BluetoothBlocker { case denied,
  poweredOff }`; `protocol BluetoothStatusProvider { var blocker: BluetoothBlocker? { get } }`;
  `AllowedBluetoothStatusProvider` (always nil — the tests/previews default); and
  `SystemBluetoothStatusProvider` using CoreBluetooth: `CBManager.authorization`
  `.denied`/`.restricted` → `.denied`; otherwise a lazily-created `CBCentralManager`
  whose `.state` is `.poweredOff`/`.unsupported` → `.poweredOff`; every other state
  (including `.notDetermined` — the prompt may still be coming) → nil. CoreBluetooth
  imports on this macOS host (verified: `swiftc` compile of a CoreBluetooth snippet
  passes), so no `#if canImport` fallback is needed — unlike the CoreHaptics case.
  The row renders only on these definitive negatives, so a host or OS version that
  never reports them degrades to today's behavior, never a wrong row.
- `AppState`: add an init parameter `bluetooth: BluetoothStatusProvider =
  AllowedBluetoothStatusProvider()` next to `permission:`, store it, and expose a
  live computed `var bluetoothBlocker: BluetoothBlocker? { bluetooth.blocker }` —
  the same live-read-at-render pattern as `permissionStatus`, so no `@Published`
  mirror and no `sync()` work.
- `AppState.launch` (in `AppState.swift`): pass `SystemBluetoothStatusProvider()` where
  `permission: SystemMicPermissionProvider()` is passed — the launch wiring lives there,
  not in `DrumPadApp.swift` (anchor corrected 2026-12-11).
- `GrownUpsSheet` Connection section: when `appState.connectionStatus != .connected`
  (a USB-connected session is working — never second-guess it), render a read-only
  secondary row from a new static `Self.bluetoothBlockerRow(_:) -> String?`:
  `.denied` → "Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings
  → DrumPad), then close and reopen this sheet."; `.poweredOff` → "Bluetooth is off on
  this iPad. Turn Bluetooth on, then close and reopen this sheet."; nil → no row.
  Plain tap-free text, same harmlessness class as the mic-denied row.

**Files touched.** `Sources/DrumPadApp/BluetoothStatus.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/AppStateBluetoothTests.swift` (new),
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.
(`DrumPadApp.swift` dropped from the list: the `SystemBluetoothStatusProvider()`
wiring point is `AppState.launch` inside `AppState.swift` — corrected by the
feature role 2026-12-11.)

**Acceptance criteria.**

1. Given a provider reporting `.denied` and no connected endpoint, opening the
   grown-ups sheet shows the Connection-section row with the exact pinned denied
   wording above; given `.poweredOff`, the exact pinned powered-off wording; given
   nil, no row appears.
2. Given a connected endpoint, no blocker row renders whatever the provider reports
   (a USB-C session is never flagged).
3. The blocker passes through `AppState.bluetoothBlocker` unchanged for a fake
   provider (nil / `.denied` / `.poweredOff`), and the default provider keeps every
   existing test green — `swift test` passes unmodified apart from the new tests.
4. The two row strings are pinned as statics in `GrownUpsSheetWordingTests` (new
   test, e.g. `testBluetoothBlockerRowOnlyForDenialOrPowerOff`), mirroring
   `testRecordingBlockedRowOnlyForDeniedPermission`; the row's render conditions
   (disconnected-only, blocker non-nil) are verifiable by reading `GrownUpsSheet`
   — no host-side SwiftUI tests exist.
5. No new permission string and no privacy-manifest change: the Bluetooth usage key
   already ships, CoreBluetooth adds no required-reason API; `ShippingManifestTests`
   stays green.
6. `docs/invariants.md` gains a bullet in the RootView + GrownUpsSheet + DrumPadApp
   section pinning the blocker read-out to its tests, and the coverage-index section
   lists the new `BluetoothStatus.swift`.
7. `swift build` passes on the macOS host (the CoreBluetooth import compiles there).

### A stale manual remap says so: the grown-ups sheet points at "Reset remap" when strikes stop sounding (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The merged bank-switch plan (PLANS-DONE.md) makes a session with no manual bindings
rebuild its map from strike evidence; a session holding manual bindings never accumulates
evidence and never re-maps — by design, "a grown-up who remapped keeps their bindings through
a bank switch and uses the sheet's 'Reset remap' to recover" — but that recovery is currently
invisible. `accumulateBankSwitchEvidence` (`Sources/DrumPadCore/PadSession.swift`)
early-returns on `mapper.hasManualBindings`, `isMapped` stays true, so `RootView.statusText`
still reads "Connected — Ready" (`Sources/DrumPadApp/RootView.swift`), the shortfall read-out
stays hidden (it renders only while unmapped — `GrownUpsSheet.remapShortfallRow`), and every
strike from the controller is silent. A grown-up who remapped in one preset and then switches
the SMC-PAD's bank (PLAN.md §4: notes 1–16 in one preset, 101–116 in another) sees a dead grid
under a "Ready" status line with nothing naming the recovery — M3's exit criterion, "all 16
pads map correctly across presets/banks", depends on that grown-up finding "Reset remap" alone.

**Approach.** Mirror the bank-switch evidence mechanism with the threshold outcome changed from
"re-map" to "raise a flag" while manual bindings exist. The bindings themselves are never
touched — the merged no-re-map guarantee stands.

1. `Sources/DrumPadCore/PadSession.swift`:
   - New private state `staleRemapEvidence: [String: Set<Int>]` — per-endpoint sets of distinct
     in-range notes whose trigger failed while `mapper.hasManualBindings`.
   - New `public private(set) var remapLooksStale: Bool` — derived state, never a latch: true
     exactly when any endpoint's stale-evidence set holds `PadMapper.padCount` (16) distinct
     notes.
   - In `accumulateBankSwitchEvidence`, replace the `guard !mapper.hasManualBindings else {
     return nil }` early-return with the manual-bindings branch: insert `event.note` into that
     endpoint's stale-evidence set and recompute the flag. The existing evidence/re-map path
     (no manual bindings) is unchanged, including the silent nil outcome for the triggering
     strike.
   - At the successful-trigger seam (where `bankSwitchEvidence.removeValue(forKey: endpoint.id)`
     runs), also remove that endpoint's stale-evidence entry and recompute the flag — an
     old-bound note sounding is evidence against a switch, exactly as it is today.
   - In `clearRemap()`, clear `staleRemapEvidence` and the flag alongside
     `mapper.clearManualBindings()`.
   - Releases, out-of-range notes, and out-of-gate notes never reach this path (step 2's guards
     drop them first), as with bank-switch evidence today.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var remapLooksStale:
   Bool = false` and one conditional mirror line in `sync()` (`session.remapLooksStale`), same
   shape as the `isMapped` mirror.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — Remap section: a pure static
   `staleRemapRow(remapLooksStale: Bool) -> String?` (shape of `remapShortfallRow`), nil when
   false and, when true, `"Strikes aren't sounding — the remap may not match the controller's
   current preset or bank. Hold \"Reset remap\" to rebuild it, then strike every pad once."`;
   render it as tap-free secondary text directly above the "Reset remap" row, so the read-out
   sits next to the row it names.
4. Tests:
   - `Tests/DrumPadCoreTests/PadSessionTests.swift` (modeled on
     `testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch` and
     `testManualBindingsBlockBankSwitchRemap`): (a) a mapped session with a manual binding,
     then 16 distinct unmapped in-range strikes from one endpoint → `remapLooksStale` true,
     `savedBindings()` still holds the manual binding, every one of those strikes returns nil;
     (b) 15 distinct unbound strikes leave the flag false; (c) 10 distinct unbound strikes,
     then a successful trigger of a bound note, then 6 more distinct unbound strikes → flag
     stays false (the successful trigger cleared the endpoint's evidence); (d) raising the flag
     then `clearRemap()` → flag false.
   - `Tests/DrumPadAppTests/AppStateRemapTests.swift` — with the existing `makeState`/`discover`
     harness: bind a note via learn mode (`startLearning` + `feed`), then feed 16 distinct
     unmapped notes → `appState.remapLooksStale` reads true.
   - `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the new static's wording and
     its nil-when-false.
5. `docs/invariants.md` — extend the PadSession bank-switch bullet with the stale-remap
   guarantee (the flag, what clears it, and the preserved no-re-map guarantee), the AppState
   section with the mirror, and the RootView/GrownUpsSheet section with the read-out row
   (read-verified, per that section's established no-host-side-SwiftUI pattern).

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

1. **Stale remap raises the flag, keeps the bindings (test-pinned):** a mapped session holding
   a manual binding that receives 16 distinct unmapped in-range note-ons (velocity > 0) from one
   endpoint has `remapLooksStale` read true; `savedBindings()` still contains the manual
   binding, and each of those strikes returns nil (silent) — the merged no-re-map-under-manual-
   bindings guarantee holds.
2. **Below threshold and after a recovery sound, the flag stays down (test-pinned):** 15
   distinct unbound strikes never raise it; a successful trigger from the endpoint clears its
   accumulated stale evidence, so a later batch below 16 distinct stays unflagged.
3. **Reset clears it (test-pinned):** after the flag is raised, `clearRemap()` reads false; the
   existing `clearRemap` re-derivation and persistence tests and every bank-switch test pass
   without modification.
4. **The app mirror follows the session (test-pinned):** after binding a note through learn mode
   and feeding 16 distinct unmapped strikes, `AppState.remapLooksStale` reads true; every
   existing remap, record, and strike test passes without modification; `swift build` and
   `swift test` pass.
5. **The grown-ups sheet names the recovery (verifiable by reading `GrownUpsSheet`):** the Remap
   section renders the tap-free read-out row above "Reset remap" exactly when the mirror is
   true, with the wording pinned by `GrownUpsSheetWordingTests`; nothing renders when false.
6. `docs/invariants.md` states the guarantee in the PadSession bank-switch bullet, the AppState
   section, and the sheet section, each naming its pin.

### Resetting the remap also cancels an armed remap learn mode (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `AppState.clearRemap()` (`Sources/DrumPadApp/AppState.swift`) erases every manual
binding and re-derives auto-map, but it never touches `learningPad`. The grown-ups sheet keeps
both remap rows live at once (`Sources/DrumPadApp/GrownUpsSheet.swift` — "Start remap" and
"Reset remap" sit in the same Remap section, each behind its own 0.6 s long-press, with no
mutual exclusion), so a grown-up who arms learn mode and then long-presses "Reset remap"
instead is left with the same stranded session the sheet-dismiss path produces: `learningPad`
still reads 0, so the very next hardware strike takes the learn branch of `routeStrike` →
`routedOutcome` and is written back as a manual binding on pad 0 — immediately undoing the
reset the grown-up just performed — on-screen taps retarget learning instead of striking
(`RootView`'s tap branch on `learningPad != nil`), and `recordPress` stays refused. Grep
confirms no code path disarms learn on reset: `clearRemap` is the only reset entry point and
calls only `session.clearRemap()`, `remapStore.save`, and `sync()`; the existing remap tests
(`Tests/DrumPadAppTests/AppStateRemapTests.swift`) assert nothing about `learningPad` around
`clearRemap`. The brief's premise — a grown-up who changes their mind does not leave the
session half-configured — covers this abandon path.

**Approach.** One state line — the disarm seam already exists and is tested.

1. `Sources/DrumPadApp/AppState.swift` — in `clearRemap()`, set `learningPad = nil` (the same
   seam `stopLearning()` uses) before the `sync()` call, with a comment noting that a reset
   supersedes any armed learn gesture. The completed-bind path is unaffected: a successful bind
   already clears `learningPad` inside `routedOutcome`, so reset-after-bind is unchanged.
2. `Tests/DrumPadAppTests/AppStateRemapTests.swift` — add a test that arms learn mode with
   `startLearning(pad: 4)`, calls `clearRemap()`, and asserts `learningPad` reads nil; plus a
   strike test modeled on `testStopLearningRestoresNormalTriggering` showing that after
   arm-then-reset a hardware strike triggers its mapped sound instead of binding.
3. `docs/invariants.md` — extend the "AppState (app-target state bridge)" section with the
   guarantee and its new test pin.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. **Reset disarms learn mode (test-pinned):** after `startLearning(pad:)` followed by
   `clearRemap()`, `learningPad` reads nil — a new test in `AppStateRemapTests` asserts it.
2. **Strikes after a reset-while-learning trigger normally:** the test from criterion 1's
   strike case shows a struck note plays its mapped pad's sound instead of being consumed as a
   learn bind, and no manual binding is written after the reset (the store's saved bindings
   stay empty, per the existing `clearRemap` persistence assertions).
3. **On-screen taps and recording recover:** since the stranded outcomes all read
   `learningPad`, its nil-after-reset state means the `RootView` tap branch strikes and
   `recordPress` proceeds — the same outcomes `testStopLearningRestoresNormalTriggering` and
   `testRecordPressWhileLearningIsRefused` already pin for `stopLearning`.
4. **Nothing else changes:** the successful-bind path, "Start remap" arming, and every
   existing remap, record, and strike test pass without modification; `swift build` and
   `swift test` pass.
5. `docs/invariants.md`'s AppState section states that resetting the remap cancels an armed
   learn mode, naming the new test as the pin.

### Dismissing the grown-ups sheet cancels an armed remap learn mode (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** `RootView` presents `GrownUpsSheet` via `.sheet(isPresented: $showingGrownUps)`
with no dismiss handling (`Sources/DrumPadApp/RootView.swift` — the sheet modifier has no
`.onDismiss`). A grown-up who long-presses "Start remap" (arming `AppState.learningPad = 0`,
`GrownUpsSheet`'s remap row) and then dismisses the sheet without striking a hardware pad
leaves learn mode armed indefinitely, with three user-visible consequences:

- hardware strikes bind their note to pad 1 instead of playing it — `routeStrike` →
  `routedOutcome` (`Sources/DrumPadApp/AppState.swift`) takes the learn branch whenever
  `learningPad != nil` and consumes the strike;
- an on-screen pad tap re-arms learning instead of striking (`RootView`'s tap branch on
  `appState.learningPad != nil`), so the child's taps play nothing;
- `recordPress(pad:)` returns early while `learningPad != nil`, silently blocking recording.

The only recovery is reopening the sheet and tapping "Stop learning". The brief's premise is
that neither a child mashing pads nor a grown-up who changes their mind leaves the session
half-configured; a dismiss-without-striking is the ordinary abandon path (swipe-down, or the
sheet's own dismiss), and today it strands the session. Grep finds no dismiss handling or
cancel-on-close anywhere: `stopLearning()` exists and is pinned
(`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `testStopLearningRestoresNormalTriggering`),
but nothing calls it when the sheet closes.

**Approach.** One wiring line — the state change already exists and is tested.

1. `Sources/DrumPadApp/RootView.swift` — give the `GrownUpsSheet` sheet modifier its
   `onDismiss:` parameter: `.sheet(isPresented: $showingGrownUps, onDismiss: { appState.stopLearning() })`.
   (The plan's first draft said a trailing `.onDismiss` modifier; that API does not exist on
   `View` — the build rejected it — so the entry names the sheet's own `onDismiss:` parameter,
   corrected during implementation.) The parameter fires whenever the sheet closes for any
   reason, so every abandon path is covered. The completed-remap path is unaffected: a
   successful bind consumes `learningPad = nil` inside `routedOutcome` before any dismissal,
   so `stopLearning()` on dismiss is a no-op then. Learn mode while the sheet stays open is
   unchanged (the "Stop learning" row still works).
2. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp" section's
   child-safety bullet (the one already noting "No host-side SwiftUI test exists … the gate
   itself is verified on a device") with the dismissal guarantee and its read-verification.

No change to `AppState`, `GrownUpsSheet`, or DrumPadCore: the dismiss cancels via the
existing, pinned `stopLearning()` seam, so no new app-layer state surface — and per the
repo's established pattern for pure view wiring (the merged grown-ups-sheet plan verified
its top-bar/sheet criteria "by reading `RootView`"), the wiring is read-verified while the
state-level guarantee keeps its existing test pins.

**Files touched.** `Sources/DrumPadApp/RootView.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. **Dismissal cancels learn mode (verifiable by reading `RootView`):** the `GrownUpsSheet`
   sheet modifier carries an `onDismiss:` closure that calls `appState.stopLearning()`; no other
   sheet or dismiss path in the app touches `learningPad`.
2. **The stranded-session outcomes are gone once the sheet closes:** after arming learn mode
   and dismissing the sheet, `learningPad` reads nil (the state change is the existing,
   pinned `stopLearning()` — `testStopLearningRestoresNormalTriggering` shows a strike
   afterwards triggers normally and `testRecordPressWhileLearningIsRefused`'s refusal no
   longer applies), so a hardware strike plays its mapped sound, an on-screen tap strikes
   instead of re-arming, and `recordPress` proceeds.
3. **A completed remap is unchanged:** the successful-bind path (`routedOutcome` clearing
   `learningPad` and persisting) and every existing remap, record, and strike test pass
   without modification; `swift build` and `swift test` pass.
4. `docs/invariants.md`'s RootView/GrownUpsSheet child-safety bullet states the guarantee —
   dismissing the grown-ups sheet cancels an armed learn mode, so a strike after dismissal
   triggers normally and no half-configured state survives a sheet close — and names
   `testStopLearningRestoresNormalTriggering` as the state-level pin.

### An accidental micro-recording is discarded, never committed as the pad's sound (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** PLAN.md §8's gesture arms recording after a 0.6 s hold, but nothing bounds how
long the recording itself must last: a press that releases 0.05–0.4 s after arming (a
0.65–1.0 s total hold) commits a sub-half-second buffer through `RecordingGesture.handle`'s
`.stopped` path, silently replacing that pad's kit sound with a click for the rest of the
session. That is exactly the "a child mashing pads cannot trigger [recording] accidentally"
premise of the brief (and of the 2026-12-08 padUp bugfix) — yet today an over-short armed
hold costs the child their pad sound, visible only in the grown-ups sheet's Recorded-pads
row. Grep finds no minimum-duration rule anywhere: `RecordingSession.stopRecording` accepts
any elapsed time on the manual path, and `VoicePool.setOverride` rejects only empty buffers.

**Approach.** A floor in the session, an explicit stop reason, and a discard in the gesture.

1. `Sources/DrumPadCore/RecordingSession.swift` — add
   `static let minimumRecordingDuration: Double = 0.5` beside `longPressThreshold` (0.6) and
   `autoCapSeconds` (8.0); add `case tooShort` to `StopReason`; restore the `at:` time
   parameter on `padUp` (`padUp(at time: Double)`) — it was dropped 2026-12-08 when
   release-ends-the-gesture landed (BUGS-FIXED.md), and the floor needs the release clock.
   In `padUp(at:)`'s `.recording` branch and `padDown(pad:at:)`'s `.recording` branch (which
   already takes `time`), compute `elapsed = time - recordingStartTime`: stop with
   `.stopped(pad:, reason: .tooShort)` when `elapsed < minimumRecordingDuration`, else
   `.manual`. The `tick` auto-cap path is unchanged (8 s ≥ any floor, so it can never be
   `.tooShort`); both manual paths still end the recording and return to `.idle` as today.
2. `Sources/DrumPadCore/PadSession.swift` — `release()` becomes `release(at time: Double)`
   passing through to `recording.padUp(at:)`; update its doc comment. Strike routing is
   untouched: the pad-down strike already sounded at note-on while the session was `.idle`,
   so a discarded hold has played its kit sound before the gesture ends.
3. `Sources/DrumPadApp/RecordingGesture.swift` — `release()` and `abort()` pass their
   injected `now()` to `session.release(at:)`; `handle`'s `.stopped(let pad, let reason)`
   branch keeps the existing mirror-clear + mic-stop flow but for `.tooShort` skips the
   commit: disarm `captureArmed`, `try? await mic.stop()` (finalizes and deletes the capture
   file as `abort` does), republish `session.recordingPad`, and return — no
   `applyRecordingOverride`/`onOverrideCommit`, and no `onCaptureFailure`: a discard is
   intended, not a capture failure. The `.manual`/`.autoCap` commit path is unchanged.

No new user-facing text: the red pulse and countdown already show while armed, and their
absence after an early release reads as "nothing recorded" while the pad keeps its kit
sound; the Recorded-pads row simply never sees the micro-recording.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/RecordingGesture.swift`,
`Tests/DrumPadCoreTests/RecordingSessionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (mechanical `padUp(at:)`/`release(at:)`
call-site updates preserving existing expectations),
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md` (RecordingSession
section bullet plus the RecordingGesture app-seam bullet).

**Acceptance criteria.**

1. **A too-short manual stop reports the explicit reason and still ends the recording.**
   A session armed on pad 3 (padDown at 0, tick at 0.6): `padUp(at: 1.0)` returns
   `.stopped(pad: 3, reason: .tooShort)` and the state reads `.idle`; a second-finger press
   mid-recording (`padDown(pad: 5, at: 0.9)`) returns `.tooShort` the same way;
   `padUp(at: 1.1)` (elapsed exactly 0.5) returns `.stopped(pad: 3, reason: .manual)`;
   the 8 s auto-cap still returns `.autoCap`. Pinned as new `RecordingSessionTests` tests.
2. **The app layer discards the buffer without committing.** With the fake mic returning a
   non-nil buffer and an injected clock: press at t, arm at t+0.6, release at t+1.0 →
   `mic.stop()` runs, `onOverrideCommit` never fires, `recordedPads` stays empty, and the
   pad's voice buffer is unchanged; the same gesture releasing at t+1.2 commits exactly as
   the existing pins show. Pinned as new `AppStateRecordTests` cases.
3. **Existing release, commit, abort, and interruption behavior is unchanged** — every
   current RecordingSessionTests, PadSession record-integration, and abort/interruption
   test passes with only mechanical `at:` call-site additions, each time chosen so the
   existing expectation holds (a release that previously returned `.manual` passes a time at
   least `minimumRecordingDuration` after arming).
4. `swift build` and `swift test` pass.
5. `docs/invariants.md` states the guarantee — a manual stop less than
   `minimumRecordingDuration` (0.5 s from arming) discards the capture as `.tooShort` and
   never commits an override; the auto-cap path is never `.tooShort`; a discard is silent
   (no capture-failure surfacing) — and names the pinning tests from criteria 1–2.

### A preset/bank switch mid-session rebuilds the map from strike evidence instead of silencing the grid (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The SMC-PAD's note numbers vary by preset/bank (PLAN.md §4: 1–16 in one
preset, 101–116 in another; §13 rates this a High risk), and the brief demands the
mapping be number-agnostic with zero-config auto-map. Today a mid-session bank switch
kills the grid until relaunch: `PadMapper.observe` ignores every note once `isMapped`
is true (`Sources/DrumPadCore/PadMapper.swift`), and `PadSession.handle` step 2 drops
any strike whose note is not in the mapped set (`MIDIFilter.isPadNote` over the
selected connections' notes, `Sources/DrumPadCore/PadSession.swift`) — the child
strikes pads, nothing sounds, and the status line still says "Ready". Grep finds no
re-arm/rediscoverty path anywhere in `Sources/` or the archives: every finished plan
maps presets at first launch, none recovers a switch. Recovery under this plan is
evidence-based: the first strikes of the new bank are silent — indistinguishable from
stray notes — and once 16 distinct new-bank notes have been struck, the map rebuilds
itself from them. No relaunch, no grown-up action.

**Approach.** Core-only — no app-layer change. Two facts fix the design's shape.

1. The gate can never reject a strike from a live selected endpoint: `handle` step 1
   observes the note into the store *before* the gate is built from
   `store.liveConnections()`, so the note self-joins the gate set (pinned by the code
   comment in `testRemapRoutesStruckNoteToNewPad`). The reachable seam is the
   trigger-failure path: the note passes the gate, but `pool.trigger` returns nil
   because the mapper holds no binding — `VoicePool.trigger` returns nil for exactly
   that reason.
2. A single-strike trigger is impossible: the pinned
   `testEndpointCrossingQualificationAfterMappingJoinsGate` requires up to 10 distinct
   post-map unmapped strikes to leave the mapped session untouched, and
   `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue` requires the same for
   boundary notes 0/127. So the re-arm trigger is *evidence*: **16 distinct unmapped
   in-range notes from a single endpoint** — the whole grid gone silent — is the
   bank-switch signature. Below that count, stray notes are indistinguishable from a
   second controller's discovery and must not touch a working map.

1. `Sources/DrumPadCore/PadMapper.swift` — add `var hasManualBindings: Bool
   { !manuallyRemappedNotes.isEmpty }`. The reset seam is the existing
   `clearManualBindings()` (documented as returning the mapper to its freshly-
   constructed state); it is safe here because the caller gates on
   `!hasManualBindings`, so no manual bindings exist to discard.
2. `Sources/DrumPadCore/PadSession.swift` — add `private var bankSwitchEvidence:
   [String: Set<Int>] = [:]` keyed by endpoint id. In `handle`, replace the
   trigger-failure `guard … else { return nil }` with: when `!mapper.hasManualBindings`,
   insert the event's note into `bankSwitchEvidence[endpoint.id, default: []]`; if that
   set now holds `PadMapper.padCount` (16) distinct notes, re-map immediately —
   `mapper.clearManualBindings()`, then feed the evidence notes ascending through
   `mapper.observe(PadEvent(note: n, velocity: 100))` (the 16th observation runs
   `completeAutoMap`, so `isMapped` is true again), clear all evidence sets, and
   return nil (the triggering strike stays silent; the next strike triggers). A
   successful trigger clears that endpoint's evidence set — an old-bank note sounding
   is evidence against a switch. Releases and out-of-range notes never reach this path
   (step 2's velocity guard and the collector/gate drop them first), so they never
   count. A session holding manual bindings never accumulates evidence and never
   re-maps: a grown-up who remapped keeps their bindings through a bank switch and
   uses the sheet's "Reset remap" to recover — deliberately, because silently
   discarding a saved grown-ups configuration is worse than a silent grid an adult can
   fix.

The store is untouched: the old bank's notes stay in the endpoint's collector, and
after the re-map a strike of an old note fails the trigger and counts toward the next
evidence round — correct, since the old note is no longer bound. Recording state is
untouched: evidence accumulation and the re-map never read or write `recording`, and a
strike of the pad being recorded keeps returning nil via step 3b. `isMapped` is true
throughout evidence accumulation and after the re-map, so the status line never leaves
"Ready" and no app-layer file changes.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (a new bullet in the PadSession section: the evidence-based
bank-switch guarantee, naming the pinning tests). `Package.swift` untouched;
`DiscoveryState.swift` and every app-layer file are untouched (the status line follows
from `isMapped`, which never goes false under this design).

**Acceptance criteria.**

1. **A bank switch recovers the grid without a relaunch.** A session auto-mapped on
   notes 1…16 from endpoint A: old note 5 routes to pad 4 (the grid is alive at the
   start — the liveness check must precede the evidence round, because the approach's
   "a successful trigger clears the endpoint's evidence" rule means a sounding old
   note resets the count). Strikes of 15 distinct unmapped notes (102…116,
   velocity 127) each return nil. The 16th distinct unmapped strike (note 101)
   returns nil, and the session is now mapped from {101…116}: strike 101 routes to
   pad 0, strike 116 to pad 15, `isMapped` reads true, and a strike of old note 5
   returns nil (no longer bound; starts a fresh evidence round). Pinned as a new
   `PadSessionTests` test (e.g.
   `testSixteenDistinctUnmappedStrikesRemapWithoutRelaunch`).
2. **Evidence is per endpoint: a second controller's stray notes cannot wipe a working
   map.** A session mapped through the merged fallback (A supplies notes 1…9, B
   supplies 100…106; neither qualifies alone): post-map, A strikes 8 distinct unmapped
   notes (20…27) and B strikes 8 distinct unmapped notes (30…37) — every strike
   returns nil and no re-map happens: `isMapped` stays true, note 3 still routes to
   pad 2, note 100 still routes to pad 9. Pinned as a new test (e.g.
   `testStrayUnmappedStrikesFromTwoEndpointsNeverRemap`).
3. **Manual bindings block the re-map.** After `remap(note: 3, toPad: 7)`, 16 distinct
   unmapped strikes from endpoint A all return nil and nothing re-maps: `isMapped`
   stays true, note 3 still routes to pad 7, and note 5 still routes to its auto-mapped
   pad 4. Pinned as a new test (e.g. `testManualBindingsBlockBankSwitchRemap`).
4. Every existing discovery, mapping, remap, and record-lifecycle test passes
   unchanged — in particular `testEndpointCrossingQualificationAfterMappingJoinsGate`
   and `testMappedSessionIgnoresOutOfRangeStrikesWithoutResidue` — and `swift build`
   and `swift test` pass.
5. `docs/invariants.md`'s new PadSession bullet states the guarantee — 16 distinct
   unmapped in-range notes from one endpoint re-map the session from those notes; fewer
   than 16 never change a mapped session; a session with manual bindings never
   re-maps — and names the pinning tests from criteria 1–3.

### Shared validation doubles: the controllable fakes app-layer bug confirmation needs live once in test support, not rebuilt privately per bug (planned 2026-12-11 by the steward role — promotes the recurring `no-fake` gap tag, x3) — done 2026-12-11 by the feature role

**Implementation note (feature 2026-12-11).** The `FakeRemapStore` dedupe in Approach step 2 had
already landed on main before this run (commit 8ba984a8, "Share one FakeRemapStore fixture across
AppState test files") — the support file owns the only copy. This run landed the remaining pieces:
the shared `GatedFakeMic` (replacing both the private `GatedFakeMic` and the private 0.3 s-sleep
`SlowFakeMic`, whose timing window the test-controlled gate makes deterministic) and the shared
`withIsolatedUserDefaultsSuite` helper adopted by every real-backend volume test. The private
`GatedThrowingFakeMic` stays private per the plan's own carve-out: its contract (the gated stop
THROWS) differs from the shared double's.

**Why (promotion).** The `no-fake` validation-gap tag now appears on three Fixed entries in
`BUGS-FIXED.md`, at the three-fold promotion threshold:

- "A second touch's release ends the held pad's record gesture" (bugfix role 2026-12-09) —
  confirming the cross-pad release needed the drag-guard logic extracted into a `PadPressTracker`
  seam that did not exist (the seam exists now).
- "A fresh launch comes up muted: `UserDefaultsVolumeStore.load()` reads a never-stored key as
  0.0, not nil" (bugfix role 2026-12-09) — confirming it needed a test against the real
  `UserDefaults` backend with an isolated suite, which did not exist.
- "A late record commit ends a newer recording armed on another pad while the old mic
  finalization is awaited" (bugfix role 2026-12-09) — confirming it needed a gated fake mic that
  suspends `stop()` until the test opens it; the fixed-delay `SlowFakeMic` could not interleave a
  new record gesture deterministically.

Each fix supplied its missing piece but left it private and local: the gated, slow, and
throwing mic doubles are `private final class`es inside `AppStateRecordTests.swift`, the
isolated-suite pattern for the real `UserDefaults` backend is inlined in
`AppStateVolumeTests.swift`, and `FakeRemapStore` exists as a private copy in both
`AppStateRecordTests.swift` and `AppStateRemapTests.swift` — the exact drift
`AppStateTestSupport.swift`'s header says its shared fixtures were created to prevent. The next
app-layer bug that needs a controllable fake meets the same gap a fourth time.

**Goal.** The fakes app-layer validation needs live once, in shared test support, reachable from
every test file: a mic double whose finalization suspends on a test-controlled gate (covering the
`SlowFakeMic` and `GatedFakeMic` use cases), an isolated real-backend `UserDefaults` suite
helper, and the existing private fakes deduplicated into `AppStateTestSupport.swift`.

**Approach.** Test-only; no `Sources/` change. `AppStateTestSupport.swift` already owns the
shared `Clock`, `RecordingAudio`, `HapticsSpy`, `makeState`, and `discover` fixtures — extend the
same pattern:

1. `Tests/DrumPadAppTests/AppStateTestSupport.swift` — add the shared doubles: a gated fake mic
   (a `MicCapture` whose stop/finalization suspends on a gate the test opens, with the recorded
   buffer programmable) and an isolated-suite helper that creates a uniquely named
   `UserDefaults` suite, runs the body, and removes the persistent domain — the pattern
   `AppStateVolumeTests.testUserDefaultsBackendDistinguishesMissingFromZero` already uses inline.
2. Migrate the consumers: `AppStateRecordTests` adopts the shared gated mic where its private
   doubles' behavior matches (keep genuinely bespoke behavior private, e.g. the throwing variant
   if its contract differs); `AppStateRecordTests` + `AppStateRemapTests` share one
   `FakeRemapStore`; `AppStateVolumeTests` uses the isolated-suite helper.
3. The move is a test-infrastructure refactor, not a contract change: every test that uses a
   double keeps its assertions and passes unchanged.

**Files touched.** `Tests/DrumPadAppTests/AppStateTestSupport.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`,
`Tests/DrumPadAppTests/AppStateVolumeTests.swift`. `Sources/`, `Package.swift`, and docs
untouched.

**Acceptance criteria.**

1. No mic double or `FakeRemapStore` remains a private per-file copy in
   `AppStateRecordTests.swift` / `AppStateRemapTests.swift` when an identical double lives in
   `AppStateTestSupport.swift` (verified by grep of the `private final class` declarations).
2. The real-backend volume tests keep the unique-suite-name-per-test property through the shared
   helper — no cross-test state leaks (the helper removes the persistent domain after each run).
3. `swift test` passes with no test deleted or renamed — only the doubles move.
4. Each new shared double carries a doc comment stating the guarantee it provides (gate
   semantics, suite isolation), matching the support file's existing style.

### The audio engine comes back when the app returns to the foreground (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** iOS suspends the app on backgrounding, and without an audio background mode
the system stops `AVAudioEngine` — but nothing restarts it on the way back. The only
restart callers are the interruption/route-change recovery (`SystemAudioInterruptionRecovery`
→ `AudioPlayback.restartIfStopped()`, `Sources/DrumPadApp/AudioPlayback.swift`), which
fires on an ENDED interruption with `.shouldResume` or a configuration change — a plain
multitasking switch, a swipe-up to the home screen, or a notification glance posts no
interruption notification. Result: after any backgrounding that was not an interruption,
the engine stays stopped for the rest of the session — the child strikes pads, the
on-screen pads flash, and nothing sounds, until relaunch. The codebase already lives on
the premise that a stopped engine needs a manual restart (that is exactly what
`restartIfStopped()` is for, and what the interruption path calls), and the foreground
re-arm seam exists one layer over: `AppStateLaunch.sceneBecameActive()`
(`Sources/DrumPadApp/DrumPadApp.swift`) is already invoked on every `.active` scene
transition (via the `ScreenAwakeRearm` modifier) to re-arm the idle timer, because iOS
resets that too on backgrounding — the audio engine is the same class of OS-reset state
and is the one thing that transition does not re-arm. The brief's core experience ("a
child strikes hardware pads; sounds play") must survive a backgrounding detour.

**Approach.** App-only; no new seam, no new observer — extend the existing foreground
re-arm. `restartIfStopped()` is already a guarded no-op while the engine runs (pinned by
`AudioPlaybackTests`), so re-arming on every `.active` transition is safe whether or not
the engine stopped: a Control-Center pull with audio still running changes nothing.

1. `Sources/DrumPadApp/AppState.swift` — expose the playback for the restart and add
   the restart entry point: change `private var audio: PadAudio` to `var audio: PadAudio`
   (internal, matching `audioInterruptionRecovery`, which is already an internal `var`)
   and add `func restartAudioIfStopped()` that calls
   `(audio as? AudioPlaybackRestarting)?.restartIfStopped()`. The conditional cast keeps
   the default `SilentAudio` backend (and any test fake that is not restartable) a safe
   no-op, and the guard lives in `AudioPlayback.restartIfStopped` — this plan adds no
   second start path and never double-starts a running engine.
2. `Sources/DrumPadApp/DrumPadApp.swift` — in `sceneBecameActive()`, after the existing
   success guard, also re-arm the engine: `if case .success(let state) = result {
   state.restartAudioIfStopped() }` (restructured so the same guard yields the state for
   both re-arms; a failed launch still touches nothing). Update the `sceneBecameActive()`
   and `ScreenAwakeRearm` doc comments: the transition now re-arms everything the OS
   resets on backgrounding — the idle timer and, when stopped, the audio engine.
3. `Tests/DrumPadAppTests/AppStateLaunchTests.swift` — pin the re-arm with a fake that
   conforms to `PadAudio` + `AudioPlaybackRestarting` and counts `restartIfStopped()`
   calls (the existing `FakePlayback` pattern in `AudioInterruptionRecoveryTests.swift`):
   (a) after a successful launch, set `state.audio` to the fake, call
   `launch.sceneBecameActive()` — the fake records exactly one restart and
   `fake.keptAwakeCalls` still grows (the existing idle-timer re-arm tests keep passing
   unchanged); (b) a failed launch (`sampleRate: 0`) touches neither the idle timer nor
   any restart; (c) a direct `AppState` built with the default `SilentAudio` (which does
   not conform to `AudioPlaybackRestarting`) survives `restartAudioIfStopped()` with no
   crash and no effect.
4. `docs/invariants.md` — extend the Screen-awake seam bullet ("re-arms it on every
   `.active` scene transition") to state that the same transition also restarts a stopped
   audio engine via `restartAudioIfStopped()` (a no-op while running, and on non-restartable
   backends), naming the new tests.

**Files touched.** `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateLaunchTests.swift`, `docs/invariants.md`. No core change;
`AudioPlayback.swift` and `AudioInterruptionRecovery.swift` untouched (the in-flight
interruption plan owns the latter — this plan must not edit it).

**Acceptance criteria.**

1. Given an `AppState` whose `audio` is a fake conforming to `AudioPlaybackRestarting`,
   `state.restartAudioIfStopped()` invokes that fake's `restartIfStopped()` exactly once;
   given the default `SilentAudio` backend, the call is a safe no-op (no crash, nothing
   observable). Pinned as a new test in `AppStateLaunchTests`.
2. Given a successful launch, replacing the launched state's `audio` with the counting
   fake and calling `launch.sceneBecameActive()` records exactly one restart while the
   idle-timer re-arm still happens (`keptAwakeCalls` grows by one). Given a failed
   launch, `sceneBecameActive()` records no restart and no idle-timer call. Pinned as new
   tests in `AppStateLaunchTests` (the existing sceneBecameActive tests pass unchanged).
3. A running engine is never double-started: this plan adds no `start()` call of its own;
   the only path is the already-pinned `restartIfStopped()` guard (existing
   `AudioPlaybackTests` keep passing, and no new call site bypasses it).
4. `docs/invariants.md`'s extended bullet states the foreground re-arm guarantee and
   names the pinning tests, and `swift build` passes.

### Auto-map shortfall read-out: the grown-ups Remap section says how many pads were detected and points at manual remap (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** The brief makes manual remap the backup for auto-map (README brief: "auto-map
the distinct incoming notes in order, with manual remap as backup"; PLAN.md §7). Today
the only signal that auto-map has not completed is the top-bar status line ("Listening
for pads… N/16", `RootView.statusText`), and when a controller's preset emits fewer
than 16 distinct pad-range notes the count stalls forever: `PadMapper.observe`
(`Sources/DrumPadCore/PadMapper.swift`) only completes at 16 distinct notes, so the
grid never reaches "Ready" and the grown-up gets no in-sheet guidance that striking
every pad will not finish discovery or that "Start remap" is the way forward. The
Remap section (`Sources/DrumPadApp/GrownUpsSheet.swift`) currently shows only the
"Start remap" / "Reset remap" long-press rows — no read-out of discovery progress.

**Approach.** App-layer only; no core change and no new AppState surface —
`AppState.isMapped` and `AppState.autoMapObservedCount` are already `@Published`
mirrors kept in `sync()` (`Sources/DrumPadApp/AppState.swift`) and already feed
`RootView.statusText`, so the sheet reads the same mirrors.

1. `Sources/DrumPadApp/GrownUpsSheet.swift` — add a pure static read-out following
   the existing wording-statics pattern (`remapRowTitle`, `controllerRow`,
   `recordedPadsRow`): `static func remapShortfallRow(isMapped: Bool,
   observedCount: Int) -> String?` returning nil when `isMapped` is true, and
   otherwise `"Detected \(observedCount) of \(PadLayout.padRange.count) pads — strike
   every pad on the controller, or hold \"Start remap\" to bind pads manually."`
   (16 comes from `PadLayout.padRange.count`, as in `RootView.statusText`; never a
   fresh literal). In the Remap section, render it as a plain tap-free `Text` row
   above the "Start remap" row when non-nil — same harmlessness class as the
   Recordings blocked row: a read-out, no gesture, nothing persisted.
2. `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the static's
   wording (see criteria).
3. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section with the new row's guarantee and its pinning test.

No design question is left open: the row shows whenever the session is unmapped
(including before any controller connects — "Detected 0 of 16 pads…" doubles as
setup guidance), hides the moment auto-map completes, and changes nothing else —
the status line, learn-mode flow, and persistence are untouched.

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. With the session unmapped and 3 distinct notes observed, the Remap section shows
   the tap-free row reading exactly "Detected 3 of 16 pads — strike every pad on the
   controller, or hold \"Start remap\" to bind pads manually." Pinned as static tests
   on `remapShortfallRow(isMapped: false, observedCount: 3)` (and 0, 15).
2. `remapShortfallRow(isMapped: true, observedCount: 16)` returns nil, and the sheet
   renders no shortfall row once the session is mapped. Pinned as a static test.
3. The row is a `Text` read-out with no tap or long-press handler: opening it changes
   no state — no binding, no persistence write (the sheet's state-mutating rows keep
   their existing long-press gates unchanged; asserted by the existing
   `GrownUpsSheetWordingTests` and AppState tests passing unmodified).
4. The status line is unchanged: `RootViewStatusTests` passes unmodified, and no new
   `AppState` property is introduced (grep: the sheet reads existing mirrors only).
5. `swift build` and `swift test` pass, and `docs/invariants.md`'s RootView +
   GrownUpsSheet section names the new row and its pinning test.

### An audio interruption ends an in-flight record gesture (planned 2026-12-11 by the plan role) — done 2026-12-11 by the feature role

**Goal.** An iOS audio interruption (Siri, a call, an alarm) takes the microphone and
stops `AVAudioRecorder`, but nothing tells the record gesture: the pad keeps its red
pulse and the countdown keeps ticking (`tickRecordGesture()` runs from the launch
ticker), and on release the gesture commits whatever truncated/empty buffer the dead
recorder left — or flags a capture failure the child never caused. The shipped
`BackgroundRecordAbort` / `ForegroundRecordAbort` modifiers (`Sources/DrumPadApp/DrumPadApp.swift`)
end a gesture on scene-phase changes only; an interruption that leaves the app in the
foreground (Siri over the grid, a call on another device) slips past both. The
interruption seam already exists and parses the notification platform-free
(`SystemAudioInterruptionRecovery.handleInterruption(userInfo:)`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift`), but it acts only on an ENDED
interruption carrying `.shouldResume` (playback restart); a BEGAN interruption does
nothing to the gesture. The brief's privacy promise covers this: a recording the child
did not mean to keep running must not survive an event the system took from them.

**Approach.** Teach the existing recovery seam about record gestures — no new observer,
no new notification plumbing:

1. `Sources/DrumPadApp/AudioInterruptionRecovery.swift` — extend
   `SystemAudioInterruptionRecovery`: add a `typeBegan = 1` constant next to
   `typeEnded`, and give the class an injectable began-handler
   (`var onInterruptionBegan: (@MainActor () async -> Void)?`, default nil). In
   `handleInterruption(userInfo:)`, a payload whose type is BEGAN invokes the handler
   (via a `Task`, matching the ticker's main-actor hop) and still performs no playback
   restart; the ended/`.shouldResume` restart path and the malformed/missing-payload
   no-ops are unchanged. `NoAudioInterruptionRecovery` stays a no-op (no handler exists
   to fire), and the `AudioInterruptionRecovering` protocol grows only the optional
   handler hook if the launch wiring needs it — prefer keeping the protocol unchanged
   and having `AppState.launch` configure the concrete `SystemAudioInterruptionRecovery`
   when it builds the default factory result, so tests and macOS hosts keep the no-op.
2. `Sources/DrumPadApp/AppState.swift` — in `launch`, after
   `audioInterruptionRecovery.startObserving(on: playback)`, set the handler on the
   system recovery instance (when it is one — a downcast, so tests, previews, and
   macOS hosts keep the no-op and the protocol stays unchanged) to call
   `await state.abortRecordGesture()`, capturing the state **weakly** (`[weak state]`):
   the recovery object is retained by `state.audioInterruptionRecovery`, so a strong
   capture would close a state↔recovery retain cycle. The handler routes to the
   already-pinned abort path: the armed capture is disarmed and stopped with its
   buffer discarded (never committed), the pending candidate clears, `recordingPad` and
   `recordingSecondsRemaining` clear, and the session is left idle. An interruption with
   no gesture in flight is the pinned idle no-op. Do NOT route through
   `session.release()`/`.stopped` (that branch commits `mic.stop()`'s buffer — the
   abort-vs-release distinction is a pinned invariant).
3. `Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift` — pin the parsing and
   the handler: a BEGAN payload (`"AVAudioSessionInterruptionType": 1`) invokes the
   handler exactly once and restarts nothing; an ENDED-with-`.shouldResume` payload
   restarts and does NOT invoke the handler; a missing/malformed payload invokes
   nothing; the default (nil) handler makes a BEGAN payload a no-op. Handler invocation
   is observable host-side (the parsing is platform-free, like the existing restart
   tests); the `Task` hop is pinned by awaiting the handler's continuation in the test.
4. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — pin the end-to-end guarantee at
   the gesture level using the existing `makeKit`/`longPress` helpers: after an armed
   recording on pad 3 (`mic.startCalls == 1`), invoking the same abort the interruption
   handler calls (`await state.abortRecordGesture()`) discards the capture exactly like
   the shipped background abort — `recordingPad`/`recordingSecondsRemaining` nil,
   `mic.stopCalls == 1`, `audio.replaceCalls` empty — and a fresh long-press arms and
   commits normally afterwards. (The launch-wiring half stays host-untested like the
   scenePhase glue, pinned instead by the recovery-handler tests above.)
5. `docs/invariants.md` — extend the "A record gesture never outlives the foreground"
   bullet (and the interruption/recovery bullet in the Audio seam section) to pin that
   a BEGAN audio interruption ends any in-flight gesture through the same
   `abortRecordGesture()` path, naming the new tests.

**Files touched.** `Sources/DrumPadApp/AudioInterruptionRecovery.swift`,
`Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.
`Package.swift` untouched; `MicCapture.swift` untouched (the pending mic-resampling
plan owns that file — this plan must not edit it).

**Acceptance criteria.**

1. Given a BEGAN interruption payload, `handleInterruption` invokes the injected
   handler exactly once and calls `restartIfStopped()` zero times; given an
   ENDED-with-`.shouldResume` payload it restarts exactly once and invokes the handler
   zero times; given nil/malformed payloads it does neither (pinned in
   `AudioInterruptionRecoveryTests`).
2. Given a discovered session with an armed recording on pad 3, the abort the
   interruption handler performs leaves `recordingPad` and `recordingSecondsRemaining`
   nil, stops the mic exactly once, commits no override (`audio.replaceCalls` empty),
   and a fresh long-press on another pad afterwards arms and commits normally
   (pinned in `AppStateRecordTests`).
3. An interruption with no gesture in flight changes nothing observable: no mic stop,
   no mirror change, no audio call (the existing `testAbortOnIdleSessionIsANoOp`
   covers the abort half; the nil-handler BEGAN test covers the seam half).
4. Every existing record-lifecycle and interruption-recovery test passes unchanged
   (the ended/`.shouldResume` restart path and the release-commit path are untouched).
5. `docs/invariants.md`'s extended bullets name the pinning tests, and `swift build`
   passes.

### A committed recording plays at the right speed whatever rate the mic route wrote (planned 2026-12-10 by the plan role) — done 2026-12-11 by the feature role

**Goal.** PLAN.md §8: capture is "mono, 48 kHz" and the recording "plays immediately from that pad." Today `AVMicCapture.stop()` (Sources/DrumPadApp/MicCapture.swift) reads the capture file back at the **file's** sample rate (`AVMicCapture.samples(from:)` builds the read format from `file.fileFormat.sampleRate`) but truncates with `Int(VoicePool.maxDurationSeconds * sampleRate)` — the **session** rate — and commits the samples as-is. `AVAudioRecorder`'s `AVSampleRateKey` is a request, not a guarantee: under `.playAndRecord` (Sources/DrumPadApp/AudioSessionConfig.swift) a connected Bluetooth headset can force the input route to 8/16 kHz, so the file's rate can differ from the session's 48 kHz. Then the 8 s cap counts samples at the wrong rate, and `AudioPlayback` (which schedules the committed buffer in the session-rate format) plays the recording stretched — a 16 kHz capture sounds three times too fast and roughly 19 semitones too high. Convert the read-back samples to the session rate before the cap, so the committed buffer is always session-rate samples.

**Approach.** Factor the existing chunked read loop in `AVMicCapture.samples(from:)` (the ≤4096-frame-chunk read already on main, pinned by `testSamplesReadsAllTrailingFramesPastOneReadPacket`) into a private static helper that reads a whole file into `[Float]` at the file's own rate; `samples(from:)` keeps its exact contract by calling it. Add one new pure static path `samples(from fileURL: URL, targetSampleRate: Double) -> [Float]?` that reads through the same helper, and when `file.fileFormat.sampleRate != targetSampleRate` converts through `AVAudioConverter` (standard framework, no new dependency — the same AVFoundation the file already imports) to a mono float32 format at `targetSampleRate`. The conversion MUST use the streaming API `convert(toBuffer:fromBlock:error:)` — feeding the whole input in one from-block call with an output buffer pre-sized to `inputFrames × targetRate / fileRate` frames plus slack, and collecting until the converter reports done — because the single-shot `convert(to:from:)` variant throws -50 paramErr on this host (measured 2026-12-11); an implementation that reaches for it fails on the pinning test. Then the existing max-duration truncation applies **after** conversion, so the cap `Int(VoicePool.maxDurationSeconds * targetSampleRate)` counts session-rate samples. `stop()` calls the new path with `self.sampleRate` in place of the current `samples(from:)` + inline truncation. Both paths keep the defer-delete of the temp file and the nil-for-unreadable contract; conversion failure returns nil, and the gesture's commit path already treats nil as "no capture" and discards, so a failed conversion degrades to no recording, never to a wrong-speed one.

**Files touched.** Sources/DrumPadApp/MicCapture.swift, Tests/DrumPadAppTests/MicCaptureTests.swift, docs/invariants.md (the `AVMicCapture` backend bullet in the AppState section: the read-back is converted to the session rate before the cap, naming the pinning test).

**Acceptance criteria.**

1. A capture file written at 16,000 Hz holding 16,000 frames of the constant 0.5, read through the new path with `targetSampleRate: 48_000`, returns 48,000 samples (±1 for converter rounding) and every sample in the converted buffer's interior — indices 1024..<count−1024 — is ≈0.5 within 1e-3. A constant signal survives resampling as the same constant, the count scales by the rate ratio, and the full count proves the chunked read carries every trailing frame through the conversion (a short read would land near 46,080). The 1024-sample-per-end exclusion is measured, not cosmetic: a probe on this host (2026-12-11; 16 kHz→48 kHz constant 0.5) shows `AVAudioConverter` edge transients deviate by up to 0.334 across roughly the first and last 27 samples of any conversion — every probed rate pair behaves the same — while the interior past a 1024-per-end skip is faithful to 1e-5 or better, so a whole-buffer constant check is unachievable through this API by any implementation. Pinned as a new test in MicCaptureTests (e.g. `testSamplesConvertFromAForeignRateToTheTargetRate`).
2. A file written at the target rate round-trips unchanged: the existing `testSamplesRoundTripMatchesWrittenSequenceAndDeletesFile` keeps passing against `samples(from:)` unmodified (the helper refactor preserves its contract), and the file is still deleted by the call.
3. The cap counts session-rate samples: a 44,100 Hz file with 400,000 frames (≈9.07 s) read with `targetSampleRate: 48_000` and the 8 s max duration returns exactly `Int(8.0 * 48_000)` = 384,000 samples — truncation happens after conversion, in session-rate units. The existing `testTruncationCapMatchesVoicePoolConstant` arithmetic stays valid.
4. A conversion that cannot proceed (e.g. target rate 0 or a format the converter rejects) returns nil and still deletes the temp file — the gesture sees "no capture" and discards, so nothing wrong-speed is ever committed.
5. `swift build` and `swift test` pass; the AppState section's mic-seam bullet in docs/invariants.md states the conversion guarantee and names the pinning test.

### On-screen tap strikes at the hardware's full level (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** The on-screen grid is a real instrument for a child without the hardware (README status: "on-screen tap strikes"), but a tap strikes at a hardcoded `velocity: 100` (`RootView`'s pad `.onTapGesture` → `appState.strike(pad: index, velocity: 100)`), which `PadMapper.gain(for:)` maps to ≈0.84 — every tap is quieter than a hardware strike, which the SMC-PAD always sends at velocity 127 → gain 1.0 (PLAN.md §4; verified: the literal is a leftover of the first tap commit, c991f00, whose only motivation was "tiles were previously silent"). A tap should sound as loud as a strike. No entry in PLANS.md, PLANS-DONE.md, BUGS.md, or BUGS-FIXED.md changes tap velocity (archives' velocity hits are all hardware-path tests), so this builds on current code untouched.

**Approach.** One named constant, one call site, one test pin — a constant change, not a behavior redesign:

1. `Sources/DrumPadApp/RootView.swift` — add `static let tapStrikeVelocity = 127` beside the existing pure-static wording formatters (`micPromptTitle` etc.), documented as the hardware's fixed velocity (PLAN.md §4) so a tap sounds at the same full level as a physical strike, with the comment updated where the tap routes. Follow the `RootView.statusText` precedent: a pure static the view body and tests both read. The call site becomes `appState.strike(pad: index, velocity: Self.tapStrikeVelocity)`.
2. `Tests/DrumPadAppTests/AppStateStrikeTests.swift` — `testStrikePlaysFlashesAndFiresHapticsWithoutDiscovery` pins the gain through `RootView.tapStrikeVelocity` instead of the old formula: gain == 1.0 · masterVolume exactly (velocity 127 → `PadMapper.gain(for:)` 1.0, per the existing PadMapperTests pin), computed in the test from the constant — not pasted. Add a wording-style pin `XCTAssertEqual(RootView.tapStrikeVelocity, 127)` so a future quiet edit to the level ships loudly in review. The other two AppStateStrikeTests keep their explicit velocities (they pin the seam's guard contract, not the tap's level).
3. `docs/invariants.md` — in the RootView + GrownUpsSheet + DrumPadApp section, extend the status-wording bullet (or add a sibling) stating that on-screen tap strikes go through `RootView.tapStrikeVelocity` at the hardware's velocity 127, pinning the named test.

No change to `PadSession.strike`, `PadMapper.gain(for:)`, the record path, or the hardware pipeline; hardware strikes already come in at 127 and are untouched.

**Files touched.** Sources/DrumPadApp/RootView.swift, Tests/DrumPadAppTests/AppStateStrikeTests.swift, docs/invariants.md.

**Acceptance criteria.**

1. `RootView.tapStrikeVelocity` is 127, and the tap gesture routes through it (the literal `velocity: 100` no longer appears in RootView.swift — grep).
2. A tap-level strike (the constant, master volume 1.0) plays at gain exactly 1.0 — same level as a hardware strike at velocity 127 — pinned in AppStateStrikeTests with the gain computed from the constant; with master volume 0.5 the same strike plays at 0.5.
3. The seam's guard contract is unchanged: out-of-range pad and velocity 0 still return nil with no audio, haptics, or flash (the existing nil-outcome test keeps passing).
4. `swift build` and `swift test` pass.

### Audition a committed recording: the pad plays its new sound once at commit (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** PLAN.md §8: "the new sound plays immediately from that pad," and §12 criterion 4: release → "that pad plays the recording." Today a successful commit only swaps the pad's buffer (`PadAudio.replace`); nothing sounds until the pad is struck again, so neither the child nor the grown-up gets confirmation that the recording took. Play the committed buffer once, immediately, at commit time — an audition — so the record gesture ends with audible confirmation.

**Approach.** In `AppState.init`, the `recording.onOverrideCommit` closure (Sources/DrumPadApp/AppState.swift) currently does `audio.replace(pad:samples:)` then `sync()`. After the replace lands (so the swapped buffer is what schedules), add one `audio.play(pad: pad, gain: masterVolume)` — full-scale gain scaled by the session's master volume, the strike-equivalent level at velocity 127 (`PadMapper.gain(for: 127)` is 1.0, so `masterVolume` alone is the right gain). Sound only: no haptics, no flash — one theme. `SilentAudio.play` is a no-op, so tests and previews are unaffected; `AudioPlayback.replace` swaps `pcmBuffers[pad]` before `play` schedules it, so the audition plays the new sound. Every commit path funnels through this one closure — manual release, the 8 s auto-cap, and a late commit that lands while a newer recording is armed on another pad — so all three audition exactly once.

**Files touched.** Sources/DrumPadApp/AppState.swift, Tests/DrumPadAppTests/AppStateRecordTests.swift, docs/invariants.md (PadSession record integration section).

**Acceptance criteria.**

1. After arm → threshold → release with a fake mic returning samples, `RecordingAudio.calls` holds exactly one entry: `(pad: 3, gain: masterVolume)` — the committed pad auditions once at the session volume, in addition to its one `replaceCalls` entry. Pinned as a new test in AppStateRecordTests (e.g. `testCommitAuditionsTheRecordedSoundOnce`).
2. The same single audition happens on the 8 s auto-cap path and on the late-commit path (a commit that lands while a newer recording is armed on another pad auditions the committed pad, not the recording pad); the existing auto-cap and late-commit tests keep passing with the added assertion.
3. No audition on any path that does not commit: release before the 0.6 s threshold, abort (background/foreground), capture-start failure, nil capture result, denied permission — `RecordingAudio.calls` stays empty. The existing non-commit tests already pin `replaceCalls.isEmpty`; this entry adds a `calls.isEmpty` assertion to each of them (the one existing `calls.isEmpty` assertion, in `testAbortOnIdleSessionIsANoOp`, keeps passing unchanged).
4. With master volume 0.5, the audition's gain is 0.5; the audition fires after `replace`, so the played samples are the committed (peak-normalized) buffer, not the kit default.
5. `swift build` and `swift test` pass; docs/invariants.md updated in the same commit: the record-integration section states a successful commit auditions the pad once at master volume, naming the pinning test.

**Implementation note.** Added `audio.play(pad: pad, gain: self?.masterVolume ?? 1.0)` right after `audio.replace` in the `onOverrideCommit` closure. New test `testCommitAuditionsTheRecordedSoundOnceAtMasterVolume` pins the audition at masterVolume 0.5. Every existing commit-path test gained a `calls.count` assertion; every existing non-commit test gained a `calls.isEmpty` assertion. Note: tests that interleave `feed()` strikes with commits need `strikesBeforeCommit` bookkeeping because `feed()` also triggers `playStrike → audio.play`; two such tests were adjusted. docs/invariants.md PadSession record integration section gained the audition bullet.

### Auto-map progress: the status line counts discovered pads ("Listening for pads… 3/16") (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** During discovery the top-bar status says only "Listening for pads…" — a grown-up setting up the SMC-PAD cannot see whether the app is hearing anything or how far auto-map is from completing (PLAN.md M3: "all 16 pads map correctly across presets/banks" is debugged by eye). Show the distinct-note count so far: "Connected — Listening for pads… 3/16".

**Approach.** `PadMapper` (Sources/DrumPadCore/PadMapper.swift) already collects `observedNotes` privately; expose a read-only `observedNoteCount` accessor (`observedNotes.count`; capped at `padCount` because `observe` ignores events once mapped). `PadSession` re-exports it publicly (`autoMapObservedCount`) — DrumPadCore hides mapper internals, so the visibility hop is part of this entry. `AppState` mirrors it through `sync()` with the existing changed-value guard (a new `@Published private(set) var autoMapObservedCount: Int`, refreshed wherever `isMapped` is refreshed). `RootView.statusText(connection:isMapped:)` gains a third parameter `observedCount: Int`; while unmapped the mapping arm becomes "Listening for pads… \(observedCount)/16" (16 = `PadMapper.padCount`, referenced, not literal); while mapped it stays "Ready" and the count is unused. `RootView`'s call site passes `appState.autoMapObservedCount`. The four exact-wording pins in `RootViewStatusTests` are updated in the same change — the new strings are the contract.

**Files touched.** Sources/DrumPadCore/PadMapper.swift, Sources/DrumPadCore/PadSession.swift, Sources/DrumPadApp/AppState.swift, Sources/DrumPadApp/RootView.swift, Tests/DrumPadCoreTests/PadMapperTests.swift, Tests/DrumPadCoreTests/PadSessionTests.swift (or the AppState test file that pins mirrors), Tests/DrumPadAppTests/RootViewStatusTests.swift, docs/invariants.md (PadMapper section + the top-bar read-out bullet in the RootView/GrownUpsSheet/DrumPadApp section).

**Acceptance criteria.**

1. `PadMapper.observedNoteCount` is 0 on a fresh mapper; after striking 3 distinct in-range notes it reads 3; a repeat of an already-observed note leaves it unchanged; an out-of-range note (16+) and a release (velocity 0) leave it unchanged; after all 16 distinct notes it reads 16 and stays 16 for later events. Pinned in PadMapperTests.
2. `PadSession.autoMapObservedCount` reports the same value as its mapper after the same strikes, and `AppState.autoMapObservedCount` mirrors it — 0 before any strike, 3 after three distinct strikes routed through the session, and unchanged (no re-publish churn) when a strike changes nothing. Pinned in the session/AppState tests.
3. `RootView.statusText(connection: .connected, isMapped: false, observedCount: 3)` is exactly "Connected — Listening for pads… 3/16"; `observedCount: 0` gives "Connected — Listening for pads… 0/16"; every mapped combination is unchanged ("Connected — Ready" / "Disconnected — Ready"); the disconnected-unmapped arm shows the count too. All exact strings pinned in RootViewStatusTests.
4. After `clearRemap()` with an empty note store, the published count returns to 0 and the status line reads "… 0/16" again (the existing clear-remap tests keep passing alongside a new assertion on the count).
5. `swift build` and `swift test` pass; docs/invariants.md updated in the same commit for both the count accessor and the new status wording.

**Implementation note.** The plan names `PadMapper.padCount` as the status-line denominator, but `PadMapper` is internal to DrumPadCore and unreachable from the app target; `statusText` uses `PadLayout.padRange.count` instead — the same single definition (`padCount` derives from it) and the one the app target can see. Criterion 1's "out-of-range note (16+)" is pinned as out-of-MIDI-range (128, 200): notes 16+ are valid strikes the mapper does collect; only notes outside 0–127 are skipped.

### End an in-flight record gesture when the scene returns to the foreground (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Implementation note (2026-12-10, feature role).** Acceptance criterion 2's
`mic.stopCalls == 2` is unreachable as written: the first `abortRecordGesture()`
disarms the gesture and stops the capture (that is the shipped behavior pinned
by `testAbortDiscardsArmedCaptureWithoutCommitting`), so the foreground
re-entry call lands on the idle session and is the pinned idle no-op. The new
test pins the real guarantee instead: the second abort does not stop the mic
again (`stopCalls` stays 1), commits nothing, leaves both mirrors nil, and a
fresh long-press on pad 4 afterwards arms (`startCalls == 2`) and its release
commits `[1.0, -0.5]`. Everything else in the entry shipped as written.

**Goal.** The shipped background abort (`BackgroundRecordAbort` in
`Sources/DrumPadApp/DrumPadApp.swift` calling `AppState.abortRecordGesture()`,
landed ae711e2) ends a recording only on the transition to `.background`.
Its `.active`/`.inactive` cases change nothing, so a gesture can outlive the
interrupting transition that ended it: a recording armed on a pad, then the
app is suspended in a state where the transition handler missed `.background`
(backgrounded and terminated/reinstalled, a scene phase reset, an `.inactive`
stretch that ended the gesture in the system's hands while `captureArmed` was
still true) comes back to the foreground with the mic capture and countdown
mirror still "recording" a pad nobody is holding. The foreground transition is
the last moment the app controls before the child is back: end any in-flight
gesture there, unconditionally.

**Approach.** Mirror the background modifier:

1. `Sources/DrumPadApp/DrumPadApp.swift` — a sibling view modifier
   (e.g. `ForegroundRecordAbort`), same `#available(macOS 14, iOS 17, *)` shape,
   attached next to `BackgroundRecordAbort`: on a transition to `.active`, call
   `appState.abortRecordGesture()` (reuse the existing method; `.inactive`
   must change nothing, matching the shipped `.active`/`.inactive` rule — only
   `.active` ends the gesture). Generalize or duplicate the small modifier body
   as fits; no new AppState API if `abortRecordGesture()` suffices.
2. `Sources/DrumPadApp/AppState.swift` / `RecordingGesture.swift` — only if
   the existing `abortRecordGesture()` leaves an observable hole when called
   with no gesture in flight in the foreground path (it must not: `abort()`
   on an idle session is already a pinned no-op). If a hole exists, fix it
   here; otherwise no change. No `RecordingSession` API change (L2 does not
   apply — `abortRecordGesture()` is public on `AppState`).
3. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — the guarantee is pinned
   at the `abortRecordGesture()` level (the scenePhase glue stays untested
   host-side, like the shipped background abort): given a discovered session
   with an armed recording on pad 3, a second `await abortRecordGesture()`
   (the foreground-reentry call) after the first discards the capture the
   same way — `mic.stopCalls` increments, no override commits, `recordingPad`
   and `recordingSecondsRemaining` clear — and a fresh long-press afterwards
   arms normally. Plus: calling `abortRecordGesture()` on an idle session
   between gestures (the common `.active` transition) changes nothing —
   mirrors untouched, no mic stop, no commit. (The existing
   `testAbortOnIdleSessionIsANoOp` may already pin the idle half; extend the
   file rather than duplicating it.)
4. `docs/invariants.md` — extend the record-gesture background bullet
   ("A record gesture never outlives the foreground") to pin that the
   foreground `.active` transition also ends any in-flight gesture via the
   same `abortRecordGesture()` path, naming the new tests.

**Files touched.** `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`, and
only if needed per step 2 also `Sources/DrumPadApp/AppState.swift` /
`Sources/DrumPadApp/RecordingGesture.swift`. `Package.swift` untouched.

**Acceptance criteria.**

1. `DrumPadApp` attaches a scenePhase handler that calls
   `appState.abortRecordGesture()` on the transition to `.active` (and only
   `.active`); a grep of the modifier shows `.inactive` does nothing.
2. Given a discovered session with an armed recording on pad 3
   (`recordingPad == 3`, `mic.startCalls == 1`), after a second
   `await state.abortRecordGesture()`: `mic.stopCalls == 2`, `RecordingAudio.replaceCalls`
   gained no entry, `recordingPad` and `recordingSecondsRemaining` are nil,
   and a fresh long-press on another pad arms and commits normally afterwards.
3. Given an idle session, `abortRecordGesture()` changes nothing observable:
   no mic stop, no mirror change, no audio call (pinned by the existing idle
   test or a new one that states the same outcome).
4. Every existing record-lifecycle test in `AppStateRecordTests` passes
   unchanged (the normal release-commit path is untouched).
5. `docs/invariants.md`'s extended bullet names the pinning tests, and
   `swift build` passes.

### Mic-denied feedback: the grown-ups sheet says why recording is off and where to fix it (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** When microphone access is `.denied`, every record press is a
silent no-op (`RecordingGesture.press`'s `guard permission.status == .granted`),
the pre-prompt only ever shows while `.notDetermined`, and nothing anywhere in
the app tells the grown-up that recording is disabled or that iOS will never
re-prompt — the only fix (allow Microphone for DrumPad in iOS Settings) is
invisible. The brief's parent persona sets the app up once; a denied prompt
(easily given by a child tapping "Don't Allow") otherwise looks like a broken
recording feature. Surface the blocked state as one plain-text row in the
grown-ups sheet's Recordings section.

**Approach.** One static read-out and one conditional row; no new seam and no
behavior change:

1. `Sources/DrumPadApp/GrownUpsSheet.swift` — add
   `static func recordingBlockedRow(permission: MicPermission) -> String?`:
   `.denied` returns the blocked wording, `.granted` and `.notDetermined`
   return nil (same pure-static shape as `controllerRow(name:)` /
   `recordedPadsRow(_:)`). In the Recordings section, above the recorded-pads
   row, render `if let blocked = Self.recordingBlockedRow(permission:
   appState.permissionStatus) { Text(blocked).foregroundStyle(.secondary) }`
   — a tap-free text row, the same harmlessness class as the existing
   read-only rows. `AppState.permissionStatus` already exists and reads the
   permission seam live (`RecordingGesture.permissionStatus`), so no AppState
   change is needed; the row reflects current access whenever the sheet's body
   is evaluated (re-presenting the sheet after allowing in Settings shows it
   gone).
2. `Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift` — pin the static:
   `.denied` returns exactly the shipped line, `.granted` and `.notDetermined`
   return nil.
3. `docs/invariants.md` — in the "RootView + GrownUpsSheet + DrumPadApp"
   section, record the new row and name its pinning test.

The exact wording is the implementer's to choose and pin, with one constraint:
it must not promise an in-app re-prompt (iOS never re-prompts after a denial).
Suggested shape: "Recording is off — DrumPad's microphone access is blocked.
Allow Microphone for DrumPad in iOS Settings, then return to the app."

**Files touched.** `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/GrownUpsSheetWordingTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given each `MicPermission` case: `GrownUpsSheet.recordingBlockedRow(permission:)`
   returns exactly the pinned blocked line for `.denied`, and nil for
   `.granted` and `.notDetermined` — pinned by the new
   `GrownUpsSheetWordingTests` case.
2. Given a kit built with `FakePermission(status: .denied)`,
   `state.permissionStatus == .denied` (already pinned by
   `testPermissionStatusMirrorsTheInjectedProvider`), so the sheet's Recordings
   section renders the blocked row as plain text with no gesture attached;
   given `.granted` or `.notDetermined` kits, no such row renders and the rest
   of the sheet is unchanged.
3. Gesture behavior is untouched: a denied press is still refused end-to-end
   (`testDeniedPermissionBlocksRecordPressEntirely` passes unmodified), the
   pre-prompt still shows only while `.notDetermined` (`RecordPromptGate`
   and its tests unmodified), and `RecordingGesture`/`MicCapture` are not
   edited.
4. `swift build` passes, and `docs/invariants.md`'s RootView + GrownUpsSheet
   section names the new row and its pinning test.

**Out of scope.** The pre-prompt flow and its wording, any scene-phase or
permission refresh machinery (the row reads the seam live at sheet render),
and the record gesture itself.

### Refuse a record gesture that starts while remap learn mode is armed (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** Remap learn mode (`AppState.startLearning(pad:)`, `learningPad != nil`)
and the record gesture are independent today: `AppState.recordPress(pad:)`
has no `learningPad` guard, and `RootView`'s pad drag still routes its long
press through `recordPress` while learn mode is armed (the retarget branch
only changes the tap path). A parent who arms "Start remap", forgets it is
armed, and then long-presses a pad gets a live mic recording instead of the
bind/strike their mental model expects — and the same press consumes the
session's single record-gesture slot. The record press must be refused while
learn mode is armed.

**Approach.** One guard, no new files:

1. `Sources/DrumPadApp/AppState.swift` — in `recordPress(pad:)`, return
   early when `learningPad != nil` (same no-op shape as the existing
   `guard permission.status == .granted` line): the record gesture never
   starts, `RecordingGesture.press` is not reached, and no candidate,
   capture, or mic activity occurs. Learn mode stays armed and the pad
   remains retargetable by taps. `recordRelease()` and `tickRecordGesture()`
   are unchanged — with no gesture ever started they are no-ops anyway.
2. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — new test on the
   existing `RecordKit`/`FakeMic` harness.
3. `docs/invariants.md` — in the remap "learn" mode bullet (AppState
   section), pin the refusal and name the new test.

**Files touched.** `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Given a discovered session with learn mode armed
   (`startLearning(pad: 4)`, so `learningPad == 4`), a long-press on pad 3
   (`await state.recordPress(pad: 3)` followed by `tickRecordGesture()` past
   the 0.6 s threshold): `recordingPad` stays nil, the fake mic's `startCalls`
   stays 0 and `stopCalls` stays 0, `RecordingAudio.replaceCalls` stays empty,
   and `learningPad` is still 4 — the gesture was refused, learn mode is
   untouched.
2. Given the same state, `await state.recordRelease()` and
   `await state.tickRecordGesture()` are no-ops (no mic calls, no mirror
   change), and a later strike still binds normally: `feed(note: 40,
   velocity: 100)` returns nil, `learningPad` clears, and the fake
   `RemapStore` received a `save`.
3. With learn mode NOT armed, the record lifecycle is unchanged: the existing
   `AppStateRecordTests` arm/commit tests pass untouched.
4. `swift build` passes and `docs/invariants.md`'s learn-mode bullet names
   the new test.

**Out of scope.** RootView tap-vs-long-press routing (the guard at the
`AppState` seam covers every caller), audio-session interaction, and any GrownUpsSheet
changes — learn mode's UI stays as is.

### Abort an in-flight record gesture when the app backgrounds (planned 2026-12-10 by the plan role) — done 2026-12-10 by the feature role

**Goal.** A record gesture can outlive the foreground: if a pad's long-press
arms its recording (or the pending long-press is still held) and the iOS app
then goes to the background — the child swipes home, the parent switches
apps — nothing aborts the gesture. `AVMicCapture`'s recorder is left running
against a live capture file, and the pad stays stuck in its red recording
state with the `recordingPad` mirror set, so when the app returns the pad is
still recording an unattended capture. The brief's privacy promise (the mic
pre-prompt's "Nothing is saved or shared.") is about the child's intent, not
the app's bookkeeping — a recording that starts and then keeps running while
the app is backgrounded contradicts that promise even though nothing is
persisted.

**Approach.** Add an end-to-end abort path through the existing seams and
wire it to `scenePhase` at the app root. No new files.

1. `Sources/DrumPadApp/RecordingGesture.swift` — add
   `func abort() async` for the interrupt case: when a capture is armed
   (`captureArmed`), clear `captureArmed` FIRST and then route
   `session.release()` — `handle`'s `.stopped` branch guards on
   `captureArmed` and returns before its `mic.stop()`/`applyRecordingOverride`
   commit path, so nothing commits, the mirror clears, and the session is
   left idle (a later tick cannot resurrect the countdown). Then discard the
   half-captured buffer with a direct `await mic.stop()` (the backend's
   `stop()` finalizes the recorder and its `samples(from:)` defer deletes the
   capture file — the capture never lands on disk) and republish
   `session.recordingPad`, since a new gesture may arm during the await.
   When no capture is armed (idle or a pending long-press below the
   threshold), route `session.release()` alone: its `.cancelled` clears the
   candidate and the `.cancelled` branch of `handle` is a no-op. Keep the
   mic-stop await on the main-actor-suspended pattern the `.stopped` branch
   already uses — the abort Task must not block the ticker. (Implementation
   note: the plan's original "do NOT route through `session.release()`"
   assumed the commit fires unconditionally; disarming first makes the
   `.stopped` branch commit-proof, and routing the release also ends the
   session's recording state, which the plan's direct-mic-stop version
   would have left recording.)
2. `Sources/DrumPadApp/AppState.swift` — add
   `func abortRecordGesture() async` forwarding to `recording.abort()`, and
   refresh `recordingSecondsRemaining` to nil the same way
   `tickRecordGesture()` does.
3. `Sources/DrumPadApp/DrumPadApp.swift` — add
   `@Environment(\.scenePhase) private var scenePhase` to `DrumPadApp` and a
   `.onChange(of: scenePhase)` that, on a transition to `.background`, starts
   a `Task { await appState.abortRecordGesture() }` when a success result is
   available. Only `.background` aborts; `.active`/`.inactive` change
   nothing (a control-center pull must not kill a recording).
4. `Tests/DrumPadAppTests/AppStateRecordTests.swift` — add the tests for
   the criteria below, built on the existing `RecordKit`/`FakeMic`
   harness (`Clock`, `RecordingAudio`, `discover(with:)`); the
   scenePhase glue itself stays untested host-side, like the other SwiftUI
   chrome, and its guarantee is pinned at the `abortRecordGesture()`
   level these tests exercise.
5. `docs/invariants.md` — under the RootView + GrownUpsSheet + DrumPadApp
   section, add a bullet pinning the background-abort guarantee and naming
   the tests below.

**Files touched.** `Sources/DrumPadApp/RecordingGesture.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.
`Package.swift` untouched.

**Acceptance criteria.**

1. Given a discovered session with an armed recording on pad 3
   (`recordingPad == 3`, `mic.startCalls == 1`), after
   `await state.abortRecordGesture()`: `recordingPad` is nil,
   `recordingSecondsRemaining` is nil, the fake mic's `stopCalls` is 1, and
   `RecordingAudio.replaceCalls` gained no entry — the half-captured buffer
   is discarded, never committed as an override.
2. Given the same session with a pending long-press below the 0.6 s
   threshold (not yet armed, `mic.startCalls == 0`), after abort: nothing
   commits, `stopCalls` stays 0, `recordingPad` stays nil, and a fresh
   long-press at/after the threshold arms normally on the next tick — the
   candidate is cleared, the session is not left poisoned.
3. Given an idle session, `abortRecordGesture()` is a no-op: no mic stop,
   no mirror change, and `RecordingAudio` records nothing.
4. Given an armed recording where the user releases normally, behavior is
   unchanged — the manual-release commit still happens (the existing
   `AppStateRecordTests` arm-commit tests keep passing).
5. `docs/invariants.md`'s new bullet names the tests that pin it, and
   `swift build` passes.

**Out of scope.** Audio-engine pause/resume on backgrounding (the
`SystemAudioInterruptionRecovery` interruption path already exists for the
engine; iOS suspends it itself), MIDILink teardown (CoreMIDI tolerates
backgrounding), and mic-permission re-prompting.

### Privacy-promise wording: pin the mic prompt, connection help, and memory-only read-out as testable statics (planned 2026-12-09 by the plan role) — done 2026-12-10 by the feature role

**Goal.** The brief's privacy and hardware promises are stated in user-facing
strings that no test reads: the mic-permission alert (title "Record from the
microphone?", message "Hold a pad down for a moment to record its sound;
release keeps the new sound. DrumPad records only to replace a pad's sound.
Nothing is saved or shared."), the "How to connect"
sheet (`HowToConnectView`: pair inside the app, the Settings-level-pairing
warning, the USB-C fallback), and `GrownUpsSheet`'s in-memory read-out ("No
MIDI events yet." and "DrumPad — recordings stay in memory and vanish when
the app restarts."). Grep confirms no test references any of these strings,
and `ShippingManifestTests` deliberately pins only the plists ("the
microphone usage string's exact wording (copy, not contract)" was ruled out
there — this plan is the UI-copy counterpart). A wording edit that quietly
weakens a promise — dropping "Nothing is saved or shared.", softening the
"not in iOS Settings" warning — would ship silently. Precedent: `RootViewStatusTests`
pins the top-bar wording through pure statics; `GrownUpsSheetWordingTests`
does the same for the remap and controller rows.

**Approach.** Pure extraction plus wording tests; no behavior change:

1. `Sources/DrumPadApp/RootView.swift` — add pure static string formatters
   and have the view bodies read them: `RootView.micPromptTitle`,
   `RootView.micPromptMessage` (the `.alert` at the `showingMicPrompt`
   modifier), and on `HowToConnectView` the four displayed lines
   (`helpTitle`, `stepBluetoothPairing`, `stepSettingsRecovery`,
   `stepUSBFallback`). The "Allow"/"Don't Allow" buttons stay inline —
   system chrome, not a promise.
2. `Sources/DrumPadApp/GrownUpsSheet.swift` — two statics following the
   existing `activityRow`/`recordedPadsRow` naming shape: an empty-activity
   row and the About-section memory line.
3. `Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift` (new) —
   `@testable import DrumPadApp`; one test per promise pinning the exact
   current strings (quoted in the acceptance criteria), each with a failure
   message naming the promise it protects ("nothing is saved or shared",
   "not in iOS Settings", "recordings vanish on relaunch").
4. `docs/invariants.md` — a bullet in the "RootView + GrownUpsSheet +
   DrumPadApp" section pinning the guarantee and naming
   `PrivacyPromiseWordingTests.swift` as the pinning test.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/PrivacyPromiseWordingTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

1. Every view reference to the pinned strings goes through a static — no
   duplicated string literal remains in the two view files (grep for the
   quoted texts finds only the static definitions and the test file).
2. `PrivacyPromiseWordingTests` pins the exact wording: mic alert title
   "Record from the microphone?"; message "Hold a pad down for a
   moment to record its sound; release keeps the new sound. DrumPad records
   only to replace a pad's sound. Nothing is saved or shared."; "How to
   connect"; "1. Open Control in this app's Bluetooth MIDI
   pairing and pair your SMC-PAD there — not in iOS Settings."; "2. If a
   connection fails, forget/unpair the SMC-PAD in iOS Settings first, then
   pair again inside the app."; "3. No Bluetooth? Plug the SMC-PAD in over
   USB-C — it works with no setup."; "No MIDI events yet."; "DrumPad —
   recordings stay in memory and vanish when the app restarts.".
3. Changing or deleting any pinned string fails the suite with a failure
   message naming the promise (not a raw diff dump).
4. `swift test` passes on this macOS host — the statics are pure `String`
   members, no SwiftUI evaluation needed (the `RootViewStatusTests`
   precedent).
5. `docs/invariants.md` names `PrivacyPromiseWordingTests.swift` as the
   pinning test; no change to `Package.swift`, plists, or any behavior —
   every existing test passes unchanged.

### Shipping-manifest guard: tests pin the App Store privacy, permission, and orientation promises (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The brief's headline constraints — App Store label "Data Not Collected",
"Microphone is the only permission", and landscape-first — live in two checked-in files,
`DrumPad/Info.plist` and `DrumPad/PrivacyInfo.xcprivacy`, and nothing reads them at test
time. The privacy-manifest plan (PLANS-DONE.md) verified them once (plutil lint, xcodebuild
read-back) but shipped no standing guard: a later edit that adds a second
`*UsageDescription` permission, adds a portrait orientation, or drops a required-reason API
declaration would pass `swift build` and `swift test` and surface only at App Store review
time — when Apple rejects the submission. The repo already has the precedent for this kind
of drift guard: `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift` reads checked-in
`Tools/` scripts by walking up from `#filePath` and fails `swift test` on drift.

**Approach.** One new test file; no source, project, or plist changes:

1. `Tests/DrumPadAppTests/ShippingManifestTests.swift` (new) — locate the repo root by
   walking up from `#filePath` (same helper shape as `AssetGeneratorMirrorTests.repoRoot`),
   parse both plists with `PropertyListSerialization.propertyList(from:options:format:)`
   (Foundation; no new dependency), and pin, each with a distinct failure message naming
   the promise it protects:
   - `DrumPad/Info.plist`: exactly one key ending in `UsageDescription` exists, it is
     `NSMicrophoneUsageDescription`, and its value is a non-empty string — the brief's
     "Microphone is the only permission".
   - `DrumPad/Info.plist`: `UISupportedInterfaceOrientations~ipad` contains exactly
     `UIInterfaceOrientationLandscapeLeft` and `UIInterfaceOrientationLandscapeRight` —
     landscape-only per the brief and `docs/ios-app.md`.
   - `DrumPad/PrivacyInfo.xcprivacy`: `NSPrivacyTrackingDomains` and
     `NSPrivacyCollectedDataTypes` are empty arrays — the "Data Not Collected" label;
     `NSPrivacyAccessedAPITypes` includes a `NSPrivacyAccessedAPICategoryUserDefaults`
     entry whose reasons contain `CA92.1` and a `NSPrivacyAccessedAPICategorySystemBootTime`
     entry whose reasons contain `35F9.1` — the two required-reason APIs the app actually
     uses (`UserDefaultsRemapStore`/`UserDefaultsVolumeStore` in
     `Sources/DrumPadApp/RemapStore.swift`/`VolumeStore.swift`; `AppState.defaultClock` and
     the `MicCapture.swift` deadline loop).
2. `docs/invariants.md` — a short new bullet (app-target section) pinning the guarantee:
   the shipping manifests' privacy/permission/orientation promises are read at test time
   and drift fails `swift test`; name `ShippingManifestTests.swift` as the pinning test.

Deliberately NOT pinned: the microphone usage string's exact wording (copy, not contract),
and the pbxproj resource wiring — the open BUGS.md entry owns pbxproj drift, and this plan
must not overlap it.

**Files touched.** `Tests/DrumPadAppTests/ShippingManifestTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

1. `swift test` passes on this macOS host with `ShippingManifestTests` green — pure
   Foundation plist parsing, no UIKit or iOS-only API (the host builds DrumPadApp for
   macOS, per L5's constraint).
2. Each pinned promise is asserted with its own failure message naming the promise (e.g.
   "Microphone is the only permission"), so a drifted plist fails the suite legibly rather
   than with a raw parse error.
3. The orientation assertion is exact: a plist carrying any orientation beyond the two
   landscape entries fails the test.
4. `docs/invariants.md` names `ShippingManifestTests.swift` as the pinning test for the
   manifests' guarantees.
5. No change to `Sources/`, `Package.swift`, `DrumPad.xcodeproj`, or either plist file;
   every existing test passes unchanged.

### Top-bar status read-out: testable status text and connection-dot label, wording pinned (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The main screen's top bar is the only place a player sees whether the
controller is connected and whether the pads are mapped: a status dot plus a
combined line like "Connected — Ready" / "Disconnected — Listening for pads…",
and an accessibility label on the dot ("Controller connected" /
"Controller disconnected"). Both strings live as private computed properties on
the `RootView` view body (`statusText`, and the inline ternary feeding
`.accessibilityLabel` on the `Circle`), so no host-side test can reach them and
the wording is unpinned — unlike every other read-out in the app, which is a
static pure formatter with a wording test (`GrownUpsSheet.activityRow`,
`GrownUpsSheet.recordedPadsRow`, pinned in
`Tests/DrumPadAppTests/AppStateRecordTests.swift`). A regression that swaps
"Ready"/"Listening for pads…" or drops the dot's accessibility label would ship
silently; VoiceOver users lose the connection announcement entirely.

**Approach.** Follow the `GrownUpsSheet` static-formatter precedent — no new
file, no behavior change, view logic moves out of the view body into
pure statics on `RootView` that tests can call:

1. `Sources/DrumPadApp/RootView.swift` — add two static formatters:
   - `static func statusText(connection: ConnectionStatus, isMapped: Bool) -> String`
     returning the existing combination, built from the same two switches
     ("Connected"/"Disconnected" and "Ready"/"Listening for pads…") joined with
     the existing " — " separator. Replace the private `statusText` computed
     property's body with a call passing `appState.connectionStatus` and
     `appState.isMapped` (or delete the property and call the static inline at
     its one `Text(statusText)` use site).
   - `static func connectionDotLabel(connection: ConnectionStatus) -> String`
     returning "Controller connected" for `.connected` and "Controller
     disconnected" for `.disconnected` — an exhaustive switch, no ternary.
     Replace the inline `.accessibilityLabel(...)` ternary on the dot's
     `Circle` with a call to it.
   `ConnectionStatus` is already imported by `RootView.swift` (the existing
   `connectionDotColor` switch uses it), so no import changes.
2. `Tests/DrumPadAppTests/RootViewStatusTests.swift` (new) — pin the exact
   wording of both formatters across all four `(connection, isMapped)`
   combinations and both dot labels, constructing `ConnectionStatus` values
   directly (the enum cases are public; no AppState construction needed).
3. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section: state that the top-bar status line and the dot's accessibility
   label are pure static formatters (`RootView.statusText(connection:isMapped:)`,
   `RootView.connectionDotLabel(connection:)`) and name
   `RootViewStatusTests.swift` as the pinning test.

No change to `ConnectionStatus`, `AppState`, the dot's color, the grid, or any
gesture — this is a pure extraction plus wording tests.

**Files touched.** `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/RootViewStatusTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.**

1. `RootView.statusText(connection: .connected, isMapped: true)` returns
   "Connected — Ready"; `( .connected, false )` returns "Connected —
   Listening for pads…"; `( .disconnected, true )` returns "Disconnected —
   Ready"; `( .disconnected, false )` returns "Disconnected — Listening for
   pads…" (em-dash separator with single spaces on each side, exactly as the
   current property produces).
2. `RootView.connectionDotLabel(connection: .connected)` returns "Controller
   connected"; `.disconnected` returns "Controller disconnected".
3. The top bar renders unchanged: the dot's `.accessibilityLabel` and the
   status `Text` now read through the two statics, and `swift build` succeeds
   with the existing view body otherwise identical (no color, layout, or
   gesture edits).
4. `swift test` passes with `RootViewStatusTests.swift` green and every
   existing test unchanged.

### Haptic feedback timing test: trigger fires on mapped strikes only (planned 2026-12-09 by the plan role) — retired 2026-12-09 by the plan role

**Retired 2026-12-09 by the plan role: the deliverable already exists on main — `Tests/DrumPadAppTests/AppStateTests.swift` holds `HapticsSpy` plus `testMappedStrikeThroughFeedFiresHapticsOnce`, `testUnmappedNoteAndNoteOffFireNoHaptics`, `testMidiDataFiresHapticsOnlyForMappedStrikes`, and `testDefaultHapticsKeepsExistingBehaviorUnchanged`, covering acceptance criteria 1-3 (the tests went into the existing file rather than a new one, which the plan itself allowed); the Haptics-seam bullet in `docs/invariants.md` (criterion 4) already names all four pinning tests. Verified by git grep at main 2026-12-09.**

**Goal.** `Sources/DrumPadApp/PadHaptics.swift` defines the haptics seam
(`PadHaptics` protocol, `SilentHaptics` default). The app triggers haptics on
mapped strikes, but there's no test pinning *when* `trigger()` fires — only the
seam's existence is tested (implicitly through `AppState` tests). A test should
pin the guarantee: haptics fire on a mapped pad strike (with audio), and do not
fire on an unmapped strike (no audio, no haptic). This prevents regressions
where haptics might fire on every MIDI event or never fire at all.

**Approach.** Add a test in `Tests/DrumPadAppTests/AppStateTests.swift` (or a
new `PadHapticsTimingTests.swift` if the existing file is too large) that:

1. Constructs an `AppState` with a fake `PadHaptics` that records `trigger()`
   calls.
2. Feeds a mapped MIDI event (a note that maps to a pad) and asserts
   `trigger()` was called once.
3. Feeds an unmapped MIDI event (a note outside the mapped range) and asserts
   `trigger()` was not called.

The test uses the existing test infrastructure (`AppState` test support, fake
seams) and follows the pattern of other `AppState` behavior tests.

**Files touched.** `Tests/DrumPadAppTests/AppStateTests.swift` or
`Tests/DrumPadAppTests/PadHapticsTimingTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**
1. A mapped strike (note maps to pad 5, for example) calls `trigger()` exactly
   once; the fake haptics seam records the call.
2. An unmapped strike (note outside the mapped range) does not call `trigger()`.
3. A strike on a pad with no audio override (no recording) still triggers
   haptics — haptics are tied to the strike, not to the audio source.
4. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section (or add a new "Haptics" section) with a line pinning "haptics fire
   on mapped strikes only" and naming the pinning test.
5. `swift build` and `swift test` pass with the new tests green.

### Test coverage for MIDIService endpoint registry (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `Sources/DrumPadCore/MIDIService.swift` contains `EndpointRegistry`,
a pure-logic class that tracks MIDI endpoints as they appear and disappear
(with first-seen ordering, in-place updates on reappearance, and no-op removals
of unknown ids). While `EndpointRegistry` is tested indirectly through
`PortSelectionTests.swift` (which tests `PortSelector` and uses the registry as
a dependency), the registry itself lacks a dedicated test file pinning its
contract directly. The registry is 54 lines of pure logic with three public
methods (`endpointAppeared`, `endpointDisappeared`, `currentEndpoints`), and its
behavior is critical to MIDI connection stability. A dedicated test file would
isolate the registry's contract from `PortSelector`'s qualification logic and
make the guarantee explicit.

**Approach.** Add `Tests/DrumPadCoreTests/MIDIServiceTests.swift` pinning
`EndpointRegistry`'s three documented guarantees:

1. `endpointAppeared` appends a new endpoint in first-seen order.
2. `endpointAppeared` on an existing id updates it in place without reordering.
3. `endpointDisappeared` removes the endpoint; removing an unknown id is a no-op.

The tests construct `MIDIEndpointInfo` values directly (the struct is public and
trivial to construct), call the registry methods, and assert the resulting
`currentEndpoints()` array. No mocking or fakes needed — this is pure value-type
bookkeeping.

**Files touched.** `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**
1. `testEndpointAppearedAppendsInFirstSeenOrder`: register three endpoints
   (A, B, C); `currentEndpoints()` returns `[A, B, C]` in that order.
2. `testEndpointAppearedUpdatesExistingInPlace`: register A, B; re-register A
   with updated info (different name or `isSource` flag); `currentEndpoints()`
   returns `[A', B]` (A updated, still first).
3. `testEndpointDisappearedRemovesEndpoint`: register A, B, C; remove B;
   `currentEndpoints()` returns `[A, C]`.
4. `testEndpointDisappearedUnknownIdIsNoOp`: register A; remove "ZZZ";
   `currentEndpoints()` returns `[A]`.
5. `docs/invariants.md` — extend the "ConnectionTracker + MIDIService" section
   with a line pinning `EndpointRegistry`'s three guarantees and naming
   `MIDIServiceTests.swift`.
6. `swift build` and `swift test` pass with the new tests green.

### Sound survives an audio interruption: restart the engine after interruptions and route changes (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** On iOS, an audio interruption (Siri, a call, an alarm, another app
playing sound) stops `AVAudioEngine`, and a route change can stop it too. Today
nothing ever restarts it: `AudioPlayback.start()` runs once at launch
(`AppState.launch` calls `playback.start()`, then stores the playback in
`state.audio`), and after an interruption the pads are silent for the rest of
the session — a relaunch is the only recovery. A child (or a parent) strikes a
pad, hears nothing, and the app looks broken. PLAN.md §12 criterion 1 ("all 16
pads trigger the right sounds") must hold for the whole session, not just the
first.

**Approach.** A small app-layer recovery seam, following the existing
`AudioSessionConfiguring` / `#if os(iOS)` factory pattern in
`Sources/DrumPadApp/AudioSessionConfig.swift` and the restart-on-`stoppedHandler`
precedent in `Sources/DrumPadApp/PadHaptics.swift`:

1. `Sources/DrumPadApp/AudioPlayback.swift` — add `func restartIfStopped()`: when
   `engine.isRunning == false`, call `engine.start()` again (the preloaded graph
   survives; only the running flag is lost). Expose `var isRunning: Bool`
   (read-through to `engine.isRunning`) so tests can observe it through a fake.
2. `Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new) — an
   `AudioInterruptionHandling`-style seam: a protocol `AudioInterruptionRecovering`
   with `func startObserving(on: AudioPlayback)` and a no-op default (like
   `NoAudioSessionConfig`). The iOS implementation (`#if os(iOS)`) registers
   `NotificationCenter` observers for `AVAudioSession.interruptionNotification`
   and `AVAudioEngineConfigurationChangeNotification`; on an interruption that
   ends with `.shouldResume`, or on a configuration change, it calls
   `playback.restartIfStopped()`. A `launchDefaultAudioInterruptionRecovery()`
   factory returns the iOS observer or the no-op everywhere else — the exact
   shape of `launchDefaultAudioSessionConfig()`.
3. `Sources/DrumPadApp/AppState.swift` — in `launch`, after `playback.start()`
   succeeds, wire the recovery observer to the playback (one line: wire the
   injected `audioInterruptionRecovery:` parameter — defaulted to the
   no-op — to the started playback). No behavior change for tests/previews:
   the default stays silent.
4. `docs/invariants.md` — extend the AppState audio-seam section
   ("Audio seam (app-target playback, plan part 3/5)") with the new guarantee
   and name the pinning tests; update the coverage index's AppState line to
   name `AudioInterruptionRecovery.swift`.

No change to `AVAudioSession` configuration, to the recording path, or to
`MicCapture` — this is playback-side recovery only.

**Files touched.** `Sources/DrumPadApp/AudioPlayback.swift`,
`Sources/DrumPadApp/AudioInterruptionRecovery.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AudioInterruptionRecoveryTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.**

1. A fake `AVAudioEngine`-free test double of the playback seam reports
   `isRunning == false` after a simulated interruption; calling
   `restartIfStopped()` flips it back to `true`, and a subsequent
   `play(pad:gain:)` on that pad schedules its buffer again (observable via the
   test double's scheduled-play record). A strike after recovery is heard — the
   outcome path (`AppState.feed` → `audio.play`) runs the recovered playback.
2. `restartIfStopped()` while the engine is still running is a no-op: the test
   double's start count does not increase.
3. The iOS observer, given a simulated interruption-end notification carrying
   `.shouldResume`, calls `restartIfStopped()` exactly once; an interruption-end
   without `.shouldResume` does not restart.
4. On a macOS host (no `AVAudioSession`), `launchDefaultAudioInterruptionRecovery()`
   returns the no-op and a launch that simulates an interruption changes
   nothing: no crash, no restart call, and the existing launch tests still pass
   unchanged.
5. `AppState.launch` with a fake playback and a fake recovery observer wires
   them together: the observer receives the playback exactly once at launch.
6. `swift build` and `swift test` pass with the new tests green.

— Deviations from the approach, both
forced by testability: the recovery seam takes the playback through a small
`AudioPlaybackRestarting` protocol (`isRunning` / `restartIfStopped`) instead
of the concrete `AudioPlayback`, so the criterion-1 test double can stand in
for the engine; and `launch` has no playback-injection seam, so the
criterion-5 test pins that the injected fake observer receives the real
started `AudioPlayback` exactly once. The interruption userInfo keys/values
are plain strings (the Swift constants are deprecated on iOS 27, macOS has no
`AVAudioSession`), and the parsing handlers are platform-free so the macOS
test host pins the same logic the iOS build runs.

### Recording countdown: the recording pad shows the seconds left before the 8 s auto-cap (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §8: recording "arms (red pulse)" and stops at "8 s
auto-cap". Today the pad turns solid red (`RootView.padFillColor`) and the
cap fires silently — a grown-up (or a child watching) has no way to see how
much recording time is left, and the cut-off at 8 s arrives with no warning.
The core already tracks the recording's start time (`RecordingSession`.
`recordingStartTime`, set exactly while `state == .recording`) and the app
already drives a 0.1 s ticker into `AppState.tickRecordGesture()`
(`DrumPadApp.flashTimer`), so a countdown read-out needs no new timer — only
a remaining-time surface and a rendered number.

**Approach.** One read-out path, core to pad:

1. `Sources/DrumPadCore/RecordingSession.swift` — add
   `func recordingRemaining(now: Double) -> Double?`: `nil` unless
   `state == .recording` (and `recordingStartTime` is set — the same
   drifted-state guard `tick(now:)` uses); otherwise
   `max(0, RecordingSession.autoCapSeconds - (now - recordingStartTime))`.
   No new state, no behavior change to `tick`/`padDown`/`padUp`.
2. `Sources/DrumPadCore/PadSession.swift` — expose it publicly next to
   `recordingPad`: `public func recordingRemainingSeconds(now: Double) ->
   Double? { recording.recordingRemaining(now: now) }`. New public method on
   the existing class; nothing internal is widened (the L2 visibility lesson
   does not apply — `recording` stays private, only a new read-out is added).
3. `Sources/DrumPadApp/AppState.swift` — `@Published private(set) var
   recordingSecondsRemaining: Double?`, refreshed inside the existing
   `tickRecordGesture()` (which already runs every 0.1 s from
   `DrumPadApp.flashTimer`): assign
   `session.recordingRemainingSeconds(now: now())` only when it differs from
   the current value (the same assign-only-if-changed guard the other
   mirrors use), so idle ticks do not republish. The existing
   `onRecordingPadChange(nil)` path already fires on stop/auto-cap; the
   mirror's own recompute returns `nil` there, so the countdown clears
   itself on the next tick — no extra wiring needed.
4. `Sources/DrumPadApp/RootView.swift` — in the pad view, when
   `appState.recordingPad == index` (the red-pad branch of `padFillColor`),
   overlay `Text("\(Int(ceil(appState.recordingSecondsRemaining ?? 0)))")`
   in white, bold, centered on the pad: "8", "7", … "1" as the recording
   ages, disappearing when the mirror is `nil` (gesture not recording).
   Pure read-out of the AppState value — the view adds no timing logic.
5. `docs/invariants.md` — extend the RecordingSession section with the
   remaining-time guarantee (nil unless recording, clamped at 0, computed
   from `recordingStartTime`) and its pinning tests; extend the app-layer
   mirror list with `recordingSecondsRemaining` and note it refreshes on
   the existing 0.1 s record tick.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadCoreTests/RecordingSessionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. Core: a fresh `RecordingSession` reports `recordingRemaining(now:) ==
   nil`; a candidate long-press (pressed, below the 0.6 s threshold) still
   reports `nil`; after the tick that arms the recording at t=0.6 the call
   at t=0.6 reports 8.0, at t=4.6 reports 4.0, at t=8.0 (7.4 s into the
   cap) reports 0.6, and at the cap instant t=8.6 reports 0.0 — a `now`
   past the cap clamps at 0.0, never negative; after a manual `padUp()`
   stop it reports `nil` again.
2. `PadSession.recordingRemainingSeconds(now:)` reports the same values
   through the public surface: `nil` before arming, 8.0 at the arm tick,
   `nil` after `release()`.
3. App mirror: with the test harness's driven clock (the existing
   `RecordKit` in `AppStateRecordTests.swift`), after arming a recording at
   clock t and calling `tickRecordGesture()` at t+2.0,
   `state.recordingSecondsRemaining == 6.0`; at t+7.0 it is 1.0; after the
   auto-cap tick (t+8.6) it is `nil`; a freshly constructed `AppState`
   reports `nil`. Two consecutive idle ticks do not republish (the mirror
   stays `nil`).
4. The grid shows the countdown over the recording pad — pinned at the
   AppState level (criterion 3), the RootView overlay being a pure read-out
   of `recordingSecondsRemaining` with `ceil`, so "8…1" is what a user sees
   while the red pad records and nothing once it stops.
5. No behavior change: the arm/release/auto-cap lifecycle is untouched —
   every existing record test in `AppStateRecordTests.swift` and
   `RecordingSessionTests.swift` passes unchanged; `swift build` and
   `swift test` pass with the new tests green.

*Implemented 2026-12-09 by the feature role: criterion 1's example times corrected — armed at
 t=0.6, so t=8.0 leaves 0.6 s and the auto-cap fires at t=8.6 (the original "t=8.0 reports 0.0"
 conflated the cap instant with 8 s after the arm); the criterion-2 PadSession public-surface
 test lives in `Tests/DrumPadCoreTests/PadSessionTests.swift`, added to Files touched.*

### Connected controller name: a grown-ups-sheet Connection row showing which MIDI endpoint the app sees (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The brief's core connection risk is "pair inside the app, not iOS
Settings — Settings-level pairing is known to break the app connection",
but once the dot turns green a grown-up has no way to confirm *which*
endpoint the app registered: a stale or wrong Bluetooth MIDI pairing can
leave the app "Connected" to something that is not the SMC-PAD (or the dot
reflects an endpoint whose notes never arrive). Grep confirms no endpoint
name is surfaced anywhere in `Sources/DrumPadApp/` or `docs/` — the only
name-bearing surface is the planned controller-activity log (per-event),
not the connection state. `MIDIEndpointInfo.name` already reaches
`PadSession` via `endpointAppeared(_:)`/`midiData(endpointID:endpointName:
bytes:)`, and `EndpointRegistry.currentEndpoints()` keeps those names in
first-seen order — the data exists, only the read-out does not.

**Approach.** One read-out path, core to sheet:

1. `Sources/DrumPadCore/ConnectionTracker.swift` — add
   `var connectedControllerName: String?`: `nil` when the registry is
   empty, otherwise the `name` of the first-registered endpoint
   (`registry.currentEndpoints().first?.name`), so a reappearance that
   updates an endpoint in place (registry already updates info in place
   without reordering) refreshes the name too.
2. `Sources/DrumPadCore/PadSession.swift` — expose it publicly next to
   `connectionStatus`: `public var connectedControllerName: String?
   { tracker.connectedControllerName }`. New public API on the existing
   class, no internal-visibility change (L2 does not apply: nothing
   internal is being widened, only a new public read-out).
3. `Sources/DrumPadApp/AppState.swift` — `@Published private(set) var
   connectedControllerName: String?`, initialized from the session in
   `init` alongside `connectionStatus`, and mirrored in `sync()` with the
   same assign-only-if-changed guard as the other mirrors (so every
   existing call site — `midiData`, `midiEndpointAppeared`,
   `midiEndpointDisappeared`, `feed` — refreshes it for free).
4. `Sources/DrumPadApp/GrownUpsSheet.swift` — in the "Connection"
   section, above the "How to connect" button, a plain row: when
   `appState.connectedControllerName` is non-nil,
   `Text("Connected controller: \(name)")`; when nil,
   `Text("No controller connected")`. Plain tap-free text: it displays
   state, changing nothing, same harmlessness class as reading About.
   Update the section's doc comment to name the row.
5. `docs/invariants.md` — extend the "ConnectionTracker + MIDIService"
   section with the guarantee (first-registered endpoint's name, nil when
   disconnected, updates in place on reappearance) and its pinning tests;
   extend the app-layer section's mirror list with
   `connectedControllerName`.

**Files touched.** `Sources/DrumPadCore/ConnectionTracker.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadCoreTests/ConnectionTrackerTests.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**
1. Core: a fresh `ConnectionTracker` reports `connectedControllerName ==
   nil`; after `endpointAppeared(MIDIEndpointInfo(id: "a",
   name: "SMC-PAD", ...))` it is `"SMC-PAD"`; a second endpoint with a
   different name does not change it (first-seen order); removing the
   last endpoint returns it to `nil`.
2. Core: re-appearing the same id with a different name (registry's
   in-place update) changes the reported name without a status change.
3. `PadSession` exposes the same value through its public
   `connectedControllerName`: after `endpointAppeared` with name
   "SMC-PAD" the session reports "SMC-PAD"; after `endpointDisappeared`
   of the last endpoint it reports `nil`.
4. App mirror: after `state.midiEndpointAppeared(id: "smc",
   name: "SMC-PAD")`, `state.connectedControllerName == "SMC-PAD"`; after
   `state.midiEndpointDisappeared(id: "smc")` it is `nil`; a strike via
   `feed(note:velocity:)` (which registers the simulated endpoint named
   "Simulated SMC-PAD") reports "Simulated SMC-PAD". A freshly
   constructed `AppState` reports `nil`.
5. The GrownUpsSheet Connection section shows "Connected controller:
   SMC-PAD" while connected and "No controller connected" while not —
   pinned at the AppState level (criteria 4), the sheet row being a pure
   read-out of that value.
6. No behavior change: every existing connection, strike, remap, record,
   and volume test in `Tests/` passes unchanged; `swift build` and
   `swift test` pass with the new tests green.

### Which pads hold session recordings: a grown-ups-sheet row listing this session's recorded pads (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The grown-ups sheet's Recordings section offers only "Restore pad
sounds" (long-press gated), with no way to see what it would discard, and a
recorded pad looks identical to a kit pad on the grid — an override swaps the
buffer, not the `KitSound`, so colors never change (`AppState.kitSound(forPad:)`
doc comment pins this). A grown-up deciding whether to restore, or wondering
"did my recording actually take?", has no read-only answer. This adds that
answer: a row listing the pads recorded this session, in-memory only, inside
the existing gate.

**Approach.**
1. `Sources/DrumPadCore/PadSession.swift` — add
   `public func recordedPads() -> [Int]`: walk `PadLayout.padRange` (the
   grid's 16 indices) and return the pads for which `pool.hasOverride(pad:)`
   is true, ascending. No visibility change is needed: `VoicePool.hasOverride`
   is internal to DrumPadCore and `PadSession` lives in the same module.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var
   recordedPads: [Int]` (init `[]`), mirror it in `sync()` with the existing
   change-guard pattern (`let recorded = session.recordedPads()` / assign only
   on change), and call `sync()` from the `recording.onOverrideCommit`
   closure — today that closure only does `audio.replace(pad:samples:)`, so
   the mirror would stay stale until the next strike.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — in the "Recordings" section,
   above "Restore pad sounds", a plain read-only row: "Recorded this session:
   3, 7" (1-based numbers joined with ", ", matching the grid's 1…16 labels)
   when `appState.recordedPads` is non-empty, else "No recordings yet — pads
   play their kit sounds." A plain tap-free text row: read-only and in-memory,
   same harmlessness class as reading About, so no long-press gate. Update the
   file's and section's doc comments to name the row.
4. `docs/invariants.md` — extend the "PadSession record integration" section
   with the `recordedPads()` guarantee and the AppState mirror, and the
   "RootView + GrownUpsSheet + DrumPadApp" section with the row's wording and
   its pinning tests.

No change to the record gesture, the audio seam, or persistence — the row is
a pure read of state the session already holds.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRecordTests.swift`, `docs/invariants.md`.

**Acceptance criteria.**

1. Core: with overrides set on pads 2 and 5 via the existing test hook
   (`session.pool.setOverride(_:forPad:)`, as PadSessionTests already uses),
   `session.recordedPads() == [2, 5]`; pads without overrides never appear;
   after `resetOverrides()`, `recordedPads() == []`.
2. App mirror: in an `AppStateRecordTests`-style record flow with the fake
   mic, once the gesture commits an override for a pad,
   `appState.recordedPads` contains that pad without any further strike
   (the commit callback refreshes it); after `restorePadSounds()` it is empty
   again.
3. Wording: with `recordedPads == [2, 6]` the Recordings section shows
   "Recorded this session: 3, 7" (1-based, matching the grid labels); with
   none it shows "No recordings yet — pads play their kit sounds.".
4. No persistence: a freshly constructed `AppState` starts with an empty
   `recordedPads`, and nothing in the new path touches `UserDefaults` — the
   existing persistence tests pass unchanged.
5. Recording changes no routing or playback behavior: every existing strike,
   remap, record, and volume test in `Tests/` passes unchanged.
6. `swift build` and `swift test` pass with the new tests green.

### Controller activity monitor: a grown-ups-only live log of every MIDI event the app receives (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md M0's exit criterion is "Pad note port + note ranges identified
on real hardware; quirks documented", and §13 rates "Note numbers differ across
presets/banks/firmware" as a High risk — but the app has no way to show what the
controller is actually sending (grep for monitor/diagnostic/note-log across
`Sources/`, `docs/`, and both archives finds nothing). A grown-up striking pads
while watching a live log can identify each preset's note numbers, see the fixed
velocity 127, and diagnose "pads silent" (is a note arriving at all? is it
mapped?). Read-only and in-memory, so it adds no persisted surface and no
child-accessible chrome: it lives entirely inside the existing ⚙️ gate.

**Approach.**
1. `Sources/DrumPadApp/MIDIActivityLog.swift` (new) — `struct MIDIActivityEntry`
   (`endpointName: String`, `note: Int`, `velocity: Int`, `pad: Int?` — the
   routed pad index, nil when the event mapped to no pad) and a
   `MIDIActivityLog` value type holding a newest-first array capped at a
   `static let capacity = 32` constant: `append(_:)` evicts the oldest beyond
   capacity, `clear()` empties. No clock, no persistence — insertion order is
   the record.
2. `Sources/DrumPadApp/AppState.swift` — store a `MIDIActivityLog`, expose
   `@Published private(set) var midiActivity: [MIDIActivityEntry]` (mirrored in
   `sync()` alongside the other published mirrors). Record every decoded event
   at the top of the shared routing point `routeStrike(_:from:)` — the one
   private funnel both real-hardware (`midiData(endpointID:endpointName:bytes:)`)
   and test-harness (`feed(note:velocity:)`) paths pass through — with
   `pad` taken from the routing outcome (`outcome?.pad`; nil for discovery
   feeds, unmapped notes, velocity-0 releases, and learn-mode-consumed
   strikes). No change to what routing returns or plays.
3. `Sources/DrumPadApp/GrownUpsSheet.swift` — a new "Controller activity"
   section (after "Connection") listing `appState.midiActivity` newest-first as
   rows like "Note 60 · vel 100 · pad 5" or "Note 24 · vel 127 · unmapped",
   plus a plain-tap "Clear" button calling `appState.clearMIDIActivity()`. A
   plain tap is correct here: the sheet's own gate rule covers persisted and
   destructive changes, and this log is read-only, in-memory, and vanishes on
   relaunch — same harmlessness class as reading About. Update the section's
   doc comment to name the new section.
4. `docs/invariants.md` — extend the "RootView + GrownUpsSheet + DrumPadApp"
   section with the monitor's guarantee (capped, newest-first, in-memory,
   records every decoded event) and its pinning tests; add
   `MIDIActivityLog.swift` to the coverage index.

Touches the same files as the two queued entries (restore-pad-sounds, audio
interruption) but in disjoint regions: a new sheet section and a hook inside
`routeStrike`, not the Remap section or `launch`.

**Files touched.** `Sources/DrumPadApp/MIDIActivityLog.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`,
`Tests/DrumPadAppTests/MIDIActivityLogTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.**
1. After discovery completes (16 notes fed) and a mapped note arrives through
   `midiData(endpointID:endpointName:bytes:)` with endpoint name "SMC-PAD",
   `appState.midiActivity.first` is an entry with `endpointName == "SMC-PAD"`,
   that note, that velocity, and `pad` equal to the pad the strike routed to.
2. A note that maps to no pad (struck during discovery, or outside the mapped
   set) is still recorded, with `pad == nil` — a grown-up can see the controller
   is sending while nothing is mapped. Velocity-0 releases are recorded too.
3. The log is capped: after `capacity + 8` events, `midiActivity.count ==
   capacity`, the first entry is the most recent event, and the earliest 8 are
   gone.
4. `clearMIDIActivity()` empties the log; the next strike records exactly one
   fresh entry. A freshly constructed `AppState` starts with an empty log — no
   store is read or written (the log never touches `UserDefaults`).
5. Recording the log changes no routing behavior: every existing strike,
   remap, record, and volume test in `Tests/DrumPadAppTests/` passes unchanged.
6. `swift build` and `swift test` pass with the new tests green.

### Restore pad sounds: a grown-ups control that undoes this session's recordings without relaunch (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** A parent can restore every recorded pad to its kit sound mid-session. Today the only way is restarting the app, even though `PadSession.resetOverrides()` (Sources/DrumPadCore/PadSession.swift) already exists and is core-tested — `grep -rn resetOverrides Sources/DrumPadApp/` shows no app-layer caller.

**Approach.**
1. `Sources/DrumPadApp/AppState.swift` — add `func restorePadSounds()` that calls `session.resetOverrides()` then `sync()`. No persistence, no published-state change beyond the existing mirrors (the reset is per-strike observable via `PadSessionOutcome.voiceIsOverride`).
2. `Sources/DrumPadApp/GrownUpsSheet.swift` — add a long-press-gated (~0.6 s, same `remapLongPressSeconds` idiom) "Restore pad sounds" row calling `appState.restorePadSounds()`. Long-press because it discards the session's recordings, matching the sheet's destructive-action gate; a plain tap must never do it.
3. `docs/invariants.md` — update the AppState and RootView + GrownUpsSheet sections with the new guarantee and its pinning tests.

**Files touched.** `Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift` (chosen over a new file so the record harness is reused, not duplicated), `docs/invariants.md`, and — discovered during implementation — `Sources/DrumPadCore/PadSession.swift`, where `resetOverrides()` had to become `public` because `AppState` lives in a separate module.

**Acceptance criteria.**
1. Using the record test harness (fake mic, driven clock): record an override on pad 3 (strike reports `voiceIsOverride == true`), call `restorePadSounds()`, strike pad 3's mapped note again — the outcome reports `voiceIsOverride == false`, and the strike's gain matches the kit-default voice path.
2. `restorePadSounds()` on a session with no recordings changes nothing observable: subsequent strikes behave identically to before the call.
3. `restorePadSounds()` leaves remap bindings, master volume, and flash state intact: a strike of a remapped pad still routes to the remapped pad after the call.
4. The grown-ups sheet shows a "Restore pad sounds" row gated by a long press; the view code contains no plain-tap path that calls `restorePadSounds()`.

### Asset-generator mirror guard: a test that pins the `Tools/` scripts' mirrored `KitPalette` constants against the real ones (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift` cannot import
`DrumPadCore` (plain `swift` scripts), so each mirrors the palette by hand: `let padCount = 16`,
`let saturation = 0.75`, `let brightness = 0.9`, and the hue formula `Double(index) / Double(padCount)`.
Nothing verifies these mirrors against `KitPalette.saturation`, `KitPalette.brightness`, and
`KitSound.allCases.count` — change any of them in the core and the shipped app icon / launch screen
silently render stale colors. The only protection today is prose ("Update both if KitPalette
changes" in each script header; "Regenerate … after any KitPalette change" in `docs/ios-app.md`).
A test makes the mirror a checked contract instead of a remembered one.

**Approach.** One new test file, `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift`, that
reads both scripts as text and asserts the mirrored values match the core:

1. Locate the repo root from `#filePath` (walk up from the test file's directory) and read
   `Tools/make_app_icon.swift` and `Tools/make_launch_screen.swift` with `String(contentsOfFile:)`.
   Plain Foundation, no new dependencies.
2. For each script, parse the three mirror declarations (`let padCount = <int>`,
   `let saturation = <double>`, `let brightness = <double>` — a small line-scan for the
   `let <name> = <value>` prefix is enough; no Swift parser needed) and assert:
   - parsed `padCount` equals `KitSound.allCases.count`,
   - parsed `saturation` equals `KitPalette.saturation`,
   - parsed `brightness` equals `KitPalette.brightness`.
3. Assert each script still contains the hue-formula line `Double(index) / Double(padCount)`
   (the mirror of `KitPalette.hue(for:)`'s index/count division) — a substring check, since a
   rewritten formula is the other half of drift.
4. Failure messages name the script and the mismatched constant so a drift report points
   straight at the fix ("make_app_icon.swift: saturation 0.5 != KitPalette.saturation 0.75 —
   update the script and re-run it; see docs/ios-app.md").
5. `docs/invariants.md`: extend the KitAssignment + KitPalette section with one bullet — the
   asset generators' mirrored constants are pinned by `AssetGeneratorMirrorTests` — and name the
   test, matching the section's existing guarantee-names-test shape.

No production code changes; the scripts keep their hand mirrors (a plain script cannot import the
package module), but drift now fails `swift test` instead of shipping.

**Files touched.** `Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

- On main's tip, the new tests pass: both scripts' parsed `padCount`/`saturation`/`brightness`
  equal `KitSound.allCases.count`, `KitPalette.saturation`, `KitPalette.brightness`, and each
  script contains the `Double(index) / Double(padCount)` hue-formula line.
- Given a script whose `let saturation` value is edited to differ from `KitPalette.saturation`,
  the test fails with a message naming that script file and the constant (verify by a temporary
  local edit, then revert — do not commit the edit).
- Given a script missing one of the three mirror declarations, the test fails rather than
  silently passing (a missing line is drift too).
- `docs/invariants.md`'s KitPalette section names `AssetGeneratorMirrorTests` as pinning the
  mirror guard.
- `swift build` and `swift test` pass with the new tests green.

### App version in the grown-ups sheet's About section (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** A parent or support contact can see which build of the app they are running. Today the
About section (`Sources/DrumPadApp/GrownUpsSheet.swift`, `Section("About")`) shows only the kit
name and the recordings-are-memory-only line; nothing in `Sources/DrumPadApp` reads any bundle
version key (grep for `CFBundleShortVersionString` / `appVersion` in Sources matches nothing).
The app's Info.plist (`DrumPad/Info.plist`) already carries `CFBundleShortVersionString` /
`CFBundleVersion`, populated from `MARKETING_VERSION` in the Xcode project.

**Approach.** Mirror the existing `kitName` seam (documented in `docs/invariants.md`'s chrome
section) — a defaulted, immutable string on `AppState` plus a forwarding parameter on `launch`:

1. New small file `Sources/DrumPadApp/AppVersion.swift`: a `Bundle`-reading seam,
   `enum AppVersion { static func summary(from bundle: Bundle = .main) -> String }` that returns
   `CFBundleShortVersionString` when the key exists (non-empty String), else
   `CFBundleVersion` when that exists, else the fixed fallback `"Version unavailable"`. Pure
   Foundation, injectable `Bundle` so tests can drive it without the app bundle.
2. `Sources/DrumPadApp/AppState.swift`: store `appVersion: String` alongside `kitName` (immutable
   for a state's life), with an `init` parameter defaulting to `AppVersion.summary()` and a
   matching defaulted parameter on `launch` forwarded to `init` — exactly the `kitName` pattern.
3. `Sources/DrumPadApp/GrownUpsSheet.swift`: the About section gains one line
   `Text(appState.appVersion)` under the kit name (or combined with it, implementer's choice;
   the exact text is not the contract, the presence of the version string is).
4. `docs/invariants.md`: extend the chrome section's `kitName` guarantee to state that
   `appVersion` is fixed for a state's life, defaults to the bundle's short version with the
   `"Version unavailable"` fallback, and is shown in the About section; name the pinning tests.

No new dependencies; no visibility changes needed (all app-layer).

**Files touched.** `Sources/DrumPadApp/AppVersion.swift` (new), `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadAppTests/AppVersionTests.swift` (new),
`docs/invariants.md`.

**Acceptance criteria.**

- Given a `Bundle` stub whose Info dictionary has `CFBundleShortVersionString = "1.2"`,
  `AppVersion.summary(from:)` returns `"1.2"`.
- Given a bundle stub with only `CFBundleVersion = "345"`, it returns `"345"`.
- Given a bundle stub with neither key (or an empty-string short version), it returns
  `"Version unavailable"`.
- Given an `AppState` built with `appVersion: "1.2"`, `state.appVersion` is `"1.2"`; given no
  argument, it equals `AppVersion.summary()` (same defaulting shape the existing
  `testKitNameDefaultsToDefaultKitNameAndForwardsArgument` pins in AppStateTests.swift).
- The grown-ups sheet's About section renders the state's `appVersion` value (the view reads
  `appState.appVersion`; a unit test on the view is not required — the invariant doc pins the
  wiring).
- `swift build` and `swift test` pass with the new tests green.

### Licenses pass: a `docs/licenses.md` provenance record proving the app ships zero third-party licensing baggage (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md M5 lists "licenses pass" as a milestone item, and the brief requires
"Prefer procedurally synthesized or CC0 sounds; no licensing baggage" — but no written
record of the app's provenance exists anywhere in the repo (grep for "licens" matches only
the brief/PLAN lines themselves; there is no LICENSES file or doc). The privacy-label half
of M5 shipped (`DrumPad/PrivacyInfo.xcprivacy`); this plan closes the licenses half with a
provenance record that a reviewer, an App Store reviewer, or a future contributor can check
against the tree with the commands the record itself lists.

**Approach.** Docs-only; no source, test, or project-file changes. Create
`docs/licenses.md` recording the provenance of every artifact class the app ships, each
statement backed by a re-runnable verification command quoted in the doc:

1. **Kit sounds** — all 16 are procedurally synthesized in-repo: the catalog is
   `KitSound.allCases` (`Sources/DrumPadCore/KitSound.swift`), each case's `SynthSpec`
   `render` closure calls a renderer in `Sources/DrumPadCore/SynthKitDrums.swift` (8 drum
   cases) or `Sources/DrumPadCore/SynthKitFun.swift` (8 melodic/fun cases), dispatched by
   `SynthKit.render`. Verification: the repo tracks zero audio files
   (`git ls-files` filtered for `wav|aif|aiff|mp3|m4a|flac|ogg|aac` returns nothing —
   confirmed empty 2026-12-09).
2. **App icon** — generated by the repo-owned deterministic script
   `Tools/make_app_icon.swift` (mirrors `KitPalette`); regeneration command already
   documented in `docs/ios-app.md`.
3. **UI chrome** — SwiftUI with system fonts and SF Symbols (e.g. `gearshape` in
   `RootView.swift`): Apple system frameworks, nothing redistributed. Verification: the
   complete set of non-`DrumPadCore` imports across `Sources/` is Foundation, AVFoundation,
   CoreMIDI, SwiftUI, UIKit, CoreHaptics — all Apple system frameworks (confirmed by grep
   2026-12-09).
4. **Dependencies** — `Package.swift` declares no external packages (no `.package(` entry;
   confirmed by grep 2026-12-09), so there are no third-party sources, binaries, or
   redistribution obligations.
5. **User recordings** — in-memory only, never persisted or shared (the record-gesture
   contract in `RecordingSession`/`VoicePool.setOverride` and the App Store privacy manifest
   agree); stated here because it backs the "Data Not Collected" label.
6. **Future rule** — the optional v1.5 CC0 one-shot pack (PLAN.md §9) must add a per-asset
   attribution line to this file before any bundled non-procedural sound ships.

Also add one pointer line to `docs/ios-app.md`'s "What is where" list linking to
`docs/licenses.md`, so the record is discoverable from the deployment doc.

**Files touched.** `docs/licenses.md` (new), `docs/ios-app.md` (one pointer line).

**Acceptance criteria.**

1. `docs/licenses.md` exists and covers all six artifact classes above (sounds, icon, UI
   chrome, dependencies, recordings, future-pack rule), each with its provenance statement
   and the quoted verification command a reader can re-run.
2. The sounds section names `KitSound.swift` as the catalog and both renderer files
   (`SynthKitDrums.swift`, `SynthKitFun.swift`) and states that all 16 cases render
   procedurally — verified by reading the `render` closures, not by running audio.
3. The quoted verification commands produce the stated results when run at main's tip: the
   audio-file grep returns nothing and the `.package(` grep returns nothing.
4. `docs/ios-app.md`'s "What is where" list contains a line linking to `docs/licenses.md`;
   no other content of that file changes.
5. `git diff` touches only `docs/licenses.md` and `docs/ios-app.md`.
6. `swift build` passes (docs-only change; run to confirm nothing else moved).

### Branded launch screen: replace the blank `UILaunchScreen` with the dark pad-grid identity (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `DrumPad/Info.plist` carries an empty `UILaunchScreen` dictionary — deliberately
left blank by the merged iPad-launch scaffold plan ("No app icon yet — leave the default;
icon work is a separate future entry"), and the follow-up AppIcon entry shipped the icon but
not the launch screen. Result: every launch shows iOS's default plain-white launch screen
before the app's dark 4×4-grid UI appears — a visible white flash that clashes with the
product identity (the icon is a dark-background pad grid) and reads as broken to a child.
Grep confirms no launch-image/launch-screen asset or key exists anywhere
(`DrumPad/Assets.xcassets` holds only `AppIcon.appiconset`; `docs/ios-app.md` line 38 still
says "empty launch screen").

**Approach.** Mirror the merged AppIcon pattern: a deterministic CoreGraphics generator
script plus committed asset output, wired through `Info.plist`. No Swift source changes.

1. **`Tools/make_launch_screen.swift`** (new) — standalone script run with
   `swift Tools/make_launch_screen.swift` on this macOS host, modeled on
   `Tools/make_app_icon.swift`: same mirrored `KitPalette` hue formula (hue = Double(i)/16,
   saturation 0.75, brightness 0.9 — update both if `KitPalette` changes, as that script's
   header documents), same dark background (sRGB 0.09, 0.09, 0.11), same 4×4 rounded-pad
   grid drawing, same byte-identical-across-runs PNG writing (no metadata). Output: one
   2048×1536 (4:3 iPad landscape) PNG — the grid centered on the dark background, drawn at
   the icon's proportions so the launch art matches the home-screen icon — plus the
   imageset `Contents.json` (single universal 1x image, `LaunchScreen.png`).
2. **`DrumPad/Assets.xcassets/LaunchBackground.colorset`** (new, committed by hand) — one
   color, sRGB 0.09/0.09/0.11, matching the generator's background, so the launch screen's
   backdrop is dark even where the image does not cover. `DrumPad.xcodeproj` references the
   whole `DrumPad/Assets.xcassets` folder (`PBXFileReference ... folder.assetcatalog`), so
   new contentsets compile without pbxproj edits — verify that stays true.
3. **`DrumPad/Info.plist`** — fill the `UILaunchScreen` dictionary with `UIImageName` =
   `LaunchScreen` and `UIColorName` = `LaunchBackground` (the iOS 14+ in-plist launch-screen
   keys; no launch storyboard is introduced). Keep every other key untouched.
4. **`docs/ios-app.md`** — update the Info.plist bullet (line ~38: "empty launch screen") to
   describe the generated launch screen and its regeneration command, alongside the existing
   AppIcon regeneration note.

No change to `Sources/`, `Tests/`, `Package.swift`, or the pbxproj (the asset folder is
already referenced; if the implementer finds it must be touched, that is a finding, not a
silent edit).

**Files touched.** `Tools/make_launch_screen.swift` (new),
`DrumPad/Assets.xcassets/LaunchScreen.imageset/**` (new),
`DrumPad/Assets.xcassets/LaunchBackground.colorset/**` (new), `DrumPad/Info.plist`,
`docs/ios-app.md`.

**Acceptance criteria.**

1. Running `swift Tools/make_launch_screen.swift` twice produces byte-identical PNG output
   (diff the two runs), and the committed `DrumPad/Assets.xcassets/LaunchScreen.imageset/LaunchScreen.png`
   matches a fresh run — the artifact is reproducible, like the AppIcon.
2. The generated PNG shows a 4×4 grid of 16 rounded pads in reading order on the dark
   background, in the per-sound `KitPalette` hues (verified by reading the script's palette
   mirror against `Sources/DrumPadCore/KitPalette.swift` and by opening the PNG).
3. `DrumPad/Info.plist`'s `UILaunchScreen` dictionary contains `UIImageName` = `LaunchScreen`
   and `UIColorName` = `LaunchBackground`; `plutil -lint DrumPad/Info.plist` passes; no other
   plist key changes (`git diff` on the file shows only that dictionary).
4. `swift build` passes (no source changes expected; run to confirm nothing else moved).
5. On an iPad (manual check, noted in `docs/ios-app.md`): launching the app shows the dark
   pad-grid screen instead of a white flash, and the transition into the app grid is
   visually continuous.

### Invariant coverage sweep: give every subsystem not yet in `docs/invariants.md` a pinned section, each guarantee naming its pinning test (planned 2026-12-09 by the steward role — promotes the recurring `unclear-invariant` gap tag, x3) — done 2026-12-09 by the feature role

**Why (promotion).** The `unclear-invariant` validation-gap tag now appears on three Fixed
entries in `BUGS-FIXED.md`, at the three-fold promotion threshold: "A stray note below a
controller's preset shifts the pad-note window off the pads, costing the pad port its
qualification" (bugfix role 2026-12-09 — pad-note-window anchoring had to be reconstructed
from PLAN.md §7); the "Stale mapped-gate cache survives a port-selection change" settlement
(qa role 2026-12-09 — PortSelector's keep-all-qualifiers contract reconstructed in a debug
build); and "RecordingSession.padDown accepted pad indices outside 0–15" (bugfix role
2026-12-08 — the 0–15 pad-range contract reconstructed). The fix-time protocol already
records each reconstruction in `docs/invariants.md`, but the file still has no section for
several subsystems, so the next bug there reconstructs the invariant a fourth time.

**Goal.** `docs/invariants.md` is the standing answer to "what is this subsystem supposed to
guarantee": every DrumPadCore source file and every DrumPadApp seam named in a section, each
guarantee pinned by the test(s) that hold it. After this sweep, a bug in any subsystem starts
from a written contract instead of a reconstruction.

**Approach.** Docs-only; no source or test changes. Add concise sections (one bullet per
guarantee, existing style: guarantee + "Pinned by:" test names) for the subsystems the
steward's 2026-12-09 grep of `docs/invariants.md` found uncovered:

- DrumPadCore: `SynthKit.swift` / `SynthKitDrums.swift` / `SynthKitFun.swift` /
  `SynthPrimitives.swift` / `SynthSampleRate.swift` (synthesis contracts pinned by
  SynthKitTests, SynthPrimitivesTests, SynthSampleRateTests), `SplitMix64.swift`,
  `MIDINote.swift`, `PadLayout.swift`, `ConnectionTracker.swift` (ConnectionTrackerTests).
- DrumPadApp: `RootView.swift`, `GrownUpsSheet.swift`, `RecordingGesture.swift`,
  `DrumPadApp.swift`, `RemapStore.swift` — record only the guarantees tests or the brief
  actually pin (e.g. RecordingGesture's long-press threshold, the grown-ups gate the brief
  requires: "a child mashing pads cannot break or permanently change anything"), and say
  "no pinned guarantee" where a file is pure wiring.

Guarantees are transcribed from each file's doc comments and the tests that pin them — never
invented; where a doc comment and a test disagree, the entry records the disagreement for the
director instead of picking a side. Keep the file scannable: this is a coverage sweep, not an
expansion — target at most ~2 lines per guarantee.

**Files touched.** `docs/invariants.md` only.

**Acceptance criteria.**

1. Every file under `Sources/DrumPadCore/` and every seam file under `Sources/DrumPadApp/`
   (verified by listing both directories) is named in `docs/invariants.md` — in a section of
   its own or an explicit "no pinned guarantee" mention.
2. Every new guarantee bullet names the test file(s) that hold it, and each named test exists
   in `Tests/` (verified by `ls`/`grep`, not by running).
3. `git diff` touches only `docs/invariants.md`.
4. `swift build` passes (docs-only change; run to confirm nothing else moved).

### Keep the screen awake while playing: disable idle timer sleep so a pad-only session never dims or locks (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The child plays by striking the *hardware* pad — the iPad screen is never touched
during play. With Auto-Lock enabled (a common iPad setting), the screen dims and locks
minutes into a session: the struck-pad flash feedback (the brief's core experience) dies on
disappearing screen, and a passcode-locked iPad cannot be recovered by a 4–6-year-old at all.
PLAN.md §12 criterion 7 ("a 4–6-year-old plays independently within a minute of handing over
the iPad") fails on any Auto-Lock-enabled device. Nothing in the repo addresses it: grep finds
no `isIdleTimerDisabled`, no screen-awake code, and no mention in `docs/`, `PLANS-DONE.md`, or
`BUGS-FIXED.md`.

**Approach.** Follow the established seam pattern (`PadHaptics`, the waiting audio-session
plan): protocol + no-op default + `launchDefault…()` factory gated per platform, so `swift
build`/`swift test` on this macOS host stay green (UIKit/`UIApplication` is iOS-only — L5).

1. **`Sources/DrumPadApp/ScreenAwake.swift`** (new) — protocol `ScreenAwake { func
   setKeptAwake(_ keptAwake: Bool) }`; `NoScreenAwake` no-op default for tests/previews;
   `IOScreenAwake` (real backend) setting `UIApplication.shared.isIdleTimerDisabled`, defined
   under `#if canImport(UIKit)`; factory `launchDefaultScreenAwake() -> ScreenAwake`
   returning the real backend where UIKit is importable and `NoScreenAwake()` elsewhere.
2. **`AppStateLaunch.init`** (`Sources/DrumPadApp/DrumPadApp.swift`) — add an
   `screenAwake: ScreenAwake = launchDefaultScreenAwake()` parameter; in the success branch,
   after `result = .success(state)`, call `screenAwake.setKeptAwake(true)` once. The failure
   branch (error view) never touches it. No scene-phase handling: the flag only matters while
   the app is foregrounded, and it persists across foreground cycles.
3. **`Tests/DrumPadAppTests/AppStateLaunchTests.swift`** — inject a fake that records calls:
   (a) a successful `AppStateLaunch()` calls `setKeptAwake(true)` exactly once; (b) a failed
   launch (`AppStateLaunch(sampleRate: 0)`) records no call.
4. **`docs/invariants.md`** — one short line in the app-target section pinning the guarantee:
   a successful launch keeps the display awake; the failure path changes nothing.

No change to `AppState`, `RootView`, the audio session, the Xcode project, or `Package.swift`.

**Files touched.** `Sources/DrumPadApp/ScreenAwake.swift` (new),
`Sources/DrumPadApp/DrumPadApp.swift`, `Tests/DrumPadAppTests/AppStateLaunchTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

- `swift build` and `swift test` succeed on this macOS host (the UIKit backend is compiled out
  there; the no-op default keeps every existing launch test green).
- A successful `AppStateLaunch` with an injected fake records exactly one
  `setKeptAwake(true)` call; a failed launch (`sampleRate: 0`) records no call (both pinned by
  the new tests).
- On an iPad with Auto-Lock enabled (manual check, documented in the invariant): after several
  minutes of pad-only play with no screen touches, the display is still on and struck pads
  still flash.

### Audio session: configure `.playAndRecord` at launch so pads sound with the mute switch off and recording works (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The app never configures `AVAudioSession` (grep: no `AVAudioSession` anywhere in
`Sources/`, `Tests/`, `docs/`), so on iPad it runs on the system default `.soloAmbient` session.
Two product consequences: the iPad's hardware mute switch silences all 16 pads (a child flips
that switch — acceptance criterion 7 fails), and the microphone path (`AVMicCapture` records
through `AVAudioRecorder` while `AudioPlayback`'s `AVAudioEngine` runs) has no record-capable
session, so committed recordings can come back silent. PLAN.md §12 criterion 4 ("long-press,
speak, release → that pad plays the recording") presupposes a working session.

**Approach.** Follow the established `PadHaptics` seam pattern (protocol + no-op default +
`launchDefault…()` factory guarded per platform, L5):

1. **`Sources/DrumPadApp/AudioSessionConfig.swift`** (new) — protocol
   `AudioSessionConfiguring { func configureForPlayRecord() throws }`; `NoAudioSessionConfig`
   no-op default for tests/previews; `AVAudioSessionConfig` (the real backend) that sets
   `AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default,
   options: [.defaultToSpeaker])` then `setActive(true)`, throwing on failure. `AVAudioSession`
   is iOS-only: define the real backend under `#if os(iOS)` and add
   `launchDefaultAudioSessionConfig() -> AudioSessionConfiguring` that returns it there and
   `NoAudioSessionConfig()` elsewhere — `swift build` on this macOS host must stay green.
2. **`AppState.launch`** (`Sources/DrumPadApp/AppState.swift`) — add an
   `audioSession: AudioSessionConfiguring = launchDefaultAudioSessionConfig()` parameter;
   call `configureForPlayRecord()` inside the existing `do` block **before**
   `playback.start()`, so a session failure degrades to `SilentAudio` through the same
   `catch` the engine failure already uses (app stays usable, silent). No other call sites
   change; `init` keeps its `SilentAudio` default so tests/previews never touch the session.
3. **`Tests/DrumPadAppTests/AppStateLaunchTests.swift`** — inject a fake configurer that
   records calls: (a) `AppState.launch` calls `configureForPlayRecord()` exactly once, and
   (b) when the fake throws, launch still succeeds with silent audio (no trap, grid still
   renders state).
4. **`docs/invariants.md`** — one short section pinning the guarantee: launch configures the
   audio session for play-and-record before starting the engine; failure degrades to silence.

No change to `AudioPlayback`, `MicCapture`, `Package.swift`, or the Xcode project.

**Files touched.** `Sources/DrumPadApp/AudioSessionConfig.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateLaunchTests.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

- `swift build` and `swift test` succeed on this macOS host (the real backend is compiled out
  there; the no-op default keeps every existing launch test green).
- A launch with an injected fake configurer shows the fake was asked to configure exactly once,
  and a launch whose configurer throws still produces a usable `AppState` with `SilentAudio`
  (both pinned by the new tests).
- On an iPad (manual check, documented in the invariant): with the hardware mute switch set,
  striking a pad still produces sound, and a long-press recording plays back from its pad.

### App Store privacy manifest: declare the app's required-reason API use in `DrumPad/PrivacyInfo.xcprivacy` (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The brief requires a privacy-clean App Store presence ("Data Not Collected"; Microphone
the only permission), and Apple rejects App Store submissions that use a *required-reason API*
without declaring it in a privacy manifest. The app uses two of them and the repo has no manifest
(`find . -name "*rivacy*"` matches nothing; `docs/ios-app.md` does not mention one):

- `UserDefaults` — `UserDefaultsRemapStore` (`Sources/DrumPadApp/RemapStore.swift`) and
  `UserDefaultsVolumeStore` (`Sources/DrumPadApp/VolumeStore.swift`) persist remap bindings and
  master volume. Category `NSPrivacyAccessedAPICategoryUserDefaults`, reason `CA92.1` (accessing
  user defaults within the same app).
- `ProcessInfo.processInfo.systemUptime` — `AppState.defaultClock`
  (`Sources/DrumPadApp/AppState.swift`) and the record deadline loop in `MicCapture.swift`.
  Category `NSPrivacyAccessedAPICategorySystemBootTime`, reason `35F9.1` (measuring elapsed time
  within the app).

No other required-reason categories apply: grep shows no file-timestamp, disk-space, or active-keyboard
APIs in `Sources/`. The manifest also declares no tracking domains and no collected data types,
matching the brief's "Data Not Collected" label.

**Approach.**

1. **`DrumPad/PrivacyInfo.xcprivacy`** (new) — a plist with `NSPrivacyTrackingDomains` (empty
   array), `NSPrivacyCollectedDataTypes` (empty array), and `NSPrivacyAccessedAPITypes` listing the
   two categories above with their single reason codes each. Keep it minimal: no speculative
   categories, since a wrong declaration is itself an App Store rejection risk.
2. **Wire into `DrumPad.xcodeproj/project.pbxproj`** — add a `PBXFileReference` + `PBXBuildFile`
   for `DrumPad/PrivacyInfo.xcprivacy` into the resources build phase `AA0000000000000000000D03`
   (currently empty). Note: the waiting App icon plan edits the same phase for `Assets.xcassets`;
   if it lands first, merge both file entries into that phase rather than replacing it.
3. **`docs/ios-app.md`** — one line under "What is where": the app ships a privacy manifest
   declaring its two required-reason API uses, and any new required-reason API (e.g. file
   timestamps) must be added there before submission.

No app-code change; `Package.swift` and `Sources/` untouched.

**Files touched.** `DrumPad/PrivacyInfo.xcprivacy` (new), `DrumPad.xcodeproj/project.pbxproj`
(edit), `docs/ios-app.md` (one line). Note: `Sources/DrumPadApp/VolumeStore.swift` merged in
0fb598fd without a project entry (leaving the app target uncompilable), but that registration
landed separately in 7d3560b (the AppIcon change) before this one; this change's xcodebuild
acceptance criterion passed on top of it, not because of it.

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- `plutil -lint DrumPad/PrivacyInfo.xcprivacy` reports OK.
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds, and the built `.app` contains
  `PrivacyInfo.xcprivacy` at its root; reading it back shows exactly the two accessed-API
  categories (`UserDefaults`/`CA92.1`, `SystemBootTime`/`35F9.1`), empty tracking domains, and
  empty collected-data types.
- `docs/ios-app.md` states that the manifest exists and must gain an entry when a new
  required-reason API is adopted.

### App icon: a generated 4×4-grid AppIcon wired into `DrumPad.xcodeproj` (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The iPad app ships with Xcode's default blank icon: the repo has no asset catalog
(`git ls-tree main` shows no `*.xcassets`), and the merged iPad-launch plan (06bf5b6) explicitly
deferred icon work — "No app icon yet — leave the default; icon work is a separate future entry
if wanted." The brief prices the app as a one-time App Store sale, which requires a real icon.
Give the app an icon that is the product's own visual identity: a 4×4 grid of rounded pads, each
filled with the per-sound color the grid already renders (`KitPalette` — evenly spread hues at
saturation 0.75 / brightness 0.9).

**Approach.**

1. **`Tools/make_app_icon.swift`** — a standalone CoreGraphics script run with
   `swift Tools/make_app_icon.swift` on this macOS host (no new dependencies; a plain script
   cannot import the DrumPadCore package module, so it mirrors `KitPalette`'s formula —
   hue = `Double(i) / 16`, saturation 0.75, brightness 0.9 for the 16 pads in `KitSound.allCases`
   reading order — with a comment naming `KitPalette` as the source of truth). It draws one
   1024×1024 master (dark background, 4×4 grid of rounded-rect pads with small gutters) and
   writes every PNG the appiconset needs in the same pass by downscaling the master context.
2. **`DrumPad/Assets.xcassets/AppIcon.appiconset/`** — committed output: `Contents.json` plus
   PNGs at the sizes an iPad-only target needs (20/29/40/76/83.5 pt at the @1x/@2x/@3x scales
   that apply, plus the 1024 App Store size). Generation is deterministic: re-running the script
   reproduces the same pixels.
3. **Wire into `DrumPad.xcodeproj/project.pbxproj`** — add a `PBXFileReference` + `PBXBuildFile`
   for `DrumPad/Assets.xcassets` into the (currently empty) resources build phase
   `AA0000000000000000000D03`, and set `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` in both
   build configurations. If the built product still shows no icon, add
   `CFBundleIconName = AppIcon` to `DrumPad/Info.plist` — verify against the built product
   rather than assuming.
4. **`docs/ios-app.md`** — one line: the icon is generated by `Tools/make_app_icon.swift`;
   re-run it after any `KitPalette` change.

No app-code change; `Package.swift` and `Sources/` untouched.

**Files touched.** `Tools/make_app_icon.swift` (new), `DrumPad/Assets.xcassets/**` (new),
`DrumPad.xcodeproj/project.pbxproj` (edit), `DrumPad/Info.plist` (edit only if step 3 requires
it), `docs/ios-app.md` (one line).

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- Running `swift Tools/make_app_icon.swift` twice in a row produces pixel-identical PNGs
  (deterministic generation), and the 1024 master visibly shows a 4×4 grid of colored rounded
  pads whose hues match `KitPalette`'s evenly spread formula.
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds, and the built `.app` carries the compiled
  icon: inspecting the built `Assets.car` (e.g. `xcrun assetutil --info`) reports `AppIcon`
  entries at the expected pixel sizes (including 120×120, 152×152, 167×167 and 1024×1024).
- `docs/ios-app.md` states how to regenerate the icon.

### Persist the master volume across relaunch, like the remap bindings (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `PadSession.masterVolume` starts at `1.0` on every launch
(`Sources/DrumPadCore/PadSession.swift`), and `AppState.launch`
(`Sources/DrumPadApp/AppState.swift`) restores only the remap bindings — a
grown-up who dials the master volume down has it silently snap back to full on
the next relaunch. Volume is a grown-up setting (config, not user content), so
it should persist in `UserDefaults` the same way remap bindings do
(`UserDefaultsRemapStore` in `Sources/DrumPadApp/RemapStore.swift` is the
existing precedent). Grep confirms no volume-persistence symbol exists
(no `VolumeStore` in `Sources` or `Tests`).

**Approach.**

1. `Sources/DrumPadApp/VolumeStore.swift` (new) — mirror `RemapStore.swift`'s
   three-part shape: a `protocol VolumeStore` with `load() -> Double?` /
   `save(_ value: Double)`; `UserDefaultsVolumeStore` (suite `"drumpadapp"`,
   key `"masterVolume"`, storing the `Double` directly — UserDefaults supports
   it, no encoding); and `NoVolumeStore` that loads nothing and saves nothing,
   the test/preview default.
2. `Sources/DrumPadApp/AppState.swift` — add a `volumeStore: VolumeStore =
   NoVolumeStore()` init parameter next to `remapStore`. In `init`, after the
   session exists, load the stored value and, when non-nil, clamp it into
   `0.0...1.0` (NaN to `1.0`, i.e. the default) and apply it via the same
   clamp-and-forward path `setMasterVolume(_:)` uses before the first mirror
   refresh, so the published `masterVolume` comes up at the stored value. In
   `setMasterVolume(_:)`, persist the clamped value to `volumeStore` after the
   session accepts it (one `UserDefaults` write per slider commit, never per
   frame — the slider binds through this method). `AppState.launch` passes
   `UserDefaultsVolumeStore()` alongside `UserDefaultsRemapStore()`.
3. `docs/invariants.md` — the master-volume section currently pins "starts at
   `1.0`"; update it: with a volume store, a stored in-range value restores at
   launch; `1.0` remains the default with no stored value or a corrupt one.
   Pin to the new tests.

**Files touched.** `Sources/DrumPadApp/VolumeStore.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateVolumeTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.**

1. Given a fake volume store holding `0.25`, an `AppState` built with it comes
   up with `masterVolume == 0.25`, and a routed strike's outcome gain equals
   the mapper gain times `0.25` (the persisted volume actually scales audio,
   not just the slider position). (Test: AppStateVolumeTests.)
2. Given `setMasterVolume(0.7)` on an `AppState` with the fake store, the
   store's saved value is `0.7`; a second `AppState` built with a store
   holding `0.7` comes up at `0.7` — the relaunch round trip. (Test:
   AppStateVolumeTests.)
3. Given a store holding an out-of-range value (`5.0`, `-1.0`) or the default
   `NoVolumeStore`, the app comes up at a valid in-range volume (`1.0` for
   `NoVolumeStore`; clamped for the out-of-range value) and never surfaces a
   rejected value. (Test: AppStateVolumeTests.)
4. Persisting `0.0` restores `0.0` at launch — a deliberate mute survives
   relaunch (no nil-vs-zero confusion: `load()` returns nil only when nothing
   was ever stored). (Test: AppStateVolumeTests.)
5. Existing `AppStateTests` volume behavior is unchanged: with `NoVolumeStore`
   (the test default), `testMasterVolumeStartsAtDefault` and friends pass
   unmodified, and `swift test` is green.

### iPad launch: a checked-in `DrumPad.xcodeproj` wrapping the existing app target (planned 2026-12-09 by the director role) — done 2026-12-09 by the feature role

**Goal.** Make the app launchable on an iPad. Today `DrumPadApp` is a SwiftPM `executableTarget`
(`Package.swift`) that only produces a macOS binary — there is no `.xcodeproj`, so nothing can be
installed on iPadOS. Add a minimal, checked-in Xcode project that wraps the *existing* sources
without touching `Package.swift`, so `swift build` / `swift test` stay exactly as they are and the
user can open the project in Xcode and Run on an iPad.

**Approach.**

1. **`DrumPad.xcodeproj` at the repo root**, one app target `DrumPad`:
   - Platform iPadOS, deployment target 17.0 (matches `Package.swift`'s `.iOS(.v17)`),
     `TARGETED_DEVICE_FAMILY = 2` (iPad only — the brief says no iPhone layout yet), landscape-only.
   - The target compiles `Sources/DrumPadApp/*.swift` **directly** (file references, not copies), so
     the `@main struct DrumPadApp: App` in `Sources/DrumPadApp/DrumPadApp.swift` is the app's entry
     point — no new entry-point file, no duplicated code.
   - It links the **`DrumPadCore` library product** through a local Swift package reference to the
     repo's `Package.swift`. `Package.swift` itself is not modified (the `DrumPadApp`
     executableTarget stays for macOS `swift build`; the Xcode target simply compiles the same
     sources itself).
   - A shared scheme `DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme` so `xcodebuild
     -scheme DrumPad` works from a clean checkout. Do not commit `xcuserdata/` (add it to
     `.gitignore` if not already ignored).
2. **`Info.plist`** (checked in, referenced by the target) with exactly:
   - `CFBundleIdentifier` = `com.drumpad.app` (the user changes it with their signing team in Xcode),
   - `NSMicrophoneUsageDescription` — required, mic is the app's only permission: e.g. "DrumPad uses
     the microphone only while you hold a pad to record a replacement sound.",
   - `UISupportedInterfaceOrientations~ipad` = landscape left + right only,
   - empty `UILaunchScreen` dictionary (no launch storyboard),
   - no entitlements file: CoreMIDI client and mic need none on iOS (the Bluetooth MIDI permission
     prompt is system-driven; confirm on real hardware when the user first connects the SMC-PAD).
   - No app icon yet — leave the default; icon work is a separate future entry if wanted.
3. **`docs/ios-app.md`** — short run guide: open `DrumPad.xcodeproj` in Xcode, set the signing team
   and bundle id for the `DrumPad` target, pick a connected iPad (or simulator), Run; note that
   first Bluetooth MIDI scan shows the system permission prompt and that Settings-level pairing of
   the SMC-PAD breaks the app connection (pair/connect inside the app, per the brief).
4. **No behavior change to app code.** If the iOS build surfaces a compile error in
   `Sources/DrumPadApp` (e.g. a macOS-only API — grep found only `#if canImport(CoreHaptics)` in
   `PadHaptics.swift`, which CoreHaptics satisfies on iOS), fix it minimally with a platform guard
   and a test if the fix changes logic; otherwise keep the diff to project/plist/docs files.

**Files touched.** `DrumPad.xcodeproj/**` (new), `Info.plist` (new, under e.g. `DrumPad/` or repo
root — implementer's choice, keep it next to the project), `docs/ios-app.md` (new), `.gitignore`
(one line if needed), plus at most a minimal platform guard in `Sources/DrumPadApp` if step 4 bites.
`Package.swift` untouched.

**Acceptance criteria.**

- `swift build` and `swift test` succeed unchanged (no SPM diff).
- `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad -destination 'generic/platform=iOS
  Simulator' build CODE_SIGNING_ALLOWED=NO` succeeds on this host (Xcode 27.2, iphonesimulator SDK
  27.2 are installed).
- The built app's `Info.plist` contains the microphone usage string and landscape-only iPad
  orientations; the entry point is the existing `@main DrumPadApp` (no second `@main`).
- `docs/ios-app.md` explains opening the project in Xcode and running on a real iPad (signing team
  and bundle id are the user's to set — device signing cannot be verified on this host).

### Clear remap: a grown-ups "reset to auto-map" that erases the persisted bindings (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §7 makes manual remap the backup for auto-map, and remap bindings
persist in `UserDefaults` across relaunch — but today there is no way to remove them
(grep: no `clearRemap`/`clearBindings`/`removeBinding` symbol exists in `Sources` or
`Tests`). A grown-up who mis-binds a pad is stuck with it forever, and the saved
bindings silently survive every relaunch. Add an explicit reset that returns the app to
zero-config auto-map.

**Approach.**

1. `Sources/DrumPadCore/PadMapper.swift` — add `func clearManualBindings()` that
   returns the mapper to its freshly-constructed state: empty `padForNote`,
   `noteForPad`, `observedNotes`, `manuallyRemappedNotes`, and `isMapped = false`.
   Auto-map then re-derives from the note stream exactly as a first launch does.
2. `Sources/DrumPadCore/PadSession.swift` — add
   `public func clearRemap()` that calls `mapper.clearManualBindings()` and then
   `feedMapperUntilMapped()` (the existing private helper), so a session whose note
   store already holds the controller's notes re-completes auto-map on the spot
   instead of waiting for new strikes. Public, like `remap(note:toPad:)`.
3. `Sources/DrumPadApp/AppState.swift` — add `func clearRemap()` that calls
   `session.clearRemap()`, persists the now-empty manual bindings with
   `remapStore.save(try session.savedBindings())` (same persistence path learn-mode
   already uses — `RemapPersistence.encode` of an empty dictionary; no new seam method
   needed), then `sync()`.
4. `Sources/DrumPadApp/GrownUpsSheet.swift` — in the Remap section add a "Reset remap"
   row gated by the same ~0.6 s long-press as "Start remap" (`remapLongPressSeconds`):
   a destructive persisted change must not fire on a plain tap, matching the sheet's
   existing gate idiom. It calls `appState.clearRemap()`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/GrownUpsSheet.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift`, `docs/invariants.md` (PadSession remap
persistence section: add the clear guarantee and pin it to the new tests).

**Acceptance criteria.**

1. Given a session with a manual binding saved and the bindings persisted, after
   `clearRemap()` the session reports `isMapped` per the auto-mapped note stream again
   and `savedBindings()` decodes to an empty dictionary — a relaunch built from those
   bytes comes up on pure auto-map, not the old manual binding. (Test: PadSessionTests —
   remap a note, clear, assert a fresh `PadSession(sampleRate:…savedBindings: session.savedBindings())`
   routes strikes by auto-map.)
2. Given the controller's notes already collected in the session's note store, after
   `clearRemap()` a strike of any collected pad note produces the auto-mapped outcome
   immediately (no new discovery needed). (Test: PadSessionTests.)
3. Given `NoRemapStore`, calling `AppState.clearRemap()` with no prior binding does not
   throw and leaves the store with only empty-dictionary bytes saved; the app's status
   line returns to "Listening for pads…" until 16 distinct notes are observed again
   when the note store is empty. (Test: AppStateRemapTests — clear on a fake store,
   assert saved bytes decode to `[:]` and no strike routes while unmapped.)
4. The "Reset remap" row does nothing on a plain tap and calls `AppState.clearRemap()`
   only on a ~0.6 s long-press (same gating as "Start remap").

### Grown-ups ⚙️ sheet: kit name in the top bar, and remap / connection help / volume / about behind one gate (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §10: "Minimal chrome: top bar with kit name, master volume, and a ⚙️
 grown-ups sheet (remap, connection help, about). Nothing else." Today `RootView` shows the
 Remap and "How to connect" buttons inline in the top bar and toggles the volume slider with
 a long-press on the status text — three separate chrome affordances, and the Remap button is
 one child tap away from a persisted mapping change, against the brief's "Everything
 configurable lives behind a grown-ups gesture; a child mashing pads cannot break or
 permanently change anything." No kit name exists anywhere (`grep` for kit-name strings in
 Sources/Tests matches nothing; `KitAssignment` has no name). This entry consolidates the
 chrome and gives the kit a name.

**Approach.** No new dependencies; the sheet is a plain SwiftUI view.

1. `Sources/DrumPadCore/KitAssignment.swift` — give the kit a name: add
   `public let name: String` and an `init?(_ mapping: [Int: KitSound], name: String =
   "DrumPad Kit")` (validation unchanged); `defaultKit` carries "DrumPad Kit". The existing
   single-argument `init?(_:)` call sites keep compiling via the default.
2. `Sources/DrumPadApp/AppState.swift` — store the kit name: add
   `@Published private(set) var kitName: String` with an `init` parameter
   `kitName: String = KitAssignment.defaultKit.name` (defaulted so existing tests and
   `AppState.launch` compile unchanged; `launch` forwards it).
3. New `Sources/DrumPadApp/GrownUpsSheet.swift` — a `GrownUpsSheet` view holding, in order:
   - **Remap**: a "Start remap" control that requires a long-press (~0.6 s, matching the
     record gesture's idiom) before calling `appState.startLearning(pad: 0)`; while
     `appState.learningPad != nil` it shows "Stop learning" (a plain tap ends it — stopping
     is harmless). This long-press is the grown-ups gate for the one persisted change.
   - **Master volume**: the existing `0.0...1` `Slider` bound to `appState.masterVolume` /
     `setMasterVolume` (moved here from the inline block).
   - **How to connect**: a button presenting the existing `HowToConnectView`.
   - **About**: kit name (`appState.kitName`) and one line: "DrumPad — recordings stay in
     memory and vanish when the app restarts."
4. `Sources/DrumPadApp/RootView.swift` — top bar becomes: connection dot, status text,
   kit name, and a ⚙️ button that opens `GrownUpsSheet` via `.sheet`. Remove the inline
   Remap button, the inline "How to connect" button, the `showingVolume` long-press toggle
   and its inline slider block. Pad grid, flashes, tap-to-retarget, and record gestures are
   untouched.
5. `docs/invariants.md` — add a bullet under "AppState (app-target state bridge)" pinning
   `kitName`'s default and forwarding.

**Files touched.** `Sources/DrumPadCore/KitAssignment.swift`,
`Tests/DrumPadCoreTests/KitAssignmentTests.swift`, `Sources/DrumPadApp/AppState.swift`,
new `Sources/DrumPadApp/GrownUpsSheet.swift`, `Sources/DrumPadApp/RootView.swift`,
`docs/invariants.md`.

**Acceptance criteria.**

1. Kit name (new tests in `KitAssignmentTests`): `KitAssignment.defaultKit.name` is exactly
   "DrumPad Kit"; `KitAssignment(fullMapping(), name: "Test Kit")` has `name == "Test Kit"`
   and still validates (and `KitAssignment(incompleteMapping)` returns nil regardless of
   name); the existing default-kit tests pass unchanged.
2. AppState (new test in `AppStateTests`): a launched `AppState` reports
   `kitName == "DrumPad Kit"` by default, and a `kitName:` argument is reflected verbatim.
3. Top bar (verifiable by reading `RootView`): it contains the connection dot, status text,
   the kit name, and a ⚙️ button; there is no inline Remap button, no inline "How to
   connect" button, and no volume slider outside the sheet.
4. Grown-ups gate (verifiable by reading `GrownUpsSheet` + `RootView`): the sheet opens only
   from the ⚙️ button; "Start remap" fires only on long-press (a plain tap does nothing);
   stopping learning, moving volume, opening help, and reading about are plain taps. A child
   tapping pads or the ⚙️ button cannot start or alter a remap without the long-press.
5. Layering and build: no new imports anywhere; `swift build` and `swift test` pass with the
   new tests included.

### Per-sound pad colors: a deterministic KitSound palette in the core, rendered by the grid (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §10: "one color per sound". Today every idle pad in `RootView` fills
`Color.gray.opacity(0.25)` regardless of its sound (the recording pad keeps
its solid red and flashed pads keep `Color.accentColor` — both unchanged
here) — two earlier plans (part 1/5 and part
4/5, both in PLANS-DONE.md) explicitly deferred per-sound colors to a sibling that never
materialized (`grep` confirms no palette/color-per-sound code in Sources or Tests). Each of
the 16 pads should carry a stable, visually distinct color derived from its kit sound, so a
grown-up can see the kit laid out before any pad is struck and a child gets the colorful
grid the brief describes.

**Approach.** Three files plus a new core file, no new dependencies:

1. New `Sources/DrumPadCore/KitPalette.swift` — pure Foundation logic: a `KitPalette` enum
   with `static func hue(for sound: KitSound) -> Double` returning an evenly spread hue in
   `0..<1` (derived from the sound's index in `KitSound.allCases`, so all 16 sounds get
   maximally separated hues and the mapping is stable), plus fixed
   `saturation`/`brightness` constants the app uses. `KitSound` is already `public` and
   `CaseIterable`; no visibility changes needed.
2. `Sources/DrumPadApp/AppState.swift` — store the `kitAssignment` mapping passed to
   `init` (it is already a parameter today, only forwarded to `PadSession`) and add
   `func kitSound(forPad pad: Int) -> KitSound?` returning `mapping[pad]` (nil outside
   `PadLayout.padRange`, matching `KitAssignment.sound(forPad:)` semantics).
3. `Sources/DrumPadApp/RootView.swift` — an idle pad (not flashing, not
   recording) fills
   `Color(hue: KitPalette.hue(for: sound), saturation: …, brightness: …)` for its kit sound
   instead of gray; the flashing `Color.accentColor` and recording solid-red fills, the
   number overlay, and all gestures stay unchanged. A pad with no sound (defensive nil)
   falls back to the current gray.

Note for implementers: `KitPalette` is pure math, but the recorded-override case keeps the
kit-sound color (an override swaps the buffer, not the `KitSound`) — deliberate, so colors
never flicker when a pad is recorded.

**Files touched.** New `Sources/DrumPadCore/KitPalette.swift`, new
`Tests/DrumPadCoreTests/KitPaletteTests.swift`, `Sources/DrumPadApp/AppState.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `Sources/DrumPadApp/RootView.swift`,
`docs/invariants.md` (new bullets under "AppState (app-target state bridge)").

**Acceptance criteria.**

1. Palette (new tests in `KitPaletteTests`): `KitPalette.hue(for:)` returns values inside
   `0..<1` for all 16 `KitSound` cases, and the 16 values are pairwise distinct with
   adjacent-in-`allCases` sounds separated by the smallest even step (each successive
   sound's hue advances by `1/16` modulo 1); calling it twice with the same sound returns
   the same value.
2. AppState surface (new tests in `AppStateTests`): `kitSound(forPad: 0)` is `.kick` and
   `kitSound(forPad: 15)` is `.animalBlip` with the default kit; `kitSound(forPad: 16)` and
   `kitSound(forPad: -1)` are nil; a custom `kitAssignment` passed to `init` is what the
   accessor reflects.
3. Rendering (verifiable by reading `RootView`): the idle fill of each pad is
   derived from its kit sound's palette hue; the flashing fill, pad numbers 1–16, and all
   tap/long-press gestures are unchanged from before this entry.
4. Layering: `KitPalette.swift` imports only Foundation; no new imports anywhere
   (`grep -rn "import" Sources/DrumPadApp` shows the unchanged set SwiftUI/Foundation/
   DrumPadCore/AVFoundation-in-AudioPlayback-only).
5. `swift build` and `swift test` pass with the new tests included.

### Trigger feedback: haptics on mapped strikes, and an animated press response on the pad (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §10: "press animation (scale + brightness) + haptic on trigger" — the tactile and
visual half of the brief's "parity with the feeling of hitting real pads and hearing real sounds."
When a strike maps to a pad and plays (exactly when `session.handle` returns a non-nil
`PadSessionOutcome` — the same condition that plays audio and flashes the pad), the iPad gives a
brief tactile transient and the on-screen pad shows a short animated scale/brightness response.
Discovery-phase and unmapped strikes stay silent and still (nothing to feel). Pure app-layer: no
DrumPadCore change, no new dependency.

**Approach.**
1. New `Sources/DrumPadApp/PadHaptics.swift` — the repo's only file referencing CoreHaptics
   (mirroring `AudioPlayback.swift`'s sole-import pattern):
   - `protocol PadHaptics { func trigger() }` plus `struct SilentHaptics: PadHaptics` — the no-op
     default following `SilentAudio`/`UnavailableMicCapture`, so tests, previews, and haptics-less
     hosts need nothing.
   - `struct SystemHaptics: PadHaptics` under `#if canImport(CoreHaptics)`: a lazily started
     `CHHapticEngine` (restarted from its `resetHandler`/`stoppedHandler`) that plays a fixed-
     intensity transient impact pattern on each `trigger()`.
   - Unconditional factory `launchDefaultHaptics() -> PadHaptics`: returns `SystemHaptics` only
     where CoreHaptics imports and `CHHapticEngine.capabilitiesForHardware().supportsHaptics`;
     an engine that fails to start also degrades to `SilentHaptics()` — the same silent-degrade
     precedent as `AppState.launch`'s audio. Where CoreHaptics cannot be imported (macOS dev
     builds) the factory always returns `SilentHaptics()`.
2. `Sources/DrumPadApp/AppState.swift` — `init` gains a `haptics: PadHaptics = SilentHaptics()`
   parameter stored in `private let haptics` (beside `mic`), and `launch` passes
   `haptics: launchDefaultHaptics()`. In `feed` and inside `midiData`'s completed-event loop, a
   non-nil outcome calls `haptics.trigger()` beside `audio.play(pad:gain:)`. Discovery feeds,
   unmapped notes, and note-offs fire nothing.
3. `Sources/DrumPadApp/RootView.swift` — press response: per pad, `isFlashing =
   appState.flashingPads.contains(index)`; the pad's `RoundedRectangle` gains
   `.scaleEffect(isFlashing ? 1.05 : 1.0)` and `.brightness(isFlashing ? 0.12 : 0.0)` with
   `.animation(.easeOut(duration: 0.12), value: isFlashing)` so a strike reads as a brief swell.
   Fill colors, the number overlay, and flash semantics stay; no gesture changes (recording
   part 2/2 adds its own long-press gesture independently).
4. Tests — `Tests/DrumPadAppTests/AppStateTests.swift`: a `HapticsSpy: PadHaptics` counting
   `trigger()` calls, injected through the new init parameter.
5. `docs/invariants.md` — under "AppState (app-target state bridge)": a new bullet pinning that a
   mapped strike fires the injected `PadHaptics` seam exactly when audio plays, on both `feed`
   and `midiData`; discovery/unmapped strikes never fire it; `launch` degrades to `SilentHaptics`
   where CoreHaptics is unavailable or unsupported.

**Files touched.** New `Sources/DrumPadApp/PadHaptics.swift`; `Sources/DrumPadApp/AppState.swift`;
`Sources/DrumPadApp/RootView.swift`; `Tests/DrumPadAppTests/AppStateTests.swift`;
`docs/invariants.md`. No DrumPadCore change — the seam is entirely app-layer, so no visibility
widening is needed.

**Acceptance criteria.**

1. Haptics seam (new tests in `AppStateTests`): with an injected spy, a mapped strike through
   `feed(note:velocity:)` calls `trigger()` exactly once; a discovery-phase feed and an unmapped
   note call it zero times; `midiData(endpointID:endpointName:bytes:)` carrying one mapped note
   calls it once and a discovery byte stream calls it zero times. Constructing `AppState`
   without the parameter (default `SilentHaptics`) behaves exactly as today — every existing
   AppState test passes unchanged.
2. Launch degradation (verifiable by reading `PadHaptics.swift` and `AppState.launch`): where
   CoreHaptics cannot be imported or the hardware reports no haptics support, `launch` installs
   `SilentHaptics`, and `swift build` succeeds with every CoreHaptics reference inside
   `#if canImport(CoreHaptics)`.
3. Press response (verifiable by reading `RootView`): a pad in `flashingPads` renders with a
   slight scale-up and brightness lift animated over ~0.1 s while non-flashing pads are static;
   the fill colors and flash-list semantics are unchanged.
4. Layering: no new imports outside the guarded `PadHaptics.swift`; the set of files importing
   AVFoundation or CoreMIDI is unchanged.
5. `swift build` and `swift test` pass with the new tests included.

### Recording, part 2/2: Real mic capture, long-press UI, and the permission pre-prompt for recording (planned 2026-12-09 by the plan role — requires part 1/2 landed) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §8's full experience in the shipped app: long-press a pad (~0.6 s)
→ recording arms with a red indicator; the mic captures mono at the session sample
rate; the first long-press shows a pre-prompt explaining why the mic is needed, then
the system permission request; release or 8 s auto-cap stops, and the recorded sound
plays from that pad until relaunch. Builds on part 1/2's lifecycle and seams — this
entry is the hardware/UI half.

**Approach.**
1. Real capture beside part 1's `MicCapture` protocol (new
   `Sources/DrumPadApp/AVMicCapture.swift` or an extension of `MicCapture.swift`):
   `AVMicCapture: MicCapture` wrapping `AVAudioRecorder` — settings LinearPCM, 1
   channel, the session sample rate (default 48 kHz), writing to a unique temp file
   under `NSTemporaryDirectory()`; `start()` configures and records; `stop()` reads
   the file back to `[Float]` through a testable static helper
   `MicCapture.samples(from fileURL: URL) -> [Float]?` (AVAudioFile read, mono),
   deletes the temp file, and returns nil for an empty capture. Truncate to
   `VoicePool.maxDurationSeconds` when longer (the auto-cap usually stops first, and
   `VoicePool.setOverride` rejects over-cap buffers anyway) — that constant is
   internal, so this part makes it `public` (same visibility precedent as part 1).
2. Permission seam: AppState gains an injectable permission provider —
   `GrantedMicPermissionProvider` by default (the plan's AV-backed default would
   report notDetermined on test hosts and break the part-1 lifecycle tests; the
   system provider attaches at `launch` instead), `SystemMicPermissionProvider`
   wrapping `AVAudioApplication` record-permission status /
   `requestRecordPermission` under `#available(iOS 17, macOS 14, *)`, older hosts
   reporting granted. `recordPress` no-ops while access is not granted.
   RootView owns the pre-prompt ordering (§8: "on first long-press only"): the
   first `.notDetermined` press shows an `.alert` explaining why ("DrumPad records
   from the microphone only to let you replace a pad's sound. Nothing is saved or
   shared."); its confirm button triggers the system request, and only a granted
   result starts the pending gesture. After the first decision the pre-prompt
   never shows again.
3. `RootView`: each pad gets a zero-distance drag gesture — first change calls
   `appState.recordPress(pad:)`, `.onEnded` calls `appState.recordRelease()`
   (guarded by @State so repeated changes do not re-press); the pad renders solid
   red while `appState.recordingPad == index` (§8's "red pulse"; a pulse animation
   is optional polish, the solid indicator is the acceptance bar).
4. `Sources/DrumPadApp/DrumPadApp.swift`: extend the existing 0.1 s ticker closure
   to also call `state.tickRecordGesture()` beside `tickFlashExpiry()`.
5. `AppState.launch`: attach `AVMicCapture(sampleRate:)` as the `mic` backend
   (replacing `UnavailableMicCapture`), mirroring how `AudioPlayback` is attached.
6. `docs/invariants.md`: pin the mic/permission guarantees added here.

**Files touched.** `Sources/DrumPadCore/VoicePool.swift` (made public for the
`maxDurationSeconds` cap), `Sources/DrumPadApp/MicCapture.swift` (real conformance + the
samples-from-file helper — implemented as an extension of MicCapture.swift rather than
a new AVMicCapture.swift; the helper landed as `AVMicCapture.samples(from:)`),
`Sources/DrumPadApp/AppState.swift` (permission seam +
launch wiring), `Sources/DrumPadApp/RootView.swift` (gesture + red indicator +
pre-prompt alert), `Sources/DrumPadApp/DrumPadApp.swift` (ticker),
`Tests/DrumPadAppTests/MicCaptureTests.swift` (new),
`Tests/DrumPadAppTests/AppStateRecordTests.swift` (permission paths),
`docs/invariants.md`.

**Acceptance criteria.**
1. File round-trip (headless): write a known `[Float]` sequence to a temp WAV/CAF
   via AVAudioFile, read it back through `MicCapture.samples(from:)` → the samples
   match within 1e-6 (exactly for PCM integer depths), and the temp file is gone
   after the call.
2. Permission paths with a fake provider + fake capture: notDetermined + press → no
   recording starts until the pre-prompt is confirmed and access is granted;
   denied → `recordPress` leaves `recordingPad == nil`, no capture starts, no crash;
   granted → the part-1 lifecycle proceeds (arm at 0.6 s via tick, commit on
   release, override plays).
3. The pre-prompt alert appears on the first long-press only: after the first
   decision (granted or denied), later long-presses go straight to the gesture
   (UI ordering verified by a manual run; the AppState-level permission guards are
   pinned by criterion 2's tests).
4. Real-hardware path (manual/real-run): long-press pad 1, speak, release → pad 1
   plays the recording (`voiceIsOverride == true` outcome, red indicator while
   recording); relaunch restores the kit default (overrides are memory-only).
5. Existing tests pass unchanged; `swift build` and `swift test` green.

### Grown-ups remap "learn" mode: bind a struck note to a tapped pad, persisted across relaunch (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §7's manual remap, end to end in the shipped app: a grown-up
enters "learn" mode, taps an on-screen pad, strikes the hardware pad, and that
note is bound to the tapped pad; the binding survives relaunch (UserDefaults —
config, not user content). The core is built and tested: `PadSession.remap(note:toPad:)`,
`PadSession.savedBindings()`, `PadSession.restoreSavedBindings(from:)`, and
`PadSession.init(savedBindings:)` all exist with displacement semantics — but they
are internal to DrumPadCore (lesson L2) and nothing in DrumPadApp touches them,
no `UserDefaults` key exists anywhere in the app target, and `AppState`'s strike
path has no learn-mode interception.

**Approach.**
1. Visibility only (precedent: the recording-series widenings): in
   `Sources/DrumPadCore/PadSession.swift` make public `remap(note:toPad:)` and
   `savedBindings()`. `PadMapper.RemapError` is already public and
   `PadSession.init(savedBindings:)` is already public. No logic change.
2. New `Sources/DrumPadApp/RemapStore.swift`: protocol `RemapStore { func load() -> Data?;
   func save(_ data: Data) }` plus `UserDefaultsRemapStore: RemapStore` using a
   single suite and key (`"drumpadapp"` / `"remapBindings"`) — the same
   injectable-seam pattern as `PadAudio`/`MicCapture`. `AppState` gains an
   injectable `remapStore: RemapStore = UserDefaultsRemapStore()` init parameter
   and a default `NoRemapStore` (load nil, save no-op) for tests and previews;
   `AppState.launch` uses the real store.
3. Learn mode in `AppState` (MainActor):
   - `@Published private(set) var learningPad: Int?` — nil when idle; set by
     `startLearning(pad:)` (no-op when pad is outside `PadLayout.padRange`),
     cleared by `stopLearning()`.
   - Interception in both strike paths (`feed(note:velocity:)` and
     `midiData(endpointID:endpointName:bytes:)`): while `learningPad != nil`, a
     note-on with `velocity > 0` and `MIDINote.isValid(note)` is routed to
     `session.remap(note:toPad: learningPad!)` instead of normal triggering;
     on success the session's `savedBindings()` bytes go to `remapStore.save`,
     `learningPad` clears, and `sync()` runs. The intercepted strike is
     consumed: it plays nothing and flashes nothing (the bind is the feedback).
     A velocity-0 release, an out-of-range note, or a remap throw leaves
     `learningPad` set and plays nothing.
   - `AppState.init` (and therefore `launch`) passes
     `remapStore.load()` as `PadSession.init`'s `savedBindings:` — a relaunch
     reconstructs the remapped session; malformed bytes are skipped by the
     existing core restore path.
4. `Sources/DrumPadApp/RootView.swift`: a "Remap" button beside "How to connect"
   (always-visible chrome, matching the existing help-button placement; the
   actual re-binding still requires striking the hardware pad, so a child
   mashing pads cannot change anything). Contract: the button toggles learn
   mode — off it calls `startLearning(pad: 0)`, on it calls `stopLearning()`
   (its label flips to "Stop learning" while `learningPad != nil`);
   while `learningPad != nil`, tapping any pad retargets the gesture
   (`startLearning(pad: index)`), and the target pad renders with a distinct
   border so the grown-up sees which pad is waiting for a strike.
5. `docs/invariants.md` AppState section: pin the learn-mode guarantees
   (interception wins over triggering; only velocity > 0 valid notes bind;
   every successful bind persists; relaunch restore path).

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (visibility + doc
comments), `Sources/DrumPadApp/RemapStore.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/AppStateRemapTests.swift` (new), `docs/invariants.md`.

**Acceptance criteria.** Tests use a fake `RemapStore` and the existing fake
`PadAudio` — no hardware:
1. Bind: with a mapped session, `startLearning(pad: 4)`; `feed(note: 40,
   velocity: 100)` → `learningPad == nil`, the fake store received the session's
   `savedBindings()` bytes (decodable via `RemapPersistence.decodeBindingData`
   to `[40: 4]`), the feed returned nil (the bind consumed the strike — no
   playback, no flash); a later `feed(note: 40, velocity: 100)` flashes pad 4.
2. Non-binding events: while learning, `feed(note: 40, velocity: 0)` and
   `feed(note: 200, velocity: 100)` leave `learningPad` set and the store
   untouched.
3. Restore across relaunch: a second `AppState` constructed with the same fake
   store (whose `load()` returns the bytes from criterion 1) maps note 40 to pad
   4 — `feed(note: 40, velocity: 100)` flashes pad 4 without any discovery
   re-mapping it elsewhere.
4. `stopLearning()` clears `learningPad`; a strike after it triggers normally
   (outcome plays through the audio seam).
5. `UserDefaultsRemapStore` round-trips bytes through its key (a test using a
   dedicated suite name), and `SilentAudio`/existing AppState tests pass
   unchanged.

### Recording, part 1/2: Drive PadSession's record lifecycle from AppState with an injectable mic-capture seam (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** Brief R5 / PLAN.md §8: long-press a pad to record a sound and temporarily
replace that pad's sound. The core is built and tested — `RecordingSession`
(padDown/padUp/tick/commit; 0.6 s arm threshold, 8 s auto-cap) and `PadSession`'s
record integration (`record(pad:at:)`, `recordTick(now:)`, `release()`,
`commitRecording(_:forPad:)`, strike suppression of the recording pad) — but that
surface is internal to DrumPadCore (lesson L2) and nothing in DrumPadApp drives it.
This part wires the lifecycle into `AppState` against an injected capture seam so the
whole gesture runs headlessly in tests. Part 2/2 ("Real mic capture, long-press UI,
and the permission pre-prompt for recording") adds the AVFoundation recorder, the
permission flow, and the RootView gesture, and `requires part 1/2 landed`.

**Approach.**
1. Visibility only (precedent: the `masterVolume` / `voiceBuffer(forPad:)` widenings
   already merged): in `Sources/DrumPadCore/PadSession.swift` make public
   `record(pad:at:)`, `recordTick(now:)`, `release()`, `commitRecording(_:forPad:)`,
   and `isRecording`; in `Sources/DrumPadCore/RecordingSession.swift` make public
   `RecordAction` and `StopReason`. `RecordState` and `VoicePoolError` stay internal
   (AppState uses `try?` and the action enum only). No logic change.
2. New `Sources/DrumPadApp/MicCapture.swift`: protocol `MicCapture { func start()
   throws; func stop() throws -> [Float]? }` (samples are mono at the session rate;
   nil means nothing was recorded), plus `struct UnavailableMicCapture: MicCapture`
   whose `start()` throws a new `MicCaptureError.unavailable` — the default backend,
   the same pattern as `SilentAudio`.
3. Extend the `PadAudio` seam (`Sources/DrumPadApp/AudioPlayback.swift`) with
   `func replace(pad: Int, samples: [Float])`: a default no-op via protocol extension
   (`SilentAudio` conforms unchanged); `AudioPlayback` implements it by rebuilding
   that pad's `AVAudioPCMBuffer` with the same conversion as `init` and swapping
   `pcmBuffers[pad]`, so a committed override plays through the existing graph
   (§8: "the new sound plays immediately from that pad"). Pads with no node are a
   no-op.
4. `AppState` record lifecycle (MainActor, injectable clock; new
   `mic: MicCapture = UnavailableMicCapture()` init parameter beside `audio`):
   - `@Published private(set) var recordingPad: Int?` — the published mirror, set
     and cleared by the action handlers below (nil when idle).
   - `recordPress(pad:)` → `session.record(pad: pad, at: now())`;
     `recordRelease()` → `session.release()`;
     `tickRecordGesture()` → `session.recordTick(now: now())`.
   - One private handler for the returned `RecordAction`, plus a private
     `captureArmed` flag distinguishing "capture started" from "gesture armed only":
     `.recordingStarted(pad)` → `recordingPad = pad`, then `try mic.start()`; on a
     successful start `captureArmed = true`; if start throws, end the gesture
     immediately (`session.release()`) so nothing stays armed. `.stopped(pad,
     reason)` → `recordingPad = nil`; commit only when `captureArmed` (clear the
     flag first): `let buffer = try? mic.stop()`; if a non-nil buffer,
     `try? session.commitRecording(buffer, forPad: pad)` and, when the session now
     reports an override (`session.voiceBuffer(forPad: pad)` non-nil),
     `audio.replace(pad: pad, samples: thatBuffer)` so playback swaps to the
     peak-normalized override. `.pendingLongPress` / `.cancelled` / nil → no state
     change.
5. `docs/invariants.md` AppState section: pin the lifecycle guarantees (arm at the
   threshold via tick; release before the threshold cancels; auto-cap commits;
   capture-start failure ends the gesture without commit; a successful commit swaps
   the audio buffer).

**Files touched.** `Sources/DrumPadCore/PadSession.swift` and
`Sources/DrumPadCore/RecordingSession.swift` (visibility + doc comments),
`Sources/DrumPadApp/MicCapture.swift` (new),
`Sources/DrumPadApp/AudioPlayback.swift` (`PadAudio.replace`),
`Sources/DrumPadApp/AppState.swift`, `Tests/DrumPadAppTests/AppStateRecordTests.swift`
(new), `docs/invariants.md`.

**Acceptance criteria.** Tests use a fake `MicCapture`, a fake `PadAudio` recording
`replace` calls, and the injectable clock — no hardware:
1. Arm + manual stop: `recordPress(pad: 3)`; `tickRecordGesture()` at +0.6 s →
   `recordingPad == 3` and the fake's `start()` was called; `recordRelease()` → the
   fake's buffer `[0.5, -0.25]` is committed: a later `feed` of pad 3's mapped note
   returns an outcome with `voiceIsOverride == true`, and the fake audio recorded
   `replace(pad: 3, samples:)` whose max absolute sample is 1.0 (peak-normalized by
   `VoicePool.setOverride`).
2. Release before the threshold: press, tick at +0.3 s, release → `recordingPad`
   stays nil, `start()` is never called, and a strike still reports
   `voiceIsOverride == false`.
3. Auto-cap: press, tick at +0.6 s (arms), tick at +8.6 s (8.0 s after the arm
   instant) → the gesture stops and commits with no release; `recordingPad == nil`.
4. Capture failure: a fake whose `start()` throws but whose `stop()` returns a valid
   buffer → no commit happens (the `captureArmed` guard), `recordingPad` returns to
   nil, no trap; subsequent strikes play the kit default.
5. `stop()` returning nil → no commit, the pad keeps its kit sound,
   `recordingPad == nil`.
6. `SilentAudio` still compiles without implementing `replace` (default no-op), and
   the existing AppState / launch / MIDILink tests pass unchanged.

### Count endpoint qualification from pad-range notes only (planned 2026-12-09 by the plan role) — retired 2026-12-09 by the plan role

**Retired 2026-12-09 by the plan role: the deliverable already exists on main — `PortSelector.padNoteRange` and the in-range qualification filter in `Sources/DrumPadCore/PortSelection.swift`, `testEndpointWithOutOfRangeNotesNeverQualifies` in `Tests/DrumPadCoreTests/PadSessionTests.swift`, the acceptance-criteria tests in `Tests/DrumPadCoreTests/PortSelectionTests.swift`, and the re-pinned multi-port guarantee in `docs/invariants.md` are all present at main's tip (landed by 0f443da, reviewed at bd7ba19), exactly as the feature role's plan-defect note stated.**

**Reworked 2026-12-09 by the plan role after the feature role's plan-defect note: the mixed-set rule is now the in-range count (Approach step 2), and the eviction-test/invariants fate is decided in the entry below.**

**ci-role note 2026-12-09:** the user answered QUESTIONS.md "Endpoint eviction on qualification crossing" with Option 2 (retire the eviction expectation, keep keep-all-qualifiers), and the ci role implemented it on main: the red `testEndpointCrossingQualificationAfterMappingEvictsOldSelection` is rewritten as `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` (green, pins keep-all), docs/invariants.md's multi-port bullet re-pins keep-all-qualifiers as the contract, and the BUGS.md entry moved to Fixed. This entry's defect-2 premise ("the eviction test is red on main's tip … this plan rewrites it") is therefore stale for the plan role to rework: the pad-range qualification rule still stands as a behavior change, but its session-level rewrite should either land as a new test beside `testEndpointCrossingQualificationAfterMappingKeepsBothQualifiers` or be dropped; the invariants pin list already names the ci-rewritten test.

**Goal.** PLAN.md §7: "with multiple enumerated ports, prefer the port that emits
pad notes, else merge all" — a port "emits pad notes" only when its notes fall in the
detected pad range. Today `PortSelector.select` (Sources/DrumPadCore/PortSelection.swift)
qualifies a connection on its raw distinct-note count
(`Set($0.notes).count >= PadMapper.padCount`), so noise notes qualify junk endpoints:
each 0–127 guard is per-note, not per-port, and the sibling plan ("Ignore MIDI
notes outside 0–127 wherever they enter the core") closes only that one source. Any
future junk source — a function-button note the controller re-labels into range, a
duplicate endpoint — still qualifies, and `handle` merges the junk endpoint's gate
notes with the pad endpoint's (merged fallback), reintroducing the wrong-route the
qualification exists to prevent. With the per-note 0–127 guard merged (2026-12-09),
out-of-range notes never enter a connection's note set, so the existing count qualifies
everything and this plan's range rule becomes the only active filter — the observable
behavior change is at the port level.

**Approach.** Replace the raw count in `PortSelector.select` with a pad-range count:

1. New pure helper in PortSelection.swift: `static func padNoteRange(
   from connections: [MIDIConnection]) -> Range<Int>?` — the first connection, in
   first-seen order, whose note set holds at least `PadMapper.padCount` (16) distinct
   notes anchors the range: its lowest note through lowest + 15, or nil when no
   connection holds 16 distinct notes. It answers the spec's first clause (the
   single-controller case determines the range; no connection, no range).
2. Qualification becomes: a connection qualifies iff its note set holds at least
   `PadMapper.padCount` (16) distinct notes **inside the derived range**. Junk notes
   mixed into an otherwise valid set do not disqualify the connection — a controller
   emitting pad notes plus an occasional extra note inside 0–127 (e.g. note 17 beside
   1…16) is still the pad port — while a connection whose notes all lie outside the
   range never qualifies. If nothing qualifies the merged fallback returns all
   connections unchanged (today's contract). This is the mixed-set rule the defect
   note asked the plan to pick: the in-range count, not an all-notes-in-range test.
3. `PortSelector` stays the only place the rule lives; `handle` (step-2 gate) and
   `feedMapperUntilMapped` keep calling `select` and passing full note sets. Doc
   comment: state "prefer the port that emits pad notes" as the range rule — a port
   qualifies on ≥16 distinct notes inside the derived range — and that mixed
   pad-plus-extra sets still qualify.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Eviction-test and invariant fate (defect 2).**
`testEndpointCrossingQualificationAfterMappingEvictsOldSelection`
(Tests/DrumPadCoreTests/PadSessionTests.swift) pins a sole-qualifier eviction that has
never existed; it is red on main's tip and owned by the open BUGS.md entry and the open
QUESTIONS.md decision "Endpoint eviction on qualification crossing". This plan rewrites
it — QUESTIONS.md option 2's "rewrite ... for a case the current contract supports" —
as `testEndpointWithOutOfRangeNotesNeverQualifies`, pinning the range rule at the
session level: with A auto-mapped from 1…16 and B accumulating 64…79 (16 distinct,
none inside range 1–16), B never joins the selection — B's note-70 strike returns nil
— while A keeps serving (note 1 routes to pad 0, `connectionStatus == .connected`).
The rewrite does not decide the eviction question: the BUGS.md entry and the
QUESTIONS.md entry stay open and untouched, and if the user later chooses
sole-qualifier eviction, that work revisits this test's A-routes assertion.
docs/invariants.md's multi-port guarantee is re-pinned to the range rule (qualify =
≥16 distinct notes inside the derived range; all qualifiers are kept —
keep-all-qualifiers is unchanged; eviction remains an unimplemented expectation per the
open question) and its pin list names the rewritten test. In PadSessionTests, also
correct `testEndpointDisappearanceDropsItsCollectorFromSelection`'s comment: it claims
the merged fallback keeps both endpoints selected, but A qualifies alone both before
and after this change (B's single note 5 is inside the range but below 16 distinct);
B's note-5 strike routes through A's gate because note 5 is among A's notes.

**Files touched.** `Sources/DrumPadCore/PortSelection.swift`,
`Tests/DrumPadCoreTests/PortSelectionTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift` (the eviction-test rewrite and the one
stale comment), `docs/invariants.md` (re-pin the multi-port-selection guarantee with
the pad-range rule; the spec names §7 filtering).

**Acceptance criteria.** Given connections built from `MIDIEndpointInfo` with note
sets (a fresh `PortSelector` call each time):

1. Single controller 1...16 → `select` returns it. Two controllers on the two
   documented presets — one holding 1...16 and one holding 101...116 — with the
   1...16 connection first-seen: the derived range anchors at 1 (1–16), the
   101...116 set lies outside it, and the selection is {1...16} only — the
   pad-only port wins, which is §7's "prefer the port that emits pad notes".
2. Mixed set: a connection holding 1...16 plus note 17 (17 distinct, 16 inside the
   derived range 1–16) → it qualifies and `select` includes it; a connection of pure
   junk (notes 100...115, all outside 1–16) → excluded from the selection when
   another connection qualifies.
3. No connection holds 16 distinct notes — or none holds 16 distinct notes inside
   the derived range (a scattered 16-note set can anchor a range it does not fill) —
   → merged fallback: `select` returns all connections (existing fallback tests keep
   passing).
4. Session level: the rewritten `testEndpointWithOutOfRangeNotesNeverQualifies` passes
   — B's out-of-range accumulation never joins the selection (B's strikes return nil)
   and A's mapped strikes keep routing.
5. The existing tests keep passing unchanged —
   `testSelectPrefersQualifyingConnectionsInFirstSeenOrder`,
   `testSelectFallsBackToAllWhenNoneQualify`, `testSelectQualifiesOnDistinctNotesNotDuplicates`,
   `testSelectWithEmptyInputReturnsEmpty`, `testMultiPortOnlySelectedTrigger`,
   `testMergedFallbackMultiPort`, `testEndpointCrossingQualificationAfterMappingJoinsGate`,
   `testEndpointDisappearanceDropsItsCollectorFromSelection` — each one's note sets stay
   within their derived range or hold under 16 distinct notes, so the range rule is
   invisible to them.

**Verification note.** `swift build` passes on main's tip; the open BUGS.md entry
"EndpointNoteStoreTests do not compile" (the `isLive` break) had merged as fixed when this
plan was claimed, so `swift test` compiles and ran green (272 XCTest tests, 0 failures;
the renamed and new tests observed passing).

### Grid polish and a grown-ups-only master volume in the app UI (planned 2026-12-09 by the plan role — part 4/5 of the app-target series) — done 2026-12-09 by the feature role

**Note (steward 2026-12-09):** this entry sat under `## Done` but was never implemented — the
plan-role commit that added it (3166ef5) appended it after the pad-range plan had already moved
to Done, and no feature commit or `DrumPadApp` code carries it (no master-volume or grown-ups
surface exists in `Sources/DrumPadApp`). Refiled here at the back of the queue; the plan role
should treat it as open work, and part 5/5 (recording/mic capture, referenced by part 3/5) is
still unplanned.

**Goal.** PLAN.md §10: "top bar with kit name, master volume, and a ⚙️ grown-ups sheet";
the brief: "Everything configurable lives behind a grown-ups gesture; a child mashing pads
cannot break or permanently change anything" and "4×4 grid … in the hardware's reading order
(top-left = first)". The core multiplier already exists and is tested (`PadSession.masterVolume`,
`setMasterVolume(_:)` throwing `PadSessionVolumeError.outOfRange`, gain multiplied once at the
outcome — done 2026-12-09, "Add master-volume surface to PadSession" in PLANS-DONE.md, which
defined the slider UI as app-layer work left for this entry). `RootView` shows a bare grid with
no pad identity, and both symbols are internal to DrumPadCore (lesson L2 pattern), so this entry
adds: numbered pads in reading order, and a master-volume slider reachable only through a
long-press (grown-ups) gesture on the status text.

**Approach.** Three files, no new dependencies:

1. `Sources/DrumPadCore/PadSession.swift` — visibility only: make `masterVolume` a
   `public private(set)` property and `setMasterVolume(_:)` `public` (same forwarder pattern as
   `voiceBuffer(forPad:)` in part 3/5). No behavior change; existing PadSessionTests are the
   behavior pin.
2. `Sources/DrumPadApp/AppState.swift` — add `@Published private(set) var masterVolume: Double`
   mirrored from the session in `init` and `sync()`, plus
   `func setMasterVolume(_ value: Double)` that clamps to `0.0...1.0` (so the throwing core
   setter can never reject the UI's value) and forwards, then `sync()`s.
3. `Sources/DrumPadApp/RootView.swift` — label each pad with its reading-order number
   (index + 1, 1–16, top-left first) as overlay text on the pad shape; add a slider
   (`0.0...1.0`) bound to `appState.masterVolume` via `appState.setMasterVolume`, hidden by
   default and toggled by `.onLongPressGesture` on the status text. Update the file's header
   comment, which currently says siblings own master volume.

No AVFoundation, no CoreMIDI: builds with `swift build`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`, `Sources/DrumPadApp/AppState.swift`,
`Sources/DrumPadApp/RootView.swift`, `Tests/DrumPadAppTests/AppStateTests.swift`,
`docs/invariants.md` (new bullets under the existing "AppState (app-target state bridge)"
section).

**Acceptance criteria.**

1. Volume surface (new tests in `AppStateTests`): after feeding 16 distinct notes so the session
   maps, `appState.masterVolume` starts at `1.0`; after `setMasterVolume(0.5)`, a strike of a
   mapped note returns an outcome whose gain is exactly half the gain the same strike returned
   at default volume (velocity 127: 1.0 → 0.5); `setMasterVolume(1.5)` and `setMasterVolume(-1)
   ` clamp to `1.0` and `0.0` respectively and never throw; the flashing pad list is unchanged
   at volume 0 (existing core semantics). `sync()` refresh means the published mirror matches
   `session.masterVolume` after each call.
2. Pad identity (verifiable by reading `RootView`): the grid renders 16 pads labeled `1`…`16`
   row-major with `1` at top-left, matching the hardware reading order; existing flash
   highlighting is untouched.
3. Grown-ups gate (verifiable by reading `RootView`): the volume slider is not in the default
   view; a long-press on the status text reveals it, and dragging it within `0...1` updates
   `appState.masterVolume` through `setMasterVolume`. A child tapping pads cannot reach it
   (no tap gesture reveals it).
4. Layering: no new imports anywhere (`grep -rn "import" Sources/DrumPadApp` unchanged set:
   SwiftUI, Foundation, DrumPadCore); `PadSession.swift` changes are visibility modifiers only.
5. `swift build` and `swift test` pass with the new tests included; the existing
   master-volume PadSessionTests pass unchanged.

### Wire live MIDI input into the app: CoreMIDI connection, pure byte-stream parsing, and the connection dot + "How to connect" help (planned 2026-12-09 by the plan role — part 2/5 of the app-target series) — done 2026-12-09 by the feature role

**Goal.** PLAN.md R2/M0: the app connects to the SMC-PAD over Bluetooth MIDI
*inside the app*, and struck pads must reach `PadSession` from real CoreMIDI
traffic. Today the app layer only has `AppState.feed(note:velocity:)`, a
simulation seam with a hard-coded "simulated" endpoint; nothing imports
CoreMIDI, nothing parses raw MIDI bytes, and `PadSession.endpointDisappeared`
(Sources/DrumPadCore/PadSession.swift) is internal, so the app module cannot
report a disconnect at all. After this part, plugging in the controller (or a
virtual MIDI source) flips the status dot to connected, strikes auto-map and
flash the grid, and the brief's Settings-pairing quirk gets ship help text.

**Approach.**

1. **Pure parser in DrumPadCore — `Sources/DrumPadCore/MIDIPacketParser.swift`
   (new).** A small stateful `MIDIPacketParser` (final class, no CoreMIDI
   import): `mutating func append(_ bytes: [UInt8]) -> [PadEvent]` decodes
   running-status note-on (0x9n)/note-off (0x8n) messages of any channel — the
   controller's channel and note numbers vary by preset, so nothing here is
   channel- or note-range-specific (auto-map owns that) — and buffers a
   partial message across calls so a message split across packet boundaries
   emits once, on completion. Any other status byte (sysex 0xF0/0xF7, program
   change, system real-time, cable events) resets running status and produces
   no events; clock/tick bytes are ignored. Velocity 0 note-ons decode to
   velocity-0 `PadEvent`s (releases) unchanged — `PadMapper.note` already
   ignores them. No new PadSession logic: the parser only produces `PadEvent`s.
2. **Public disconnect seam — `Sources/DrumPadCore/PadSession.swift`.** Make
   `endpointDisappeared(id:)` public (it already returns whether the status
   flipped and unflashes the grid; no behavior change) so the app module can
   report endpoint loss. Doc comment updated to say callers use it on
   CoreMIDI endpoint-removal notifications.
3. **AppState input seam — `Sources/DrumPadApp/AppState.swift`.** Add
   `func midiData(endpointID: String, endpointName: String, bytes: [UInt8])`
   (parses via an owned `MIDIPacketParser`, feeds each event through
   `session.handle(_:from:)` with a `MIDIEndpointInfo` for that id) and
   `func midiEndpointAppeared(id:name:)` / `func midiEndpointDisappeared(id:)`
   forwarding to the session's public methods; both refresh the published
   mirrors via the existing `sync()`. The existing `feed(note:velocity:)`
   simulation stays. All parsing and session routing stay testable here
   without CoreMIDI.
4. **CoreMIDI glue — `Sources/DrumPadApp/MIDILink.swift` (new).** A thin
   `MIDILink` wrapper around `MIDISourceCreate`/`MIDIResolveEndpoints`
   (CoreMIDI, app module only): enumerates MIDI sources, opens one
   connection, receives packets and forwards them to `AppState.midiData`, and
   installs a property-change listener mapping endpoint appearance/removal to
   `midiEndpointAppeared`/`midiEndpointDisappeared`. Started from
   `DrumPadApp.swift`'s success branch. This file is the only CoreMIDI import
   in the repo; it is glue over the tested seams above.
5. **UI — `Sources/DrumPadApp/RootView.swift`.** Add a connection-status dot
   (filled green when `connectionStatus == .connected`, gray otherwise) next
   to the status text, and a "How to connect" button presenting a sheet with
   the ship help text: pair the SMC-PAD over Bluetooth MIDI *inside this app*
   (not iOS Settings — Settings-level pairing is known to break the app
   connection; unpair/forget it in Settings if a connection fails), USB-C is
   the zero-config fallback. Exact strings are not contract; keep them short
   and kid-parent friendly.

No changes to mapping, selection, or synthesis. `swift test` covers the parser
and AppState wiring; the CoreMIDI glue itself is verified only on a device —
the user's M0 hardware pass exercises it.

**Files touched.** `Sources/DrumPadCore/MIDIPacketParser.swift` (new),
`Sources/DrumPadCore/PadSession.swift` (one visibility change),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/MIDILink.swift`
(new), `Sources/DrumPadApp/DrumPadApp.swift` (start the link),
`Sources/DrumPadApp/RootView.swift` (dot + help sheet),
`Tests/DrumPadCoreTests/MIDIPacketParserTests.swift` (new),
`Tests/DrumPadAppTests/AppStateTests.swift`, `docs/invariants.md` (new
subsystem section pinning the parser guarantees).

**Acceptance criteria.**

1. Parser (new `MIDIPacketParserTests`): `append([0x90, 60, 100, 61, 101])`
   (note-on, channel 0, running status) yields two events — note 60 velocity
   100, then note 61 velocity 101. A note-off `append([0x80, 60, 0])` yields
   note 60 velocity 0. A message split across two appends
   (`[0x91, 64]` then `[127]`) yields nothing on the first call and one event
   (note 64 velocity 127) on the second. Sysex between notes
   (`[0xF0, 1, 2, 0xF7, 0x90, 40, 90]`) yields only the note-40 event. Empty
   and single-status-byte appends yield nothing.
2. AppState wiring (new tests in `AppStateTests`):
   `midiData(endpointID: "smc", ...)` with bytes carrying 16 distinct
   note-ons maps the notes in order and flashes the matching pad index
   (`flashingPads` contains 0 after the first mapped strike); a subsequent
   `midiEndpointDisappeared(id: "smc")` sets `connectionStatus == .disconnected`
   and empties `flashingPads` (grid panic via the existing session behavior);
   `midiEndpointAppeared` afterwards returns the status to `.connected`.
   Existing `feed`/`tickFlashExpiry` tests keep passing unchanged.
3. UI: with `connectionStatus == .connected` the dot renders in the connected
   state and with `.disconnected` in the other (verifiable by reading
   `RootView`'s switch over `ConnectionStatus` — both cases handled, no
   default-less gap); the "How to connect" sheet exists and its text tells
   the user to connect inside the app, warns about Settings-level pairing,
   and mentions the USB-C fallback.
4. `MIDIPacketParser.swift` and `PadSession.swift` contain no CoreMIDI import
   (grep `import CoreMIDI` over `Sources/DrumPadCore` finds nothing); the only
   file importing CoreMIDI is `MIDILink.swift`.
5. `swift build` and `swift test` pass with the new tests included.

### Play pad sounds through an AVAudioEngine graph: preloaded one-shot voices, velocity → gain (planned 2026-12-09 by the plan role — part 3/5 of the app-target series) — done 2026-12-09 by the feature role

**Goal.** PLAN.md M1: "Audio engine: 16 preloaded voices, note → trigger,
velocity → gain" — the brief's core experience: a struck pad *plays its sound*.
Today nothing produces audio: `VoicePool` (Sources/DrumPadCore/VoicePool.swift)
renders and preloads kit buffers but is pure Foundation, and the app layer has
no sound path at all — `AppState.feed` returns the `PadSessionOutcome`
(pad, gain) with nowhere to send it. After this part, striking a mapped pad
plays its preloaded one-shot through `AVAudioEngine` at the velocity-mapped
gain, with the pure logic and the audio glue cleanly separated.

**Approach.**

1. **Public buffer seam — `Sources/DrumPadCore/PadSession.swift`.** Add
   `public func voiceBuffer(forPad index: Int) -> [Float]?` forwarding to the
   internal `pool.voice(forPad:)?.buffer` (nil for unassigned/out-of-range
   pads). No behavior change; this is the app's only route to the rendered
   kit buffers (`pool` is internal — DrumPadApp cannot reach it otherwise).
   Doc comment notes the caller is the app-layer audio graph, which preloads
   at launch. `VoicePool` itself is untouched and stays pure.
2. **Audio seam protocol + playback engine —
   `Sources/DrumPadApp/AudioPlayback.swift` (new).** A small
   `protocol PadAudio { func play(pad: Int, gain: Double) }` plus two
   conformances: `SilentAudio` (no-op, the default so tests and previews need
   no hardware) and `AudioPlayback`, the AVAudioEngine implementation: built
   with the session's sample rate and the 16 kit buffers (from
   `PadSession.voiceBuffer(forPad:)`), it creates one `AVAudioPlayerNode` per
   pad with its buffer preloaded as an `AVAudioPCMBuffer`, connected to the
   engine's main mixer; `play(pad:gain:)` sets that node's volume to `gain`
   and schedules the buffer at `now`. `start()` starts the engine and throws
   on failure. This file is the only `import AVFoundation` in the repo.
3. **AppState wiring — `Sources/DrumPadApp/AppState.swift`.** Add an
   injected `audio: PadAudio` (default `SilentAudio()`) stored property set
   at init; in `feed(note:velocity:)`, when the session outcome is non-nil,
   call `audio.play(pad: outcome.pad, gain: outcome.gain)` (outcome gain
   already includes masterVolume). No new session logic.
4. **App entry — `Sources/DrumPadApp/DrumPadApp.swift`.** Construct an
   `AudioPlayback` from the session's buffers, attempt `start()`; if it
   throws (no audio hardware), fall back to `SilentAudio` rather than
   crashing — the app stays usable silently. Inject the result into
   `AppState`.

The graph shape is PLAN.md's: one `AVAudioEngine`, 16 × `AVAudioPlayerNode`
(one-shot, schedule at now, per-pad volume as the gain). No FX, no sequencer,
no input tap (recording is part 5/5).

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (one public
forwarder), `Sources/DrumPadApp/AudioPlayback.swift` (new),
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/DrumPadApp.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`, `Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (new subsection pinning the audio-seam guarantees under
the existing AppState section).

**Acceptance criteria.**

1. Trigger path (new tests in `AppStateTests` with a recording fake
   `PadAudio`): after feeding 16 distinct notes so the session maps, a strike
   of a mapped note at velocity 127 records `play(pad: <the mapped pad>,
   gain: 1.0)` (velocity 127 → `PadMapper.gain` returns 0.3 + 0.7·126/126 =
   1.0, masterVolume defaults to 1.0); at velocity 1 the recorded gain is
   0.3. An unmapped note and a velocity-0 release record no call. The
   existing flash/connection tests keep passing unchanged.
2. Buffer seam (new test in `PadSessionTests`): after mapping, a mapped pad's
   `voiceBuffer(forPad:)` returns the kit buffer (non-empty, same count as
   `SynthKit.render` produces at the session's sample rate); an unassigned or
   out-of-range index returns nil.
3. Audio glue: `AudioPlayback` preloads one buffer per assigned pad and
   `play(pad:gain:)` schedules it at the given volume (verifiable by reading
   the implementation: per-pad node lookup, volume assignment, schedule call —
   no audio hardware needed for the check); engine start failure degrades to
   `SilentAudio`, not a crash (DrumPadApp's fallback branch handles the throw).
4. Layering: `grep -rn "import AVFoundation" Sources` finds it only in
   `AudioPlayback.swift`; `Sources/DrumPadCore` contains no AVFoundation
   import; `VoicePool.swift` is unchanged.
5. `swift build` and `swift test` pass with the new tests included.

### Add the DrumPadApp executable target: app entry, session-backed AppState, and a status + flash view (planned 2026-12-09 by the plan role — part 1/5 of the app-target series) — done 2026-12-09 by the feature role

**Goal.** The user answered the QUESTIONS.md app-target fork on 2026-12-09 with
Option 1 — "build an iPadOS app target here" — starting PLAN.md §11's app
milestones inside this repo. This part stands the target up with the thinnest
playable scaffold: a SwiftUI app that owns a `PadSession` built on
`KitAssignment.defaultKit`, exposes its mapping/flash/connection state, and
renders a status line plus a 4×4 grid of pads that light when struck. Hardware
(CoreMIDI), sound (AVAudioEngine), grid polish, and recording are sibling parts
planned in later runs (each `requires part 1/5 landed`); this part must keep
`swift build`/`swift test` green on the host and make the app-state logic
unit-testable.

**Approach.**

1. `Package.swift`: add `.iOS(.v17)` next to `.macOS(.v13)`; add executable
   target `DrumPadApp` (path `Sources/DrumPadApp`, dependency `DrumPadCore`)
   and test target `DrumPadAppTests` (dependency `DrumPadApp`). A test target
   may depend on an executable target with this toolchain — verified in a
   scratch package: `swift test` compiled and ran the dependent tests.
2. Make the app-facing DrumPadCore surface `public` — visibility-only, no
   behavior change; everything else stays internal: `KitSound`; `KitAssignment`
   (with `defaultKit` and `mapping`); `PadEvent` and `MIDIEndpointInfo` (each
   gains an explicit `public init` — a public struct's memberwise init is
   internal, and the app constructs both); `PadSessionOutcome` (public fields);
   `ConnectionStatus`; and on `PadSession`: `init(sampleRate:kitAssignment:now:savedBindings:)`,
   `handle(_:from:)`, `endpointAppeared(_:)`, `connectionStatus`, `isMapped`,
   `flashingPads`, `isFlashing(pad:)`, `advance(now:)`.
3. `Sources/DrumPadApp/DrumPadApp.swift`: `@main struct DrumPadApp: App` whose
   `WindowGroup` hosts `RootView`; it builds an `AppState` (48_000 Hz,
   `KitAssignment.defaultKit.mapping`, wall-clock closure) through a throwing
   factory and, on failure, shows a plain text error view instead of trapping
   at launch.
4. `Sources/DrumPadApp/AppState.swift`: `@MainActor final class AppState:
   ObservableObject` owning the `PadSession`; `@Published` mirrors of `isMapped`,
   `flashingPads`, `connectionStatus`; the clock is an injectable
   `now: @escaping () -> Double` (default wall-clock) so tests control flash
   expiry. Two seams: `feed(note: Int, velocity: Int) -> PadSessionOutcome?`
   builds `MIDIEndpointInfo(id: "simulated", name: "Simulated SMC-PAD",
   isSource: true)`, calls `session.endpointAppeared(_:)` then
   `session.handle(_:from:)`; `tickFlashExpiry()` calls
   `session.advance(now:)`.
5. `Sources/DrumPadApp/RootView.swift`: status text (connected/disconnected
   from `connectionStatus`; "Ready" vs "Listening for pads…" from `isMapped`)
   and a 4×4 `LazyVGrid` of 16 rounded pads in reading order (pad index 0–15,
   row-major), each highlighted while `flashingPads` contains it. No haptics,
   per-sound colors, master volume, or grown-ups sheet — siblings own those.

**Files touched.** `Package.swift`; new `Sources/DrumPadApp/DrumPadApp.swift`,
`Sources/DrumPadApp/AppState.swift`, `Sources/DrumPadApp/RootView.swift`,
`Tests/DrumPadAppTests/AppStateTests.swift`; visibility-only edits to
`Sources/DrumPadCore/PadSession.swift` (`PadSession`, `PadSessionOutcome`),
`KitAssignment.swift`, `KitSound.swift`, `PadMapper.swift` (`PadEvent`),
`MIDIService.swift` (`MIDIEndpointInfo`), `ConnectionTracker.swift`
(`ConnectionStatus`); `docs/invariants.md` (new "AppState (app-target state
bridge)" section pinning the feed → map → flash guarantees).

**Acceptance criteria.**

1. `swift build` succeeds and produces the `DrumPadApp` executable, and
   `swift test` passes with the new `DrumPadAppTests` and every existing
   `DrumPadCoreTests` unchanged (the visibility edits alter no behavior).
2. Given a fresh `AppState` with a controllable clock and no feeds, its
   published state reports `.disconnected` and not-mapped.
3. Feeding 16 distinct notes (1…16 at velocity 100) through
   `feed(note:velocity:)` returns nil for every discovery feed, ends with
   `isMapped` true and `connectionStatus` `.connected`; a following strike of
   an already-mapped note (note 1) returns an outcome with `pad == 0`.
4. After mapping, `feed(note: 5, velocity: 100)` returns an outcome with
   `pad == 4` (ascending sort: note 5 is the fifth distinct note) and pad 4
   appears in `flashingPads`; after `tickFlashExpiry()` past
   `GridSessionState.defaultFlashDurationSeconds` (0.2 s) pad 4 is no longer
   flashing.
5. Constructing the app state with an out-of-range sample rate (e.g. 0 —
   outside `VoicePool.minSampleRate`…`maxSampleRate`) surfaces an error to the
   caller instead of trapping: a test pins that the throwing initializer throws
   and the entry point's error-view path is the fallback.

### Ignore MIDI notes outside 0–127 wherever they enter the core (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The validation bar the project already holds — "bad input must be rejected or
skipped, never silently masquerade" — is enforced on the remap and persistence paths
(`PadMapper.remap` throws `RemapError.noteOutOfRange` outside 0–127;
`PadMapper.restore` skips bad pairs; `RemapPersistence.decodeBindingData` throws
`PadGridError.invalidBindings`) but not on the live-event paths: `PadMapper.observe`,
`NoteCollector.observe` (`Sources/DrumPadCore/DiscoveryState.swift`), and
`PadSession.handle` accept any `Int` note. A strike whose note is outside the MIDI note
range 0–127 — a malformed or hostile payload, or firmware sending junk — occupies one of
the 16 auto-map slots, can push a genuine pad note out of the mapping, and (post-gate)
routes to a voice. The brief's bar: "a child mashing pads cannot break anything" — the
same must hold for a controller emitting junk. The fix is one rule applied everywhere it
holds: a velocity-127 event whose note is outside 0–127 is not a pad strike — ignore it,
do not record it, do not count it.

**Approach.** Add the range guard at the two points where events enter state, reusing the
existing 0–127 contract (the same range `PadMapper.remap` and
`RemapPersistence.decodeBindingData` enforce — no new error type; these methods return no
error today and gain none):

1. `PadMapper.observe`: after the velocity-0 guard, skip events with
   `!(0...127).contains(event.note)` — the note never enters `observedNotes`, so it can
   never claim an auto-map slot.
2. `NoteCollector.observe` (`Sources/DrumPadCore/DiscoveryState.swift`): same guard — the
   note never enters the collector's set, so it cannot qualify an endpoint under
   `PortSelector.select` (which counts distinct notes) nor fill the gate set in
   `PadSession.handle` step 2.
3. `PadSession.handle` needs no separate guard: with the store and mapper already
   skipping out-of-range notes, step 2's `mappedNotes` membership check drops them
   (they were never recorded). Doc-comment updates only: state the 0–127 contract on
   `observe` and the two doc comments that describe collection (`EndpointNoteStore.observe`,
   `handle` step 1).

Tests today bake in the hole and must change with it (this is the observable flip):
`PadMapperTests.testObservationsAfterMappingAreIgnoredForMapping` and
`PadMapperTests.testReleaseEventsDoNotCountTowardAutoMap` feed `note: 200`; the
`PadSessionTests` qualification-crossing tests (`note: 200` as endpoint B's 16th,
qualifying, distinct note) feed it too. Replace those notes with unused in-range values
(the flows take 1–16 and 100–106; 17–99 is free — pick values that keep the intended
ordering/qualification semantics) and add the new guard tests below.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Sources/DrumPadCore/DiscoveryState.swift`, `Tests/DrumPadCoreTests/PadMapperTests.swift`,
`Tests/DrumPadCoreTests/EndpointNoteStoreTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`,
`docs/invariants.md` (extend the PadSession section's discovery/gate guarantees with the
0–127 rule, per the file's convention).

**Acceptance criteria.** Given a fresh `PadMapper` and a fresh `EndpointNoteStore`:

1. `mapper.observe(PadEvent(note: 200, velocity: 127))` and
   `mapper.observe(PadEvent(note: -1, velocity: 127))` change nothing: `isMapped` stays
   false, `note(...)` still returns nil for them, and 16 in-range strikes afterwards
   (e.g. 1...16) still complete auto-map with the same pad assignment as if the
   out-of-range strikes never happened.
2. The store test analogous to `collectorIsUnboundedBeyondPadCount`'s neighbor cases:
   observing note 200 from endpoint A leaves `connections()` for A empty (or without
   that note), and 16 in-range strikes still make A qualify under `PortSelector.select`.
3. In a mapped `PadSession`: `session.handle(PadEvent(note: 200, velocity: 100), from:
   endpoint)` returns nil, and a subsequent in-range strike still routes with the same
   pad/gain as before the junk strike (no gate or mapping residue).
4. Boundary: notes 0 and 127 are valid strikes — observed, collected, and routable when
   mapped; note 128 and note -1 are not.
5. All existing master-volume, record-gesture, remap-persistence, and endpoint-lifecycle
   tests keep passing after the test-note replacements above (no behavior change for
   in-range events).


**Implementation note.** The collector (`NoteCollector.observe`) and routing (`MIDIFilter.isPadNote`) guards already existed on main (commit e86e302, robustness role); this run added the remaining `PadMapper.observe` 0–127 guard, doc comments on `EndpointNoteStore.observe` and `PadSession.handle` step 1, replaced the `note: 200` test values with in-range ones, added the guard/boundary tests, and extended docs/invariants.md accordingly.

### Stop triggering an endpoint once it stops striking the controller (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** A struck note keeps triggering from its endpoint forever after the
controller disconnects or changes bank. `handle` in
`Sources/DrumPadCore/PadSession.swift` gates strikes on `PortSelector.select`'
connections merged over ALL history: `EndpointNoteStore`
(Sources/DrumPadCore/DiscoveryState.swift, renamed from NoteCollector.swift 2026-12-09) never removes notes and `NoteCollector.observe` accumulates them, so after
`endpointDisappeared` the vanished endpoint's notes still fill the gate set and
a strike carrying those notes from a fresh endpoint routes (verified in code:
`handle` step 2 builds `mappedNotes` from `selected.flatMap { $0.notes }`, and
`endpointDisappeared` only drops the id from `tracker`/`registry`, not the
store). The brief: "a child mashing pads cannot break … anything" and the exact
hardware match — pads the controller no longer plays must not make sound. The
session must track which endpoints are live and gate strikes on them, without
re-arming discovery on reconnect (the merged endpoint-lifecycle guarantee: "a
transient disconnect does not lose the mapping").

**Approach.**

1. `EndpointNoteStore` (DiscoveryState.swift, renamed from NoteCollector.swift 2026-12-09): add a live-endpoint view.
   `func liveConnections() -> [MIDIConnection]` returns the stored connections
   for endpoint ids currently live (input: the live ids, in store order);
   `func setLive(ids: Set<String>)` (or an equivalent minimal API) marks which
   collector ids are live. Notes are kept per collector as today; a collector
   whose id is not live is excluded from `liveConnections()` but still
   accumulates — a reappearance re-arms without re-discovery. The existing
   `connections()` stays unchanged for `PortSelector`'s merged-fallback input
   (reconnect-keeps-mapping flows keep working).
2. `PadSession`: maintain the live set. `endpointAppeared(_:)` adds the id;
   `endpointDisappeared(id:)` removes it. `handle`'s step 2 selects from
   `store.liveConnections()` instead of `store.connections()` — events from an
   endpoint whose id was never registered stay excluded (today's unknown-endpoint
   behavior, unchanged). When the live set empties (the flip to disconnected,
   already handled with `grid.unflashAll()`), the gate empties with it; new
   strikes from any endpoint that hasn't been re-registered return nil, and
   re-registering via `endpointAppeared` restores triggering of that endpoint's
   stored notes without feeding the mapper.
3. Doc comments: `handle` step 2 states the gate is built from live endpoints'
   notes only; `endpointDisappeared`'s comment keeps its "transient disconnect
   does not lose the mapping" sentence and adds that triggering stays off until
   the endpoint reappears.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/DiscoveryState.swift` (holds `EndpointNoteStore`; renamed from NoteCollector.swift 2026-12-09),
`Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the
"PadSession (event-routing core)" section's gate bullet with the live-endpoint
rule).

**Acceptance criteria.** Given sessions built through the existing fixtures
(endpoint A and B with `MIDIEndpointInfo` ids):

1. Mapped via endpoint A (16 ascending notes each seen once), `endpointDisappeared(id: A)`
   returns true; a strike `PadEvent(note: <A's first note>, velocity: 100)`
   from an endpoint info with the same id returns nil — no outcome, no flash.
2. `endpointAppeared(_:)` for that id again (same id, same or refreshed name),
   then the same strike: it returns an outcome with `pad == 0` and the
   session's `isMapped` never dropped — the reconnect re-arms without
   re-discovery (no nil "event completes mapping" event).
3. With A and B both mapped-in-store and both live, B crossing the 16-distinct-note
   threshold after mapping still routes normally (existing `testEndpointCrossingQualificationAfterMappingJoinsGate`
   keeps passing); strikes from a never-registered endpoint id return nil when their
   note lies outside the live gate while others route (amended at implementation:
   a never-registered endpoint striking a mapped note routes today, because its own
   strike fills its collector before the gate check — that unknown-endpoint event
   path is unchanged, pinned by
   `testNeverRegisteredEndpointCannotTriggerGateOutsideNotes`).
4. The master-volume, record-gesture, and remap-persistence flows keep passing
   unchanged (no regression in `PadSessionTests.swift`).


**Implemented note (2026-12-09, feature role).** The store's live view is the plan's
"equivalent minimal API": `EndpointNoteStore` keeps a dormant-id set —
`markDisappeared(id:)` / `markLive(id:)` / `liveConnections()` — instead of a
`setLive(ids:)` bulk setter, so collectors default live and disappearances mark
dormant (collector kept, still accumulating). `PadSession.endpointAppeared` /
`endpointDisappeared` drive those marks; `handle` step 2 gates on
`store.liveConnections()`. `store.remove(id:)` stays as store API (disappearance
no longer calls it, so reappearance re-arms stored notes). One existing test encoded
the old guarantee and was rewritten to the new one:
`testMappedNoteFromDisappearedEndpointStillRoutesBeforeGridPanics` →
`testDisappearedEndpointStopsTriggeringUntilItReappears`. The collectorCount doc
changed: dormant collectors persist, so the store is bounded by distinct endpoint
ids ever observed, not by the live population.

### Validate PadSession init inputs and reject invalid ones (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** `swift test` builds every session at sample rate 48000; nothing in
`Sources/DrumPadCore/PadSession.swift` rejects bad init inputs (the file's only
range guard is master volume's `PadSessionVolumeError.outOfRange`). The sibling
validations already exist and are never reached: `VoicePool.swift` defines
`VoicePoolError.sampleRateOutOfRange(Double)` and `KitAssignment.swift` defines
`KitAssignmentError.padOutOfRange(Int)` / `.incomplete(count: Int)`, and
`RemapPersistence.decodeBindingData`'s doc comment shows this project's bar — bad
input must be "thrown … so the caller can tell 'no persisted bindings yet' from
'persisted bindings are corrupt'." An app target wiring `PadSession(sampleRate:kitAssignment:now:)`
can therefore construct a session whose sample rate or kit makes every later voice
render wrong, with no error at the point of the mistake.

**Approach.** `PadSession`'s `init` throws before building any state:

1. Sample rate: reject when not finite or outside the range `VoicePool` accepts
   (mirror the pool's own bound — check the `sampleRateOutOfRange` guard in
   `VoicePool.swift` and use the same numbers, so a rate the pool can render is
   exactly the rate init accepts).
2. Kit mapping: reject when `KitAssignment.defaultKit.mapping`-shaped input is
   invalid — pad index outside 0–15 (`KitAssignmentError.padOutOfRange`) or fewer
   than 16 entries (`KitAssignmentError.incomplete(count:)`). Reuse the existing
   error cases; no new error enum.
3. Doc comment: the init throws for a sample rate the voice pool cannot render
   or an incomplete/out-of-range kit mapping; nothing is constructed on failure.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the
"PadSession (event-routing core)" section with the init-validation guarantee).

**Acceptance criteria.** Given a session built through the existing fixtures:

1. `try PadSession(sampleRate: 0, kitAssignment: KitAssignment.defaultKit.mapping,
   now: { 0 })` throws the pool's sample-rate error; so does a NaN rate and a
   rate outside the pool's accepted range.
2. A kit mapping with a pad index of 16 throws
   `KitAssignmentError.padOutOfRange(16)`; a mapping with 15 entries throws
   `KitAssignmentError.incomplete(count: 15)`. (Construct such mappings in the
   test directly — they cannot come from `KitAssignment.defaultKit`.)
3. A session constructed with a valid rate and a complete 0–15 mapping still
   behaves exactly as before: the `makeMappedSession` flow — 16 ascending notes
   mapped, strike of note 5 returns `pad == 4` with `gain > 0.3` — passes
   unchanged.

### Expose session reset on PadSession restoring every pad to its kit default (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The brief: "Replacements live in memory only and vanish when the app restarts; nothing
the user records is ever persisted." `VoicePool.clearOverrides()` already models that reset
("restores every pad to its kit default"), but `PadSession` exposes no way to reach it: the pool
property is internal "so tests can set session overrides" ("App targets cannot see it"), and grep
on main shows no `clearOverrides` call or reset symbol in `PadSession.swift`. An app-layer caller
therefore cannot restore kit defaults on the session it owns. This plan adds the public reset
surface; it stays pure Foundation and testable with `swift test`.

**Approach.** One small addition to `Sources/DrumPadCore/PadSession.swift` only:

- `func resetOverrides()` — delegates to `pool.clearOverrides()`. Doc comment: restores every pad
  to its kit default, the session-level model of the brief's "vanish when the app restarts";
  recording state, mapping, master volume, and flash state are untouched.
- No new type, no storage: the method is a one-line delegation. `pool` stays as-is (not widened).

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the "PadSession
record integration" section with the reset guarantee, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture and the internal `pool`
(tests reach it the way `testHasOverrideAccessor` does):

1. Commit an override on pad 2 (`try session.pool.setOverride([0.5, 0.3, 0.1], forPad: 2)`);
   a strike of the pad's mapped note (note 3) returns an outcome with `voiceIsOverride == true`.
   After `session.resetOverrides()`, the next strike of note 3 returns an outcome with
   `pad == 2` and `voiceIsOverride == false` — the kit default is back.
2. `resetOverrides()` on a session that never recorded changes nothing observable: subsequent
   strikes of every mapped note still return the same `pad`/`gain`/`note`/`voiceIsOverride`
   outcome as before the call, and `session.pool.hasOverride(pad:)` is false for all pads.
3. `resetOverrides()` leaves unrelated session state intact: after a committed override on pad 2,
   a pending record gesture started with `record(pad: 3, at:)` and released with `release()` still
   returns `.cancelled`, and `session.masterVolume` keeps its current value.

### Add disconnect panic to PadSession stopping all flashes (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** The README brief's "Done looks like" is a child playing with the SMC-PAD connected;
Bluetooth drops are the product's normal failure mode. Today a disconnect leaves the grid frozen:
`PadSession.endpointDisappeared(id:)` documents that `flashingPads` is untouched, flash expiry is
solely time-driven (`GridSessionState.advance(to:)`), and the existing lifecycle test
`testDiscoveryHistorySurvivesTransientDisconnect` only covers mapping preservation — no panic
clears the grid, so pads can keep flashing after the controller is gone. This adds the pure-logic
panic surface; the UI's visual reaction stays app-layer.

**Approach.** Two small edits, independent of the in-flight entries (which do not touch
`GridSessionState.swift`):

- `Sources/DrumPadCore/GridSessionState.swift`: add `func unflashAll()` that unflashes every pad
  and drops every expiry record (`flashingPads` empty, `flashExpiry` empty; a no-op when already
  empty). Reuse `unflash(pad:)`; do not change any existing flash behavior.
- `Sources/DrumPadCore/PadSession.swift`: in `endpointDisappeared(id:)`, when the tracker flips
  the status to disconnected (the existing `changed` return covers exactly that transition), call
  `grid.unflashAll()`. The method's current doc comment sentence claiming `flashingPads` is
  untouched is updated to describe the panic. `endpointAppeared` and `advance(now:)` are
  unchanged — a reconnect does not re-flash, and the empty grid simply stays quiet until new
  strikes.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/GridSessionState.swift`,
`Sources/DrumPadCore/PadSession.swift`, `Tests/DrumPadCoreTests/GridSessionStateTests.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the "PadSession
endpoint lifecycle" section with the panic guarantee, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture and a registered second
endpoint (so the first disappearance does not disconnect):

1. With pads 0 and 3 flashing (strike notes 1 and 4), `endpointDisappeared(id:)` for the *last*
   registered endpoint returns `true` (status `.disconnected`) and immediately afterward
   `session.flashingPads` is empty and `session.isFlashing(pad:)` is false for every pad — the
   panic takes effect at the disconnect, without waiting for `advance(now:)`.
2. After that panic, `endpointAppeared(_:)` for a new endpoint returns its status change but the
   grid stays empty; the next struck mapped note flashes only its own pad.
3. In the two-endpoint setup, disappearing the *first* endpoint returns `false` and
   `session.flashingPads` still contains pads 0 and 3 — the panic fires only on the flip to
   disconnected.
4. `testDiscoveryHistorySurvivesTransientDisconnect` still passes: the mapping-reconnect guarantee
   it pins is unchanged (re-appearance still restores routing; only the flash grid is cleared).
5. `GridSessionState.unflashAll()` on a state with one flashing pad empties `allFlashing()`, and a
   subsequent `advance(to:)` with a far-future clock is a no-op (no stale expiry can re-flash or
   crash).

### Implement PadSession remap-persistence surface closing the persisted-remap loop (planned 2026-12-08 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §7: "Remap (grown-ups gesture) … Bindings persist in `UserDefaults` (config,
not user content)." Every piece exists — `PadMapper.remap(note:toPad:)` / `bindings()` /
`restore(bindings:)` / `restore(from:)`, and `RemapPersistence.encode` / `decodeBindingData` — but
nothing joins them to the session: `PadSession` builds a bare `PadMapper()` in `init` and exposes
no remap or persistence surface (grep on main: no `remap`/`bindings`/`restore`/`persist` symbol in
`PadSession.swift` or `PadSessionTests.swift`). A grown-up's remap therefore cannot reach a live
session, and a saved remap cannot be re-applied on relaunch — the exact silent vanishing
`PadMapper.remap`'s doc comment warns about. This plan adds the pure-logic glue;
`UserDefaults` storage itself stays app-layer (the caller passes and reads `Data`).

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift` only:

- `func remap(note: Int, toPad pad: Int) throws` — delegates to `mapper.remap(note:toPad:)`,
  propagating `PadMapper.RemapError` unchanged (no new error type).
- `func savedBindings() throws -> Data` — `RemapPersistence.encode(bindings: mapper.bindings())`,
  the exact bytes a grown-up gesture should write to `UserDefaults`.
- `func restoreSavedBindings(from data: Data) -> Bool` — delegates to `mapper.restore(from: data)`
  (which decodes via `RemapPersistence.decodeBindingData` and skips bad pairs without throwing);
  returns false on malformed or out-of-range data, leaving the mapper untouched.
- `init` gains an optional trailing parameter `savedBindings: Data? = nil`; when non-nil the
  mapper restores from it at init (via the same `mapper.restore(from:)` path), so a relaunch with
  saved bytes reconstructs the remapped session. Existing call sites keep compiling via the
  default.

No AVFoundation, no CoreMIDI, no SwiftUI, no `UserDefaults` import: builds and tests with
`swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (extend the existing
"PadSession" section with the guarantees below, per the file's convention).

**Acceptance criteria.** Given a mapped session (notes 1–16 auto-mapped ascending to pads 0–15 via
the existing `makeMappedSession` fixture):

1. `remap(note: 50, toPad: 3)` succeeds; the next strike of note 50 at velocity 100 returns an
   outcome with `pad == 3`.
2. `remap(note: 200, toPad: 3)` throws `PadMapper.RemapError.noteOutOfRange(200)` and
   `remap(note: 50, toPad: 16)` throws `.padOutOfRange(16)`; after both rejections,
   `savedBindings()` still decodes to the bindings from step 1 (rejections change nothing).
3. `savedBindings()` on a session that never remapped round-trips to empty: decoding the returned
   `Data` with `RemapPersistence.decodeBindingData` yields `[:]`.
4. Relaunch: `saved = try session.savedBindings()` from the remapped session; a fresh session
   built with `init(sampleRate:kitAssignment:now:savedBindings: saved)` routes a strike of note 50
   to pad 3 — the remap survived the round trip through `Data`.
5. A fresh session built with `savedBindings: Data("garbage".utf8)` behaves exactly like
   `savedBindings: nil`: auto-map works from the note stream and no strike is remapped.

### Add master-volume surface to PadSession (planned 2026-12-09 by the plan role) — done 2026-12-09 by the feature role

**Goal.** PLAN.md §10 puts "master volume" in the top bar, and §2/PLAN.md §7's velocity rule
("velocity → gain, 0.3–1.0") is the only gain control that exists today: `PadSessionOutcome.gain`
is exactly `PadMapper.gain(for: velocity)`, and there is no session-level volume or mute
(grep on main: no `volume`/`master` symbol in `Sources/DrumPadCore/` or the test tree). The
app layer (whatever target the QUESTIONS.md fork decides) has nothing to hang the grown-ups
volume control on. This adds the pure-logic session-level multiplier; the slider UI stays
app-layer.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift` only:

- `private(set) var masterVolume: Double` starting at `1.0`.
- `func setMasterVolume(_ value: Double) throws` — throws a new
  `enum PadSessionVolumeError: Error { case outOfRange(Double) }` when `value` is not within
  `0.0...1.0` (NaN is out of range by this rule); rejected values leave the current volume
  untouched. No clamping — a caller that wants clamping can clamp before calling.
- In `handle(_:from:)`, the returned `PadSessionOutcome.gain` becomes
  `trigger.gain * masterVolume`. Flashing is unaffected: a strike at volume 0 still flashes
  the pad and still returns an outcome (with `gain == 0.0`) — the app layer reads gain 0 as
  silence. `VoicePool` and `PadMapper` are untouched: per-pad `PadMapper.gain(for:)` keeps its
  existing meaning (velocity curve, floor 0.3 at velocity 0 per its current behavior), and the
  master volume is applied once, at the session outcome.

No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (new bullet under the
existing "PadSession (event-routing core)" section, per the file's convention).

**Acceptance criteria.** Given the existing `makeMappedSession` fixture (notes 1–16
auto-mapped ascending to pads 0–15):

1. A fresh session's `masterVolume == 1.0`, and a strike of a mapped note returns the same
   `gain` as the same strike on a session whose volume was never set — the default changes
   nothing observable in `handle`.
2. After `setMasterVolume(0.5)`, the next strike of the same note returns
   `gain == <unmuted gain> * 0.5` (exactly, e.g. velocity 127 at 1.0 gives 1.0, then
   0.5); the pad still flashes and `voiceIsOverride` is unchanged.
3. After `setMasterVolume(0.0)`, a strike still returns a non-nil outcome whose
   `gain == 0.0`, and the pad still appears in `flashingPads`.
4. `setMasterVolume(1.5)`, `setMasterVolume(-0.1)`, and `setMasterVolume(Double.nan)` each
   throw `PadSessionVolumeError.outOfRange(...)` and `masterVolume` keeps its previous value.
5. The master volume survives an unmapped-note event and a velocity-0 release unchanged
   (they return nil and do not touch it).

### Implement endpoint-lifecycle integration into the PadSession spine (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Join the pure-logic endpoint lifecycle types — `ConnectionTracker` (status for the
connection status dot, PLAN.md §7), `EndpointRegistry`, `NoteCollector`/`EndpointNoteStore`, and
`RecordingSession.padUp` — to the PadSession spine, so one event surface drives connection
status, mapping, triggering, and the record gesture's release leg. Today the spine owns only the
private `EndpointNoteStore`; `ConnectionTracker`, `EndpointRegistry`, and `RecordingSession.padUp`
have no caller in Sources outside their own tests (grep verified), and no Planned or Done entry covers it.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift`:

- Owned surface (private): `ConnectionTracker`, `EndpointRegistry`, `RecordingSession`.
- `func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool` — feeds
  `tracker.endpointAppeared(info)` and `registry.endpointAppeared(info)`; returns the tracker's
  changed flag.
- `func endpointDisappeared(id: String) -> Bool` — feeds `tracker.endpointDisappeared(id:)` and
  `registry.endpointDisappeared(id:)`; returns the tracker's changed flag. Endpoints seen by the
  internal note store are kept: discovery history survives a transient disconnect (`NoteCollector`
  has no removal path), and `flashingPads` is untouched
  (flash expiry is time-driven, not endpoint-driven).
- `func release() -> RecordAction?` — delegates to
  `RecordingSession.padUp()` (which tracks the candidate pad internally, so no pad argument),
  closing the release leg of the in-flight record-gesture integration
  entry. No change to `handle`.
- `var connectionStatus: ConnectionStatus` — `tracker.status`, for the status dot.
- No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md` (a new "PadSession endpoint
lifecycle" section pinning the guarantees below to tests, per the file's convention).

**Acceptance criteria.** Given a mapped PadSession (fed through a full discovery first):

1. A fresh PadSession reports `connectionStatus == .disconnected`; after
   `endpointAppeared(infoA)` it reports `.connected`, and the call returns `true` (status
   changed).
2. `endpointAppeared(infoB)` returns `false` (status did not change); `endpointDisappeared(id:
   infoA.id)` returns `false` (one endpoint still registered); `endpointDisappeared(id: infoB.id)`
   returns `true` and `connectionStatus` is `.disconnected` again.
3. After disconnecting then re-appearing (`endpointAppeared(infoB)` again), strikes of the
   previously discovered notes still return outcomes — discovery history survived the transient
   disconnect — and the outcome's pad/gain/`voiceIsOverride` match a strike of the same note on a
   session that never disconnected.
4. `endpointDisappeared(id:)` with an unknown id returns `false`, changes nothing, and a following
   strike still returns its normal outcome.
5. With a recording armed or running (via the record-gesture entry's `record(pad:at:)` /
   `recordTick(now:)`), `release()` returns `RecordingSession`'s action —
   `.cancelled` for a pending candidate, `.stopped(pad:, reason: .manual)` mid-recording — and
   `isRecording` becomes false.

### Implement per-endpoint note-collector core for auto-map discovery (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic collector that turns a stream of raw MIDI events per endpoint into
`MIDIConnection` values the existing discovery machinery can consume (PLAN.md §7 auto-map:
"collect the first 16 distinct pad note numbers from the device's note stream"; multi-port
"prefer the port that emits pad notes, else merge all"). `EndpointRegistry`, `PortSelector`, and
`MIDIFilter` already exist (`Sources/DrumPadCore/MIDIService.swift`) but nothing accumulates
observed notes per endpoint or feeds them to `PortSelector` — grep confirms no
`NoteCollector`/`EndpointNoteStore` symbol exists in Sources, Tests, PLANS.md, or PLANS-DONE.md.
No CoreMIDI import: builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/NoteCollector.swift`:
  - `final class NoteCollector` — observes events from one endpoint, keeping a deduplicated,
    ascending note set (exactly the `notes` field shape of `MIDIConnection`).
    - `init(endpoint: MIDIEndpointInfo)`.
    - `func observe(_ event: PadEvent)` — releases (velocity 0) are ignored; otherwise the note
      is added if not already present. Unbounded: the collector records every distinct struck
      note it sees — no 16-cap here (qualification at 16 notes is `PortSelector`'s rule, not the
      collector's).
    - `func connection() -> MIDIConnection` — a snapshot: the endpoint and its current notes.
  - `final class EndpointNoteStore` — one collector per endpoint id, in first-seen order.
    - `func observe(_ event: PadEvent, from info: MIDIEndpointInfo)` — lazily creates the
      collector for `info.id` on its first event and records the event; a reappearing id updates
      that collector's endpoint info in place, keeping its position.
    - `func connections() -> [MIDIConnection]` — snapshots in first-seen endpoint order.
- Add `Tests/DrumPadCoreTests/NoteCollectorTests.swift`.

**Files touched.** `Sources/DrumPadCore/NoteCollector.swift` (new),
`Tests/DrumPadCoreTests/NoteCollectorTests.swift` (new).

**Approach notes.** The store's output is `PortSelector.select(from:)`'s exact input type
(`[MIDIConnection]`), so the later app milestone wires `store.connections()` straight into
`PortSelector` and `PadMapper.observe` with no glue. `EndpointRegistry` (identity bookkeeping)
and the note store (event bookkeeping) stay separate; neither existing file is modified here.

**Acceptance criteria.**
- `NoteCollector(endpoint: info)` observing `PadEvent(note: 30, velocity: 100)` then
  `PadEvent(note: 12, velocity: 100)` gives `connection().notes == [12, 30]` (ascending, not
  arrival order).
- Observing the same note twice (any velocities) keeps one entry; observing a velocity-0 event
  changes nothing — `connection()` reflects only struck notes.
- `EndpointNoteStore`: events from endpoint A then B give
  `connections().map(\.endpoint.id) == ["A", "B"]` (first-seen order), each connection carrying
  only its own endpoint's notes.
- An event from A after B was added updates A's collector in place: A stays first, its endpoint
  info reflects the latest snapshot passed for that id, and B's notes are untouched.
- End-to-end with the existing machinery: a store fed 16 distinct notes from endpoint A and 3
  from endpoint B returns, through `PortSelector.select(from: store.connections())`, only A's
  connection; fed 5 and 7 distinct notes, both connections come back (merged fallback).

### Implement VoicePool pure-logic voice pool and session overrides (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic core of M1 (PLAN.md §6 audio graph, §11): a 16-pad voice pool that
resolves a `PadEvent` to "play pad N's sound at gain G", with session-only per-pad sound
overrides (PLAN.md §6 "session sample model", R5). No AVFoundation import — the pool works on
`[Float]` buffers from `SynthKit.render`, so it builds and tests with `swift test` on any
machine. The later AVFoundation `AudioEngine` milestone will feed real `AVAudioPlayerNode`s
from this logic; nothing here touches hardware.

**Approach.**
- Add `Sources/DrumPadCore/VoicePool.swift`:
  - `struct PadVoice` — one pad's current sound: the pad index and the mono `[Float]` buffer to
    play. Value type.
  - `final class VoicePool` — initialized with a sample rate and a kit assignment
    `[Int: KitSound]` (pad index → kit sound, 0–15). Preloads all 16 voices at init by calling
    `SynthKit.render(_:sampleRate:)` once per assigned sound (PLAN.md §6 "preloaded at launch").
    - `func voice(forPad index: Int) -> PadVoice?` — the pad's current voice: its session
      override if one is set, else the kit default. `nil` for an index outside 0–15 or a pad
      with no kit assignment.
    - `func setOverride(_ buffer: [Float], forPad index: Int) throws` — replaces the pad's sound
      for the session (PLAN.md §8: mono, peak-normalized to 1.0, capped at 8 s at the pool's
      sample rate). Throws `VoicePoolError` for an out-of-range pad, an empty buffer, or a
      buffer longer than the cap. The override is memory-only: a fresh `VoicePool` never sees it.
    - `func clearOverrides()` — restores every pad to its kit default (models relaunch).
    - `enum VoicePoolError: Error` — `padOutOfRange(Int)`, `emptyBuffer`, `bufferTooLong(samples: Int, cap: Int)`.
  - `struct Trigger` — the pool's output decision: `pad: Int` and `gain: Double`.
  - `func trigger(_ event: PadEvent, using mapper: PadMapper) -> Trigger?` — resolves an event:
    `nil` when the mapper returns no pad (unmapped note or velocity-0 release); otherwise
    `Trigger(pad: <pad>, gain: mapper.gain(for: event.velocity))`. The pool itself is not
    consulted for the gain — `PadMapper.gain(for:)` is the single velocity→gain mapping
    (PLAN.md §7).
- Add `Tests/DrumPadCoreTests/VoicePoolTests.swift`.

**Files touched.** `Sources/DrumPadCore/VoicePool.swift` (new),
`Tests/DrumPadCoreTests/VoicePoolTests.swift` (new).

**Acceptance criteria.**
- A `VoicePool` built at 48000 Hz with every pad assigned a distinct `KitSound` has, for each
  pad 0–15, a `voice(forPad:)` whose buffer equals `SynthKit.render(thatSound, sampleRate:
  48000.0)` element-for-element (preload verified without re-rendering by the caller).
- `voice(forPad:)` returns `nil` for indices −1 and 16, and for a pad the kit assignment does
  not cover.
- After `setOverride(buffer, forPad: 3)`, `voice(forPad: 3)` returns exactly that buffer while
  every other pad still returns its kit default; after `clearOverrides()`, pad 3 returns its kit
  default again.
- `setOverride` throws `padOutOfRange` for pad 16, `emptyBuffer` for `[]`, and
  `bufferTooLong` for a buffer of 8 s + 1 samples at the pool's sample rate; a buffer of exactly
  8 s is accepted.
- A successful `setOverride` peak-normalizes: the override's maximum absolute sample is 1.0
  (or within 1e-6), and no sample exceeds 1.0 in absolute value.
- `trigger(PadEvent(note: 7, velocity: 127), using: mapper)` with a mapper auto-mapped from
  notes 1–16 returns `Trigger(pad: 6, gain: 1.0)`; velocity 64 returns a gain in (0.3, 1.0);
  velocity 0 or an unmapped note returns `nil`.
- Overrides are session-only: a second `VoicePool` over the same kit assignment never observes
  the first pool's override.

### Implement PadSession record-gesture integration (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Close the M4 pure-logic loop: a long-press record gesture on a pad, the captured
buffer committed as that pad's session override, and subsequent strikes of that pad playing the
override — with `PadSessionOutcome.voiceIsOverride` flipping to true. Today `RecordingSession`
exists and `VoicePool.setOverride` exists, but no entry joins the record gesture to the
PadSession spine: nothing outside `RecordingSession` mentions it.

**Approach.** Extend `Sources/DrumPadCore/PadSession.swift`:

- New surface: an owned `RecordingSession` (private), `func record(pad index: Int, at time:
  Double) -> RecordAction?` delegating to `RecordingSession.padDown(pad:at:)`,
  `func recordTick(now: Double) -> RecordAction?` delegating to `RecordingSession.tick(now:)`,
  and `func commitRecording(_ buffer: [Float], forPad pad: Int) throws` delegating to
  `RecordingSession.commit(_:forPad:to:)` with the session's own pool. Expose
  `var isRecording: Bool` (`state == .recording`) for UI gating.
- In `handle(_:from:)`: when the outcome pad is the currently recording pad
  (`RecordingSession.state == .recording(pad:)`), suppress the flash for that event (return
  nil) so the record gesture does not double as a trigger flash; once committed, `pool.hasOverride`
  already makes `voiceIsOverride` true with no further change.
- No AVFoundation, no CoreMIDI, no SwiftUI: builds and tests with `swift test`.

**Files touched.** `Sources/DrumPadCore/PadSession.swift`,
`Tests/DrumPadCoreTests/PadSessionTests.swift`, `docs/invariants.md`
(a new "PadSession record integration" section pinning the guarantees below to tests, per the
file's convention).

**Acceptance criteria.** Given a mapped PadSession:

1. `record(pad: 3, at: 0)` returns `.pendingLongPress(pad: 3)`; `recordTick(now: 0.7)` returns
   `.recordingStarted(pad: 3)`; `isRecording` is true and strikes of pad 3 in between return nil
   from `handle`.
2. After `commitRecording(buffer, forPad: 3)` with a valid buffer, `isRecording` is false, and
   the next strike of pad 3 returns an outcome with `voiceIsOverride == true`; a strike of
   another pad still reports `voiceIsOverride == false`.
3. `recordTick(now:)` past `RecordingSession.autoCapSeconds` returns `.stopped(pad:, reason:
   .autoCap)`, `isRecording` becomes false, and a following strike plays the kit voice
   (`voiceIsOverride == false`).
4. `commitRecording` with a buffer `VoicePool.setOverride` rejects (empty or non-finite
   samples) throws, leaves `isRecording` false, and the pad still plays its kit voice
   (`voiceIsOverride == false`).

### Implement PadSession event-routing core joining discovery, mapping, pool, and flash (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Every core subsystem exists (`EndpointNoteStore`, `PortSelector`, `PadMapper`,
`VoicePool`, `GridSessionState`) but nothing wires them: no code path turns a stream of raw
`PadEvent`s into "flash on-screen pad N", the product's one behavior (README brief: "A child
strikes the hardware pads; sounds play; the matching on-screen pad flashes"). This plan adds
that pure-logic routing glue — no AVFoundation, no CoreMIDI, no SwiftUI, builds and tests with
`swift test`. The later App/UI milestone adopts it as its event spine.

**Approach.**
- Add `Sources/DrumPadCore/PadSession.swift`:
  - `final class PadSession` — owns the routing cast and an injected clock:
    - `init(sampleRate: Double, kitAssignment: [Int: KitSound], now: () -> Double)` — builds
      the internal `EndpointNoteStore`, `PadMapper`, `VoicePool` (the pool's init errors
      propagate) and `GridSessionState`. No default `now`: tests pass a controllable closure.
    - `func handle(_ event: PadEvent, from endpoint: MIDIEndpointInfo) -> PadSessionOutcome?`
      — one raw hardware event in, `nil` when nothing happens, else:
      1. `EndpointNoteStore.observe(event, from: endpoint)`; then re-run selection and
         auto-map: `PortSelector.select(from: store.connections())`, feeding every selected
         connection's notes (velocity 100) to `PadMapper.observe` until `isMapped`.
      2. Once mapped, `MIDIFilter.isPadNote(event, mappedNotes:)` over the selected
         connections' notes: if the event is not a pad note, return `nil`.
      3. `VoicePool.trigger(event, using: mapper)`; `nil` (unmapped or release) returns
         `nil` with no flash.
      4. Otherwise flash the trigger's pad via
         `GridSessionState.flash(pad: index, at: now())` (the time-injected overload in
         `## Done`) and return `PadSessionOutcome` — a struct carrying `pad: Int`, `gain: Double` (the
         trigger's gain), `note: Int`, and `voiceIsOverride: Bool` (true when the pad has a
         session override, so the UI can distinguish kit-default vs recorded playback). If
         `VoicePool` has no override query yet, add a pure accessor `func hasOverride(pad
         index: Int) -> Bool` in `Sources/DrumPadCore/VoicePool.swift` (returns
         `overrides[index] != nil`, false outside 0–15) and use it; a test pins it.
    - `var isMapped: Bool` — passthrough of the mapper's state, for UI gating.
    - `func advance(now: Double)` — calls `grid.advance(to: now)` so flashes expire (that
      method also lives in `## Done`).
- Add `Tests/DrumPadCoreTests/PadSessionTests.swift` using the real `KitAssignment.defaultKit`
  for the pool and a controllable `now` closure.

**Files touched.** `Sources/DrumPadCore/PadSession.swift` (new),
`Sources/DrumPadCore/VoicePool.swift` (one accessor),
`Sources/DrumPadCore/PadGrid.swift` (time-injected flash/advance for PadSession dependency),
`Tests/DrumPadCoreTests/PadSessionTests.swift` (new),
`Tests/DrumPadCoreTests/PadGridTests.swift` (expiry tests),
`Tests/DrumPadCoreTests/VoicePoolTests.swift` (accessor test).

**Approach notes.** Re-selecting ports and re-feeding the mapper on every event is what makes
the 16-note discovery work regardless of arrival order (the store records everything; the
selector re-decides) — the cost is trivial at pad-note rates. Mapping only starts after
selection because premature feeding would lock the mapper onto partial note sets. The session
routes; it does not record (that stays `RecordingSession`'s lane) and does not persist
(no `UserDefaults` here). The plan referenced GridSessionState flash/advance as "in ## Done"
but that entry had been moved back to ## Planned; implemented as part of this entry since the
acceptance criteria require it.

**Acceptance criteria.**
- Zero-config flow: feed 16 distinct struck notes (notes 1–16, one event each) from one
  endpoint, interleaved if desired (e.g. note 16 first): after the 16th event
  `session.isMapped` is true, and the next event with note 5 velocity 100 returns an outcome
  with `pad == 4` (note 5 is fifth ascending), `gain` in (0.3, 1.0), `note == 5`, and the
  pad flashing at the injected time.
- Releases and unmapped notes return `nil` and flash nothing: note 5 velocity 0 after
  mapping → `nil`, flashing set unchanged; note 99 velocity 100 → `nil`.
- Multi-port: 16 distinct notes from endpoint A and 3 from B — events from B never trigger;
  A's events route normally. With 5 and 7 distinct notes across A and B (merged fallback),
  struck notes from both endpoints route to pads in ascending merged-note order.
- Flash expiry: flash via a trigger at `now = 1.0`, then `advance(now: 1.1)` leaves the pad
  flashing and `advance(now: 1.2)` clears it (default 0.2 s expiry, inclusive).
- `VoicePool` construction failure propagates: `init(sampleRate: .nan, …)` throws
  `VoicePoolError.sampleRateOutOfRange`.
- `VoicePool.hasOverride(pad:)`: false for a fresh pad, true after `setOverride` on that pad,
  false for indices −1 and 16; it stays true after a trigger on that pad until
  `clearOverrides()`, which makes it false again.

### Implement time-injected auto-unflash expiry for GridSessionState (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** A struck pad's on-screen flash should clear itself after a short beat so the grid
visibly returns to rest (PLAN.md §10: "On-screen pad flashes when the corresponding physical pad
is struck — the grid doubles as feedback"; the same section's press-feedback polish). Today
`GridSessionState.flash(pad:)` (Sources/DrumPadCore/PadGrid.swift) only clears via an explicit
`unflash(pad:)` call; nothing expires a flash on its own, so any SwiftUI milestone would have to
invent per-pad timers. Pure logic with the caller supplying time — no SwiftUI, no Combine,
builds and tests with `swift test`.

**Approach.**
- Extend `GridSessionState` in `Sources/DrumPadCore/PadGrid.swift` only (no new file):
  - `static let defaultFlashDurationSeconds: Double = 0.2` — the flash beat; a named constant so
    the UI milestone adopts it instead of inventing a second value.
  - `func flash(pad index: Int, at time: Double = 0)` — overload; records `time +
    GridSessionState.defaultFlashDurationSeconds` as that pad's expiry. Flashing an already-
    flashing pad restarts its timer with the new time. The existing parameterless
    `flash(pad:)` and `unflash(pad:)` keep working unchanged.
  - `func expiredPads(now: Double) -> [Int]` — pad indices whose expiry is `<= now`, ascending,
    **without** mutating state (a pure query the caller can poll).
  - `func advance(to now: Double)` — applies the expiry: unflashes every pad whose expiry is
    `<= now` (same set `expiredPads` returns) and drops their expiry records. Calling it when
    nothing has expired is a no-op.
- Add expiry tests to `Tests/DrumPadCoreTests/PadGridTests.swift` (existing file, existing suite).

**Files touched.** `Sources/DrumPadCore/PadGrid.swift`,
`Tests/DrumPadCoreTests/PadGridTests.swift`.

**Approach notes.** Time is injected the same way as `RecordingSession`'s `padDown(at:)` /
`tick(now:)` and `VoicePool`'s rate parameters — no clock or timer in the core. The two-step
query (`expiredPads`) plus apply (`advance(to:)`) shape lets a SwiftUI view diff before mutating;
an `advance`-only design would also pass the criteria. Existing `isFlashing` / `allFlashing`
semantics are unchanged: a flashed pad is flashing until an explicit `unflash` or an expired
`advance`.

**Acceptance criteria.**
- `flash(pad: 3, at: 1.0)` then `isFlashing(pad: 3)` is true; `advance(to: 1.1)` leaves it
  flashing and `allFlashing()` returns `[3]`; `advance(to: 1.2)` clears it — `isFlashing(pad: 3)`
  false, `allFlashing()` `[]`. (Default 0.2 s: expiry exactly at 1.2 is inclusive.)
- `flash(pad: 3, at: 1.0)` then `flash(pad: 3, at: 2.0)` restarts the timer: `advance(to: 1.5)`
  still leaves pad 3 flashing; `advance(to: 2.2)` clears it.
- Flashing pads 2 and 7 at different times (`at: 1.0` and `at: 5.0`): `expiredPads(now: 1.2)`
  returns `[2]` without mutating state (a following `advance(to: 1.2)` then clears pad 2 but pad 7
  stays flashing); `expiredPads(now: 5.2)` returns `[2, 7]` ascending regardless of flash order.
- Parameterless `flash(pad:)` (default `at: 0`) still flashes, and `unflash(pad:)` still clears
  immediately — including clearing a pad whose expiry is in the future, so a later `advance`
  leaves it unflashed.
- `advance(to:)` past multiple expiries at once clears every expired pad and leaves non-expired
  pads untouched.

### Implement PadMapper restore path for persisted remap bindings (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role


**Goal.** PLAN.md §7: "Remap (grown-ups gesture) … Bindings persist in `UserDefaults`". The
encode/decode half exists (`RemapPersistence` in `Sources/DrumPadCore/PadGrid.swift`), and
`PadMapper.remap(note:toPad:)` can bind a note — but nothing re-applies persisted bindings to a
fresh `PadMapper`, so a saved remap silently vanishes on relaunch, the exact failure the
`PadMapper.remap` doc comment warns about. This plan adds the pure-logic restore path; no
UserDefaults import — the caller passes `Data` or a decoded dictionary, so it builds and tests
with `swift test`.

**Approach.**
- Add to `Sources/DrumPadCore/PadMapper.swift`:
  - `func bindings() -> [Int: Int]` — a snapshot of the manual bindings (`noteForPad` filtered
    to `manuallyRemappedNotes`), i.e. exactly the dictionary shape `RemapPersistence.encode`
    takes and the one a grown-up's remaps should survive relaunch by.
  - `func restore(bindings: [Int: Int])` — re-applies each `(note, pad)` via the same path as
    `remap(note:toPad:)` (displacement semantics included), skipping pairs whose note is outside
    0–127 or pad outside 0–15 rather than throwing: persisted data can be garbage or from older
    hardware, and restore must degrade to "skip the bad pair, keep the rest", never abort.
  - `func restore(from data: Data) -> Bool` — decodes with `RemapPersistence.decodeBindingData`
    and, on success, calls `restore(bindings:)`; returns false (leaving the mapper untouched) on
    decode/validation failure, so the caller can distinguish "restored" from "corrupt storage"
    without catching.
- Add tests to `Tests/DrumPadCoreTests/PadMapperTests.swift`.

**Files touched.** `Sources/DrumPadCore/PadMapper.swift`,
`Tests/DrumPadCoreTests/PadMapperTests.swift`.

**Approach notes.** `bindings()` filters `noteForPad` by `manuallyRemappedNotes` so auto-mapped
bindings (which re-derive from the note stream every launch) are not persisted as overrides.
`restore` delegates to `remap`'s displacement path so a persisted binding onto an auto-mapped pad
displaces that note exactly as a live remap would; the two paths must not diverge.

**Acceptance criteria.**
- Remap note 5 → pad 3 on a fresh mapper, then `bindings()` returns `[5: 3]`; auto-mapped
  bindings never appear in `bindings()` output (observe 16 distinct notes, remap none: `
  `bindings()` is empty; observe 16, remap note 5 → pad 3: `bindings() == [5: 3]`).
- `restore(bindings: [5: 3])` on a fresh mapper: `note(PadEvent(note: 5, velocity: 100)) == 3`,
  and the note that previously held pad 3 (if any) is unmapped — same displacement as live
  `remap`.
- Round trip: `restore(bindings: mapper.bindings())` on a second fresh mapper reproduces the
  first mapper's `note(_:)` answers for every manually bound note.
- `restore(from: data)` where `data = try RemapPersistence.encode(bindings: [5: 3, 12: 8])`
  returns true and pads 3 and 8 answer notes 5 and 12; `restore(from: Data("garbage".utf8))`
  returns false and the mapper's bindings are unchanged (still empty).
- `restore(bindings: [200: 3])` and `restore(bindings: [5: 16])` skip the bad pair without
  throwing; a mixed `restore(bindings: [5: 3, 200: 3])` applies `[5: 3]` and drops the rest.

### Implement RecordingSession pure-logic record-gesture state machine (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic core of M4 (PLAN.md §8 "Recording"): a state machine that turns pad
press/release events into the record lifecycle — long-press (~0.6 s) arms recording (red pulse),
long-press again or the 8 s auto-cap stops it — and commits the captured buffer as a session
override. No AVFoundation: the captured samples arrive as a `[Float]` buffer and the commit
delegates to the existing `VoicePool.setOverride` (`Sources/DrumPadCore/VoicePool.swift`), which
already enforces pad range, empty-buffer and 8 s-cap validation and peak normalization. Grep
confirms no `RecordingSession`/`longPress`/`armed` symbol exists in Sources, Tests, PLANS.md,
PLANS-DONE.md, or BUGS.md, and no planned or done entry covers the gesture state machine
(PLANS-DONE.md mentions M4 only in passing). So it builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/RecordingSession.swift`:
  - `enum RecordState: Equatable` — `idle`, `recording(pad: Int)`. (§8's "recording arms (red
    pulse)" is the recording state itself; the UI renders it as the red pulse.)
  - `final class RecordingSession` — pure time-in logic: the caller supplies elapsed seconds,
    the class owns no timers.
    - `private(set) var state: RecordState` — starts `.idle`.
    - `func padDown(pad: Int, at time: Double) -> RecordAction?` — a press during `idle` starts a
      candidate long-press (remembering the pad and the press time) and returns
      `.pendingLongPress(pad:)`; a press during `recording` stops it (the "long-press again" stop
      gesture of §8 — any press stops, which is the child-proof reading of "no mode toggle to
      forget") and returns `.stopped(pad:, reason: .manual)`. One recording at a time: a press on
      any pad while recording stops the current one rather than starting a new candidate.
    - `func padUp(at time: Double) -> RecordAction?` — a release before the 0.6 s
      long-press threshold cancels the candidate and returns `.cancelled` (a short tap must never
      start recording — the child-proofing of §8); with no candidate, no-op (`nil`).
    - `func tick(now: Double) -> RecordAction?` — called with the current elapsed time; returns
      `.recordingStarted(pad:)` once the candidate long-press has been held for `longPressThreshold`
      (0.6 s from the press time) and state becomes `.recording(pad)`; once recording, returns
      `.stopped(pad:, reason: .autoCap)` and state returns to `.idle` when the recording reaches
      `autoCapSeconds` (8 s) past its start; otherwise `nil`.
    - `func commit(_ buffer: [Float], forPad pad: Int, to pool: VoicePool) throws` — ends the
      current recording (state back to `.idle`) and calls `pool.setOverride(buffer, forPad: pad)`,
      propagating its `VoicePoolError` (pad range, empty buffer, 8 s cap). The recording ends even
      when the commit throws.
    - `enum RecordAction: Equatable` — `pendingLongPress(pad: Int)`, `recordingStarted(pad: Int)`,
      `cancelled`, `stopped(pad: Int, reason: StopReason)`; `enum StopReason: Equatable` —
      `manual`, `autoCap`.
  - Constants `longPressThreshold: Double = 0.6` and `autoCapSeconds: Double = 8.0` as static
    lets on `RecordingSession`, matching PLAN.md §8.
- Add `Tests/DrumPadCoreTests/RecordingSessionTests.swift`.

**Files touched.** `Sources/DrumPadCore/RecordingSession.swift` (new),
`Tests/DrumPadCoreTests/RecordingSessionTests.swift` (new).

**Approach notes.** The session holds no `VoicePool` of its own — `commit` receives the pool as a
parameter so validation and normalization stay in `VoicePool.setOverride` (one home for the 8 s
contract). Timing is injected via `at:`/`now:` arguments so tests are deterministic with no
sleeps. The later AVFoundation milestone drives these same transitions from `UILongPressGesture`
and an `AVAudioEngine` input tap; nothing here touches UI or hardware.

**Acceptance criteria.**
- A fresh `RecordingSession` has `state == .idle`.
- `padDown(pad: 3, at: 0)` returns `.pendingLongPress(pad: 3)`; `padUp(at: 0.3)` returns
  `.cancelled` and `state` stays `.idle` (a short tap never starts recording); `padUp` with no
  candidate returns `nil`.
- `padDown(pad: 3, at: 0)` then `tick(now: 0.59)` returns `nil` and `state` stays `.idle`;
  `tick(now: 0.6)` returns `.recordingStarted(pad: 3)` and `state` becomes `.recording(pad: 3)`;
  further ticks before the cap return `nil`.
- Recording started at 0: `tick(now: 7.9)` returns `nil`; `tick(now: 8.0)` returns
  `.stopped(pad: 3, reason: .autoCap)` and `state` returns to `.idle`.
- While `recording(pad: 3)`, `padDown(pad: 7, at: t)` returns `.stopped(pad: 3, reason: .manual)`
  and `state` returns to `.idle` (a press on any pad stops the current recording; it does not
  start a new candidate).
- `padDown(pad: 5, at: 0)` then `tick(now: 0.6)` records pad 5 (a candidate on a different pad
  after a cancelled candidate starts cleanly).
- `commit(buffer, forPad: 3, to: pool)` while recording pad 3, on a pool whose pad 3 has a kit
  default: `state` is `.idle` afterward and `pool.voice(forPad: 3)` returns the normalized
  buffer; `commit([], forPad: 3, to: pool)` throws `VoicePoolError.emptyBuffer` and still leaves
  `state` `.idle` (the recording ends even when the commit throws).

### Implement MIDI connection-status tracker as pure logic (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic core of the connection status dot (PLAN.md §7 "Connection UI: status
dot (connected/disconnected)"): a tracker that turns endpoint appear/disappear events into a
connected/disconnected status and reports when the status changes. `EndpointRegistry` already
tracks endpoints (`Sources/DrumPadCore/MIDIService.swift`) but nothing derives a connection
status from it — grep confirms no `ConnectionState`/`isConnected`/`ConnectionStatus` symbol
exists in Sources, Tests, PLANS.md, or PLANS-DONE.md. No CoreMIDI import: the tracker works on
the existing `MIDIEndpointInfo` value type, so it builds and tests with `swift test`.

**Approach.**
- Add `Sources/DrumPadCore/MIDIConnectionState.swift`:
  - `enum ConnectionStatus: Equatable` — `disconnected`, `connected`.
  - `final class ConnectionTracker` — owns an `EndpointRegistry` internally.
    - `var status: ConnectionStatus` — `connected` when at least one endpoint is registered,
      `disconnected` when none are.
    - `func endpointAppeared(_ info: MIDIEndpointInfo) -> Bool` — registers the endpoint and
      returns whether `status` changed as a result (true only on the first endpoint, i.e.
      disconnected → connected).
    - `func endpointDisappeared(id: String) -> Bool` — removes the endpoint and returns whether
      `status` changed (true only when the last endpoint leaves, i.e. connected → disconnected;
      false when other endpoints remain or the id was unknown).
- Add `Tests/DrumPadCoreTests/MIDIConnectionStateTests.swift`.

**Files touched.** `Sources/DrumPadCore/MIDIConnectionState.swift` (new),
`Tests/DrumPadCoreTests/MIDIConnectionStateTests.swift` (new).

**Approach notes.** The tracker delegates endpoint bookkeeping to `EndpointRegistry` (first-seen
order, in-place updates) rather than duplicating it; only the status derivation is new. The
later SwiftUI milestone renders `status` as the dot; nothing here touches UI or CoreMIDI.

**Acceptance criteria.**
- A fresh `ConnectionTracker` has `status == .disconnected`.
- `endpointAppeared(infoA)` returns `true` and `status` becomes `.connected`; a second
  `endpointAppeared(infoB)` returns `false` and status stays `.connected`.
- `endpointDisappeared(id: infoA.id)` returns `false` while infoB is still registered and status
  stays `.connected`; `endpointDisappeared(id: infoB.id)` then returns `true` and status becomes
  `.disconnected`.
- `endpointDisappeared(id: "unknown")` returns `false` and leaves status unchanged, both when
  connected and when disconnected.
- After disconnect, `endpointAppeared(infoA)` again returns `true` and status returns to
  `.connected` (reconnect works).

### Implement KitAssignment default kit layout and validation (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** The pure-logic model of the app's kit layout (PLAN.md §6: the audio graph is keyed by
"a kit assignment `[Int: KitSound]` (pad index → kit sound, 0–15)"): a value type that owns the
pad→sound mapping, provides the default 16-sound layout from PLAN.md §9, and validates any
assignment before it is used. Today no module produces or checks a kit assignment — `KitSound`
exists (`SynthKit.swift`) but nothing maps pads to sounds. This is the input contract the waiting
VoicePool plan consumes, so it merges independently and in either order.

**Approach.**
- Add `Sources/DrumPadCore/KitAssignment.swift`:
  - `struct KitAssignment` — stores a `[Int: KitSound]` mapping. Value type.
    - `static var defaultKit` — the PLAN.md §9 default: pads 0–15 in reading order get
      `KitSound.allCases` in declaration order (kick, snare, closedHat, openHat, clap, tomLow,
      tomHigh, rim, xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip),
      so pad 0 = kick … pad 15 = animalBlip.
    - `init?(_ mapping: [Int: KitSound])` — nil when the mapping is invalid: any key outside
      0–15, or fewer than 16 entries (a pad with no sound cannot play).
    - `let mapping: [Int: KitSound]` — the stored pad→sound dictionary, readable by callers.
    - `func sound(forPad index: Int) -> KitSound?` — the pad's sound; nil for an index outside
      0–15 (defensive; a valid assignment covers all 16).
    - `func remapped(_ mapping: [Int: KitSound]) -> KitAssignment?` — returns a new assignment
      with the given entries applied on top of this one (models a future kit selector / v1.5 CC0
      pack); nil when the result would be invalid. The receiver is untouched.
  - `enum KitAssignmentError: Error` — `padOutOfRange(Int)`, `incomplete(count: Int)` — used by a
    throwing initializer `init(validating:)` that throws instead of returning nil, so callers can
    report which rule failed.
- Add `Tests/DrumPadCoreTests/KitAssignmentTests.swift`.

**Files touched.** `Sources/DrumPadCore/KitAssignment.swift` (new),
`Tests/DrumPadCoreTests/KitAssignmentTests.swift` (new).

**Acceptance criteria.**
- `KitAssignment.defaultKit.sound(forPad: 0)` is `.kick` and `sound(forPad: 15)` is
  `.animalBlip`; for every pad 0–15 the sound equals `KitSound.allCases[pad]`.
- `KitAssignment(mapping)` round trip: an assignment built from a valid `[Int: KitSound]` with
  exactly keys 0–15 returns that sound for every pad via `sound(forPad:)`.
- The nil initializer rejects a mapping missing any pad (15 entries), a mapping with a key of −1
  or 16, and an empty mapping; it accepts a full valid mapping.
- `init(validating:)` throws `incomplete(count: 15)` for a 15-entry mapping and `padOutOfRange(16)`
  for a mapping containing key 16 (checked even when the mapping also has 16 entries).
- `remapped([3: .laser])` on `defaultKit` returns an assignment whose pad 3 is `.laser` and every
  other pad is unchanged; `remapped([16: .laser])` returns nil; the original assignment still has
  `.openHat` at pad 3 afterwards.
- `sound(forPad:)` returns nil for −1 and 16 on a valid assignment.

### Implement PadGrid pure-logic layout and session state (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Decide and unit-test the grid's pure decision logic (PLAN.md §10: 4×4 grid in the
hardware's reading order, per-pad flash feedback; PLAN.md §7: remap bindings persisted in
`UserDefaults`) as pure, testable code in the existing `DrumPadCore` package — no SwiftUI, no
UIKit, no UserDefaults import — so it builds and tests with `swift test` on any machine. The
later SwiftUI milestone renders this state; the layout math, ordering, and persistence encoding
are decided and tested here.

**Approach.**
- Add `Sources/DrumPadCore/PadGrid.swift`:
  - `struct PadSlot { let index: Int; let row: Int; let column: Int }` — grid position of pad
    index 0–15 in reading order (top-left = index 0).
  - `enum PadLayout` — pure geometry/ordering:
    - `static let rows = 4`, `static let columns = 4`.
    - `static func slot(forPad index: Int) throws -> PadSlot` — reading-order mapping:
      row = index / 4, column = index % 4; throws for index outside 0–15.
    - `static func padIndex(row: Int, column: Int) -> Int?` — inverse of `slot(forPad:)`;
      returns nil for row or column outside 0–3.
    - `static func readingOrder() -> [Int]` — `[0, 1, …, 15]` (the order auto-map assigns and
      the grid renders in).
  - `struct PadFlashState { let padIndex: Int; let isFlashing: Bool }` — one pad's flash
    feedback state.
  - `final class GridSessionState` — the grid's flash state, pure value semantics, no SwiftUI:
    - `func flash(pad index: Int)` — marks that pad flashing.
    - `func unflash(pad index: Int)` — clears the flash; no-op when the pad is not flashing.
    - `func isFlashing(pad index: Int) -> Bool`.
    - `func allFlashing() -> [Int]` — pad indices currently flashing, ascending.
  - `enum RemapPersistence` — encodes/decodes remap bindings for `UserDefaults` storage
    (PLAN.md §7: bindings persist in `UserDefaults`; the encoding itself is pure):
    - `static func encode(bindings: [Int: Int]) throws -> Data` — JSON-encode a note→pad
      dictionary.
    - `static func decode(_ data: Data) -> [Int: Int]?` — decode; returns nil for malformed data.
- Add `Tests/DrumPadCoreTests/PadGridTests.swift` (XCTest).
- Independent of the waiting series (PadMapper, SynthKit, MIDIService): touches no symbol they
  add, so it can be implemented in parallel.

**Files touched.**
- `Sources/DrumPadCore/PadGrid.swift` (new)
- `Tests/DrumPadCoreTests/PadGridTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- `PadLayout.slot(forPad: 0)` gives row 0, column 0; `slot(forPad: 5)` gives row 1, column 1;
  `slot(forPad: 15)` gives row 3, column 3; `slot(forPad: 16)` and `slot(forPad: -1)` throw.
- `PadLayout.padIndex(row: 2, column: 3)` returns 11; `padIndex(row: 4, column: 0)` and
  `padIndex(row: 0, column: 4)` return nil.
- `PadLayout.readingOrder()` returns `[0, 1, 2, …, 15]` in that order.
- `GridSessionState`: after `flash(pad: 3)`, `isFlashing(pad: 3)` is true and `allFlashing()`
  returns `[3]`; after `unflash(pad: 3)`, `isFlashing(pad: 3)` is false and `allFlashing()`
  returns `[]`. Flashing an already-flashing pad leaves `allFlashing()` unchanged; unflashing a
  pad that was never flashed leaves `allFlashing()` unchanged.
- Flashing pads 7 and 2 in that order makes `allFlashing()` return `[2, 7]` (ascending, not
  flash order).
- `RemapPersistence.decode(try encode(bindings: [5: 3, 12: 8]))` returns `[5: 3, 12: 8]`;
  `decode(Data("not json".utf8))` returns nil.

### Implement MIDIService endpoint-discovery core as pure logic (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Build the MIDI layer's decision logic (PLAN.md §6 `MIDIService.swift`, §7 filtering and
port selection) as pure, unit-tested code in the existing `DrumPadCore` package — no CoreMIDI
import, so it builds and tests with `swift test` on any machine. The later app milestone wraps
CoreMIDI endpoints around this core; the discovery rules themselves are decided and tested here.

**Approach.**
- Add `Sources/DrumPadCore/MIDIService.swift`:
  - `struct MIDIEndpointInfo { let id: String; let name: String; let isSource: Bool }` — a
    value-type snapshot of one discovered endpoint (CoreMIDI object id rendered as String).
  - `struct MIDIConnection { let endpoint: MIDIEndpointInfo; let notes: [Int] }` — note numbers
    observed from one endpoint, deduplicated, ascending.
  - `final class EndpointRegistry` — tracks endpoints as they appear/disappear:
    - `func endpointAppeared(_ info: MIDIEndpointInfo)` / `func endpointDisappeared(id: String)`
      — reappearance of the same id updates in place; disappearing an unknown id is a no-op.
    - `func currentEndpoints() -> [MIDIEndpointInfo]` — stable order: first-seen order.
  - `enum PortSelector` — picks the endpoint(s) that carry pad notes (PLAN.md §7: "prefer the
    port that emits pad notes, else merge all"):
    - `static func select(from connections: [MIDIConnection]) -> [MIDIConnection]` — an
      endpoint qualifies when its deduplicated note set contains at least 16 distinct notes;
      if any qualify, return exactly those (first-seen order); if none qualify, return all
      connections (merged fallback); empty input returns empty.
  - `enum MIDIFilter` — turns raw events into pad-relevant ones (PLAN.md §7 filtering):
    - `static func isPadNote(_ event: PadEvent, mappedNotes: Set<Int>) -> Bool` — true only
      for note-on with velocity > 0 whose note is in `mappedNotes` (encoder CCs and function
      notes never reach here as `PadEvent`, but unmapped notes are dropped).
- Add `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (XCTest).
- Depends on `PadEvent` and `PadMapper` from the scaffold plan; if that plan has not merged
  when this one is claimed, implement it first in the same run (it is small: one struct).

**Files touched.**
- `Sources/DrumPadCore/MIDIService.swift` (new)
- `Tests/DrumPadCoreTests/MIDIServiceTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- Registering endpoints A, B, C then removing B: `currentEndpoints()` returns A, C in that
  order; removing an unknown id changes nothing.
- `PortSelector.select` with connections carrying 16 distinct notes (A), 3 notes (B), and 16
  distinct notes (C) returns A and C only, in first-seen order.
- `PortSelector.select` with connections carrying 5 and 7 distinct notes returns both
  connections (merged fallback); empty input returns empty.
- `MIDIFilter.isPadNote` returns false for a velocity-0 event, false for a note not in
  `mappedNotes`, and true for a velocity-127 event whose note is in `mappedNotes`.

**Note (steward 2026-12-08) — queue vs. PLAN.md milestones.** Both planned entries are
milestone-independent pure-logic work: PadMapper (PLAN.md §7, M3) and SynthKit (PLAN.md §9,
part of M2). The queue is consistent with the brief — no drift found. But the queue is now
exhausted: nothing is planned for M0 (Xcode app shell, CoreMIDI discovery, real-hardware note
logging), M1 (AudioEngine), or M4 (recording), and M0's real-SMC-PAD hardware step needs the
user's device and cannot be planned as offline code. The plan role should add the next
milestone plan(s) — M1 AudioEngine is the natural next pure-logic candidate once DrumPadCore
exists — so the feature roles are not left idle after these two merge.

### Implement SynthKit procedural drum kit (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Generate the app's entire default sound kit in code (PLAN.md §9): 16 procedural
one-shots — 8 drums and 8 fun/melodic sounds — as pure, unit-tested DSP in the existing
`DrumPadCore` package. Zero licensing, zero download, playable on first launch. This is the
sound source the later AudioEngine milestone plays; no AVFoundation import here — pure
`[Float]` buffers only, so it builds and tests with `swift test` on any machine.

**Approach.**
- Add `Sources/DrumPadCore/SynthKit.swift`:
  - `struct SynthSpec { let name: String; let duration: Double; let render: (Double) -> [Float] }`
    — `render` receives the sample rate and returns mono samples in −1…1.
  - `enum KitSound: CaseIterable, Sendable` with the 16 cases from PLAN.md §9: drums
    `kick, snare, closedHat, openHat, clap, tomLow, tomHigh, rim`; fun/melodic
    `xylophone, bubblePop, laser, shaker, toyPiano, marimba, thunder, animalBlip`.
    Each case carries its `SynthSpec` (name, duration, render closure).
  - `enum SynthKit { static func render(_ sound: KitSound, sampleRate: Double) -> [Float] }`
    — runs the spec's render closure; deterministic (no `Random` — use a small seeded
    `SplitMix64`-style PRNG inside the noise-based renders so tests are reproducible).
  - Every render ends with a short fade-out (last ~5 ms ramped to zero) so no one-shot clicks.
  - Durations: drums 0.1–0.5 s; `openHat` ~0.6 s; `thunder` ~1.5 s; melodic blips 0.2–0.8 s.
- Add `Tests/DrumPadCoreTests/SynthKitTests.swift` (XCTest).

**Files touched.**
- `Sources/DrumPadCore/SynthKit.swift` (new)
- `Tests/DrumPadCoreTests/SynthKitTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` succeed with no Xcode project present.
- `KitSound.allCases.count == 16`, and the 16 `name` values are distinct.
- For every case and sample rates 44100 and 48000: `render` returns exactly
  `Int(duration * sampleRate)` samples (±1), all finite, and every sample within −1.0…1.0.
- Every render's final 5 ms ramp monotonically to |sample| ≤ 0.01 (no click at the end).
- Every render's peak absolute sample ≥ 0.5 (audible, not near-silent).
- `kick` at 48 kHz: the dominant frequency of the first 20 ms (via a simple Goertzel or
  zero-crossing count in the test) is below 130 Hz and the render contains at least one
  sample with absolute value ≥ 0.9 (the click transient).
- Rendering the same sound twice returns byte-identical arrays (determinism).

### Scaffold SwiftPM package and implement PadMapper auto-map (planned 2026-12-08 by the plan role) — done 2026-12-08 by the feature role

**Goal.** Create the project's first code: a SwiftPM package skeleton matching PLAN.md §6's
layout, plus the number-agnostic pad mapper (PLAN.md §7) as pure, unit-tested logic — the
foundation every later milestone (audio, UI, MIDI service) builds on.

**Approach.**
- Add a SwiftPM package at the repo root: `Package.swift` (platform iPadOS 17+, Swift tools 5.9),
  a library target `DrumPadCore` under `Sources/DrumPadCore/`, and a test target `DrumPadCoreTests`
  under `Tests/DrumPadCoreTests/`. No Xcode project, no app target yet — pure logic first, so the
  package builds and tests with `swift build` / `swift test` on any machine. (The Xcode app shell
  lands with a later milestone plan; this package is imported by it later.)
- Implement `PadMapper` in `Sources/DrumPadCore/PadMapper.swift` per PLAN.md §7:
  - `struct PadEvent { let note: Int; let velocity: Int }` (value type; no CoreMIDI import).
  - `final class PadMapper` holding `padForNote: [Int: Int]` (note → pad index 0–15).
  - `func note(_ event: PadEvent) -> Int?` — returns the pad index for a note event, or `nil` when
    the note is unmapped or the event is a release (velocity 0, per PLAN.md §4: SMC-PAD sends
    note-on velocity 0 as "release"; one-shots must not retrigger).
  - `func observe(_ event: PadEvent)` — auto-map: collect distinct note numbers as they arrive;
    once 16 distinct notes have been seen, sort ascending and assign pads 0–15 in that order
    (reading order). Notes arriving after mapping is complete are ignored for mapping purposes.
    Fewer than 16 distinct notes → nothing is mapped yet (`note` returns nil for all).
  - `func gain(for velocity: Int) -> Double` — map velocity 1–127 linearly onto 0.3–1.0;
    velocity 0 returns 0.3 (never used for triggering, but must not crash or return negative).
  - `func remap(note: Int, toPad pad: Int) throws` — manual override for one note; throws when
    `pad` is out of 0–15 or when `pad` is already bound to a different note (caller resolves the
    conflict). Remapped bindings survive later auto-map observations.
- Tests in `Tests/DrumPadCoreTests/PadMapperTests.swift` (XCTest, run via `swift test`).

**Files touched.**
- `Package.swift` (new)
- `Sources/DrumPadCore/PadMapper.swift` (new)
- `Tests/DrumPadCoreTests/PadMapperTests.swift` (new)

**Acceptance criteria.**
- `swift build` and `swift test` both succeed from a clean checkout with no Xcode project present.
- Feeding `observe` the 16 notes 1–16 in any arrival order maps them so `note(PadEvent(note: n,
  velocity: 127))` returns pad index `n - 1` for each n in 1…16.
- Feeding the 16 notes 101–116 (the other documented preset) maps identically: note 101 → pad 0,
  note 116 → pad 15 — proving the mapper is number-agnostic.
- A `PadEvent` with velocity 0 returns `nil` from `note` even after that note is mapped.
- Before 16 distinct notes have been observed, every `note` call returns `nil`.
- `gain(for:)` returns 1.0 for velocity 127, 0.3 for velocity 1, and a value in [0.3, 1.0] for
  every velocity in 1…127.
- `remap(note: 5, toPad: 3)` makes note 5 resolve to pad 3, and `remap` throws for pad 16 and for
  a pad already bound to another note.
