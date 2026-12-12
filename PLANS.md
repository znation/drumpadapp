# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

### M0 capture results are assembled by hand: the user runs the capture session `docs/m0-capture.md` documents, then manually reads every `midi event endpoint=… note=… velocity=… pad=…` line off a Console.app export (or `log stream` text) to fill the §5 result template — 16 pads × every preset/bank, plus endpoint names, unmapped notes, and the `midi start refused status=…` anomaly check. The four log-line formats are stable and pinned in `Sources/DrumPadApp/MIDIDiagnostics.swift` (`OSLogMIDIDiagnostics.logEvent/logEndpointAppeared/logEndpointDisappeared/logStartFailure`), and `Tools/` already carries the stdlib-only script precedent (`make_app_icon.swift`, `make_launch_screen.swift`, run via `swift Tools/<script>` from any cwd) — but nothing turns a raw capture into the template: one misread note number per pad is a wrong auto-map hardening input, and the runbook's own caution (the in-app monitor keeps only `MIDIActivityLog.capacity` = 32 events, so long sessions scroll) pushes users to exactly the manual parse this removes (planned 2026-12-11 by the plan role)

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
- `Tests/DrumPadAppTests/M0CaptureReportTests.swift` runs the script the way `AssetFreshnessTests.runGenerator` runs the asset generators (`Process` + `/usr/bin/env swift` on a temp copy, fixture log written to a temp file) and asserts the report facts above from a fixture written inline in the test — expected values derived from the fixture lines by hand, not from the script's output. A second test asserts the empty/garbage-input case: non-zero exit status and a stderr message naming the input path.
- `docs/m0-capture.md` §3 contains the tool command, and the quoted log-line formats in the pointer match `MIDIDiagnostics.swift` verbatim (the same strings §3's table already documents).
- `swift test` green: the new test passes, and no existing pin regresses (`SourceSizePolicyTests`/`LicenseBaggageTests` accept a `.swift` file under `Tools/`; `TestTreePolicyTests` requires cited `*Tests.swift` files to exist — the new test file is cited by the `docs/invariants.md` sentence, so it must exist at that path).

## Done
