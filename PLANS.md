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

### The brief's zero-baggage shipping guarantees are pinned only by prose and a one-time manual pass: `swift test` never fails when a third-party package dependency lands in `Package.swift` or a bundled audio file appears under the shipping directories — the brief forbids both ("No third-party audio SDKs, no backend, no analytics, no accounts"; "Prefer procedurally synthesized or CC0 sounds; no licensing baggage"), `docs/licenses.md` records both as verified 2026-12-11 (no audio-extension files tracked; imports allowlisted by `SourceImportManifestTests`), and both are green today (verified 2026-12-11: `git ls-files | grep -Ei '\.(wav|aif|aiff|mp3|m4a|flac|ogg|aac)$'` is empty; `Package.swift` contains no `.package(` or URL literal; every file under `Sources/`, `DrumPad/`, `Tools/` is `.swift`, `.png`, `.json`, `.plist`, or `.xcprivacy`) — a feature that adds an SPM dependency or drops a recorded sample into `Sources/` or `DrumPad/` builds green and ships the app the brief says it will not be (planned 2026-12-11 by the plan role)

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
   `InvariantsIndexTests` stays green (line cap intact; the file is at 445 lines).
6. `SourceImportManifestTests`, `ShippingManifestTests`, and `AssetFreshnessTests` stay
   green — this plan adds one test file and one doc bullet and asserts nothing they pin.

## Done
