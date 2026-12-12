# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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

### The M0 capture log-line contract lives in three files — the `OSLogMIDIDiagnostics` format strings in `Sources/DrumPadApp/MIDIDiagnostics.swift`, the "What each mirrored line means" table in `docs/m0-capture.md`, and the `line.contains(…)` scan substrings in `Tools/m0_capture_report.swift` — and nothing pins them together: a wording change at any one site leaves the suite green and turns the user's M0 hardware session into a silently empty report (planned 2026-12-11 by the plan role)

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

## Done
