# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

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
