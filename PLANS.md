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

## Done
