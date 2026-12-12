# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The App Store submission kit's two user-facing documents quote the app's shipped wording and cite shipped files — `docs/support-page.md` quotes live UI strings (the two Bluetooth-blocker rows, the stale-remap row, "Nothing is saved or shared.", the status line, "Start remap"), and `docs/app-review-notes.md` cites shipped grounding (`Sources/DrumPadApp/RootView.swift`'s `.onTapGesture`, `RecordPromptGate.swift`, `MicPermission.swift`, `GrownUpsSheet.swift`, `DrumPad/Info.plist`) — but nothing pins either document to the code: a wording edit in `GrownUpsSheetWording.swift`/`RootViewWording.swift`/`RootView.swift` or a file rename leaves the parent-facing Support URL copy and the reviewer-facing notes silently stale while `swift test` stays green (verified 2026-12-11: grep of `Tests/` finds no test reading `docs/support-page.md` or `docs/app-review-notes.md`; every quoted string and cited path resolves at main's tip) (planned 2026-12-11 by the plan role)

**Goal.** A wording edit or rename that invalidates a submission-kit document's quotes fails `swift test`, so the doc gets corrected in the same change instead of the user pasting stale copy into App Store Connect / hosting a stale Support page.

**Approach.** One new test file, `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`, reading both docs from the repo root via `RepoRootTestSupport` (the `TestTreePolicyTests` citation-scan precedent). Normalize before comparing: collapse every whitespace run to a single space (the docs wrap lines mid-quote; the wording statics join across concatenated literals), and map `\"` to `"` (support-page.md writes escaped quotes inside its quoted bullets). Test 1, a quote table of (snippet, producing static): the two `GrownUpsSheetWording.bluetoothBlockerRow(_:)` outputs for `.denied`/`.poweredOff`, `GrownUpsSheetWording.staleRemapRow(remapLooksStale: true)`, `RootView.micPromptMessage` (for "Nothing is saved or shared."), `RootViewWording.statusText(connection: .disconnected, isMapped: false, observedCount: 0)` (for the "Listening for pads…" prefix — snippet carries no interpolated number), `GrownUpsSheetWording.remapRowTitle(learningPad: nil)` ("Start remap"), and "then close and reopen this sheet" (in both blocker outputs). For each entry assert the normalized snippet is a substring of BOTH the normalized `docs/support-page.md` text AND the normalized static's output — checking only the doc side would pass off a wording edit, which is the drift this pin exists to catch. Bind MainActor-isolated statics to locals first (the `PrivacyPromiseWordingTests` autoclosure precedent). Test 2: extract every backtick-quoted `Sources/…swift` path and `DrumPad/Info.plist` from `docs/app-review-notes.md`, assert each exists relative to the repo root, and assert `RootView.swift`'s text contains `onTapGesture` (the one symbol the doc attributes to a named file). Failure messages name the doc, the snippet or path, and the static that drifted.

**Files touched.** New `Tests/DrumPadAppTests/StoreDocGroundingTests.swift`. No `Sources/` or `docs/` change; no invariants file change (the pin is about `docs/` store copies, outside the invariants corpus's subsystem scope — the test's header comment documents it, the repo's pin-test convention).

**Acceptance criteria.**
- `swift test` runs the new file green against the tree as it stands (every quote and citation verified resolving 2026-12-11).
- Editing `GrownUpsSheetWording.bluetoothBlockerRow`'s `.denied` string (e.g. dropping "for DrumPad") turns the suite red with a failure naming `docs/support-page.md` and the Bluetooth snippet; reverting the edit turns it green again (verify with a temporary edit, do not commit it).
- Deleting or rewording a quoted snippet inside `docs/support-page.md` (e.g. the stale-remap quote) turns the suite red naming the snippet.
- Renaming `Sources/DrumPadApp/MicPermission.swift` (temporarily) turns the suite red naming the missing cited path from `docs/app-review-notes.md`.
- The test asserts both directions (doc contains snippet AND static output contains snippet); a one-direction check is a defect — a wording-only edit must not pass.

## Done
