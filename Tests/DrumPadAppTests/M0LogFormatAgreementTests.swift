// M0LogFormatAgreementTests.swift — pins the M0 capture log-line contract
// together across the four sites that define it: the logger's format
// strings and its subsystem/category declaration
// (`Sources/DrumPadApp/MIDIDiagnostics.swift`), the "What each
// mirrored line means" table and the capture predicate in
// `docs/m0-capture.md`, and the scan
// substrings in `Tools/m0_capture_report.swift`. `M0CaptureReportTests`
// exercises the tool against inline fixtures that never read the real
// files, so a wording change at any one site would leave the suite green
// while the user's M0 hardware session produced a silently empty report.
// Every assertion here fails with the drifted file and the missing token.
//
// Trap this file is built around: the tool's header comment quotes all four
// line formats, so a naive whole-file `contains` on a prefix would pass off
// the comment alone. The tool assertions below match call-site shapes
// (`contains("…")` for the prefixes, quoted literals for the field
// delimiters) that only the scanner's code can satisfy.

import XCTest

final class M0LogFormatAgreementTests: XCTestCase {

    // MARK: - The contract

    /// The four log-line prefixes, as the logger emits, the runbook
    /// documents, and the tool scans for. Each must appear at all three
    /// sites (the disappeared/split-field sites carry a subset of fields).
    private let prefixes = [
        "midi event endpoint=",
        "endpoint appeared id=",
        "endpoint disappeared id=",
        "midi start refused status=",
    ]

    /// The runbook table's four line skeletons, verbatim from
    /// docs/m0-capture.md's "What each mirrored line means" table.
    private let runbookSkeletons = [
        "midi event endpoint=<name> note=<n> velocity=<v> pad=<p>",
        "endpoint appeared id=<id> name=<name>",
        "endpoint disappeared id=<id>",
        "midi start refused status=<OSStatus>",
    ]

    /// Field names the logger emits as `field=\(…)` interpolations and the
    /// runbook documents; the tool's delimiters are checked separately
    /// because it keys on a leading space and omits some fields.
    private let fieldNames = [
        "endpoint=", "note=", "velocity=", "pad=", "id=", "name=", "status=",
    ]

    /// The field delimiters the tool's parser keys on (with their leading
    /// space, which is how the scanner separates fields in a log line).
    private let toolFieldDelimiters = [
        " note=", " velocity=", " pad=", " name=",
    ]

    // MARK: - Site 1: the logger

    func testLoggerEmitsEachPrefixFollowedByAnInterpolation() throws {
        let text = try readRepoText("Sources/DrumPadApp/MIDIDiagnostics.swift")
        for prefix in prefixes {
            // The format-string call-site shape: the prefix as the opening
            // of a literal whose first field is interpolated.
            let needle = "\"\(prefix)\\("
            XCTAssertTrue(text.contains(needle),
                          "Sources/DrumPadApp/MIDIDiagnostics.swift no longer emits " +
                          "a format string starting with \"\(prefix)\" — the runbook " +
                          "table and Tools/m0_capture_report.swift scan for it")
        }
    }

    func testLoggerEmitsEachFieldNameAsAnInterpolation() throws {
        let text = try readRepoText("Sources/DrumPadApp/MIDIDiagnostics.swift")
        for field in fieldNames {
            let needle = "\(field)\\("
            XCTAssertTrue(text.contains(needle),
                          "Sources/DrumPadApp/MIDIDiagnostics.swift no longer emits " +
                          "the field \"\(field)\" as a `\(field)\\(…)` interpolation — " +
                          "the runbook table and Tools/m0_capture_report.swift parse it")
        }
    }

    // MARK: - Site 2: the runbook

    func testRunbookTablePinsEachLineSkeletonVerbatim() throws {
        let text = try readRepoText("docs/m0-capture.md")
        for skeleton in runbookSkeletons {
            XCTAssertTrue(text.contains(skeleton),
                          "docs/m0-capture.md's line table no longer contains the " +
                          "skeleton \"\(skeleton)\" — it must document the four log " +
                          "formats exactly as the logger emits and the tool scans them")
        }
    }

