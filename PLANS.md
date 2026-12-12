# Plans

Planned features, written by you (often through your own agent) or the plan role, and
implemented by the feature role.
Each plan: goal, approach, files touched, acceptance criteria. Move finished plans to Done;
tumwater then archives them in PLANS-DONE.md, so this file holds only open work.

## Planned

_None yet._

### The M0 capture runbook's filter contract is the one piece of the capture path nothing pins: `docs/m0-capture.md` tells the user to capture with `subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"` while `Sources/DrumPadApp/MIDIDiagnostics.swift`'s `withMIDILog` constructs that Logger — but no test reads either side's pairing (`grep -rn "com.drumpad" Tests/` is empty; `M0LogFormatAgreementTests` pins the four line formats, field names, runbook skeletons, and tool delimiters, not the subsystem/category pair), so a Logger rename turns the user's M0 hardware session into a silently empty report — the exact failure that file's header warns about — and separately the runbook's `log collect` procedure produces a binary archive that `Tools/m0_capture_report.swift` cannot read (it requires a UTF-8 text path) with no conversion step documented (verified 2026-12-11; no PLANS-DONE twin — the archive's M0 entries are the authoring plan, the log-line contract pin, and the capture-tool plan, none touching the capture filter or the archive bridge) (planned 2026-12-11 by the plan role)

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

## Done
