# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### The invariants corpus pins every behavior to tests by name, but nothing verifies the cited tests still exist: `swift test` never fails when a cited test file is renamed, moved, or deleted, or when a cited test function is renamed, leaving `docs/invariants*.md` silently stranding its guarantees — the clean role already had to repoint 4 stale test references by hand after the PadSessionTests/AppStateRecordTests split (PLANS-DONE.md's test-split entry), and the corpus carries 144 backtick-quoted `Tests/…swift` path citations across 49 distinct files plus 503 backtick-quoted `test*` symbol citations, all resolving today (verified 2026-12-11: every cited path exists on disk; the only two `test*`-prefixed tokens that are not functions are `testSweepEnded` and `testSweepInterval`, which resolve as `let`s in `AccessibilityAnnouncer.swift` and `AppState.swift`) — pin the citations the way the repo already pins its other prose guarantees (zero-baggage dependencies, the PLAN.md §6 architecture tree, the pbxproj wiring, the generator assets) (planned 2026-12-11 by the plan role)

**Goal.** A rename, move, or deletion of any test file or test function that `docs/invariants*.md` cites fails `swift test` with a message naming the invariants file, the line, and the dead citation — the docs' test pins stop being able to rot silently. The corpus is the repo's guarantee record ("Pinned by:" appears 128 times across the four invariants files); `InvariantsIndexTests` already pins the index, section ownership, and the 700-line cap, but nothing checks that what the corpus cites still exists.

**Approach.** One new test file, `Tests/DrumPadAppTests/InvariantCitationTests.swift` (under the 700-line `TestTreePolicyTests` cap; follows the `RepoRootTestSupport.swift` `repoRoot`/loader precedent and the `FileManager.contentsOfDirectory` enumeration `InvariantsIndexTests` uses for `docs/invariants*.md`). Two citation scans, each with its parser unit-tested against inline sample strings:

- **Path citations** — every backtick-quoted token starting with `Tests/` and ending in `.swift` must exist on disk relative to `repoRoot`. Failure message: the invariants file, line number, and the missing path.
- **Symbol citations** — every backtick-quoted token matching `test[A-Z][A-Za-z0-9]*` must be defined somewhere under `Sources/` or `Tests/` as `func <name>(`, `let <name>`, or `var <name>` (substring scan of file contents, the manifest-tests' pattern). The `let`/`var` arm keeps today's two non-function citations green (`testSweepEnded`, `testSweepInterval`) while still failing when a renamed test function's citation goes stale.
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

### The invariants corpus cites source methods by name in backticks — `sync()`, `AppState.strike(pad:velocity:)`, `KitAssignmentError.incomplete(count:)` — and nothing verifies those methods still exist: a rename or deletion in `Sources/` leaves `docs/invariants*.md` describing a method the code no longer has, with `swift test` green throughout. The existing pins cover the neighboring citation families but not this one: `TestTreePolicyTests.testEveryCitedTestsFileExists` pins `*Tests.swift` file citations, and the queued InvariantCitationTests plan pins `Tests/…swift` paths and `test*` symbols — method-call-form source citations are pinned by nothing. The family is large and clean today (verified 2026-12-11 by scan: 231 backtick tokens across the four `docs/invariants*.md` files match the method-call grammar — an optional `Type.` prefix, a lowercase name, and `(` — resolving to 119 distinct names; every name resolves to a `func` or `case` declaration under `Sources/` or `Tests/` except five stdlib/system APIs — `max`, `double`, `read`, `setActive`, `source` — which have no declaration in the repo and are cited in prose as such) (planned 2026-12-11 by the plan role)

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

### The App Store submission kit covers the privacy-policy URL (`docs/privacy-policy.md`), the listing text fields (`docs/store-listing.md`), the screenshots runbook (`docs/store-screenshots.md`), and the reviewer notes (`docs/app-review-notes.md`), but nothing covers App Store Connect's required **Support URL** field — grep of `docs/`, `README.md`, and both archives for "Support URL" finds no mention anywhere, and the M5 runbook's App Store Connect pass (`docs/m5-release.md` §3) lists every other field except it: draft `docs/support-page.md`, the repo-side copy a grown-up can read at that URL, grounded entirely in UI the app already ships (the same repo-drafts/user-hosts division `docs/privacy-policy.md` already established) (planned 2026-12-11 by the plan role)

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

## Done