    // MARK: - Site 3: the report tool (call sites, not the header comment)

    func testToolScansEachPrefixAtACallSite() throws {
        let text = try readRepoText("Tools/m0_capture_report.swift")
        for prefix in prefixes {
            // The scanner's call-site shape — only code, never the header
            // comment's quoted format examples, can satisfy this.
            let needle = "contains(\"\(prefix)\")"
            XCTAssertTrue(text.contains(needle),
                          "Tools/m0_capture_report.swift no longer matches " +
                          "\"\(prefix)\" at a `contains(…)` call site — its parser " +
                          "would silently skip that log line")
        }
    }

    func testToolKeysOnEachFieldDelimiterAsAStringLiteral() throws {
        let text = try readRepoText("Tools/m0_capture_report.swift")
        for delimiter in toolFieldDelimiters {
            // The quoted literal form appears only in the parser's code
            // (range(of:) arguments and the stop-token array), never in a
            // comment.
            let needle = "\"\(delimiter)\""
            XCTAssertTrue(text.contains(needle),
                          "Tools/m0_capture_report.swift no longer keys on the field " +
                          "delimiter \"\(delimiter)\" as a string literal — its parser " +
                          "would fail to split that field out of a log line")
        }
    }

    // MARK: - Site 4: the capture filter

    /// The Logger's subsystem/category pair, hardcoded here on both sides:
    /// the source declares it at the call site, the runbook's Console.app
    /// predicate and §3 bullets query it. A rename that moves only one side
    /// turns these tests red — the user's M0 capture would come back empty.
    private let captureSubsystem = "com.drumpad.DrumPadApp"
    private let captureCategory = "MIDI"

    func testLoggerDeclaresTheCaptureFilterTheRunbookQueries() throws {
        let source = try readRepoText("Sources/DrumPadApp/MIDIDiagnostics.swift")
        let runbook = try readRepoText("docs/m0-capture.md")

        // (a) The Logger construction's call-site literal in withMIDILog.
        // (AudioBringUp.swift's same-subsystem "Audio"-category logger is a
        // different channel outside the M0 predicate's scope; not pinned.)
        let loggerLiteral = "subsystem: \"\(captureSubsystem)\", category: \"\(captureCategory)\""
        XCTAssertTrue(source.contains(loggerLiteral),
                      "Sources/DrumPadApp/MIDIDiagnostics.swift no longer constructs its " +
                      "Logger with the literal \(loggerLiteral) — the runbook's capture " +
                      "predicate would query a subsystem/category the app never logs to")

        // (b) The Console.app search predicate, verbatim.
        let consolePredicate =
            "subsystem == \"\(captureSubsystem)\" AND category == \"\(captureCategory)\""
        XCTAssertTrue(runbook.contains(consolePredicate),
                      "docs/m0-capture.md no longer tells the user to search Console.app " +
                      "with the predicate \(consolePredicate) — a Logger rename would " +
                      "silently empty the user's M0 capture")

        // (c) The §3 intro bullets still name both values.
        for (label, bullet) in [
            ("subsystem", "- **subsystem** `\(captureSubsystem)`"),
            ("category", "- **category** `\(captureCategory)`"),
        ] {
            XCTAssertTrue(runbook.contains(bullet),
                          "docs/m0-capture.md's §3 bullets no longer name the " +
                          "**\(label)** `\(label == "subsystem" ? captureSubsystem : captureCategory)` " +
                          "as a bullet (expected: \(bullet))")
        }

        // Deliberately not pinned: the `log stream` aside's wrapped spelling
        // of the same pair — it wraps across a line break, and a
        // whitespace-brittle match on prose would fail on reflow. The
        // Console predicate and bullets above already pin the pair.
    }
}
