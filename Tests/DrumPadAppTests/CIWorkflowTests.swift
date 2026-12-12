// CIWorkflowTests.swift — Reads the checked-in CI workflow
// (`.github/workflows/ci.yml`) at test time and pins its contract: the
// workflow runs the project's declared check (`swift build`) then the suite
// (`swift test`) on a macOS runner, on every push to `main` and every pull
// request. The workflow's commands are the contract, so this is a text pin
// (no YAML parser or dependency is needed) — deleting the file, removing
// either step, moving the runner off macOS, or dropping a trigger fails
// `swift test` (see docs/invariants.md).

import Foundation
import XCTest

/// Pins `.github/workflows/ci.yml` against the CI guarantee the project
/// makes: every push to `main` and every pull request runs `swift build`
/// then `swift test` on macOS. Assertions target the step command lines
/// and trigger keys specifically (comment lines are excluded), so a step
/// mentioned only in a comment does not satisfy the pin.
final class CIWorkflowTests: XCTestCase {
    /// The workflow file's text; a missing or unreadable file is drift too,
    /// so each test fails with a message naming the path rather than
    /// surfacing a raw read error.
    private func loadWorkflowText() throws -> String {
        guard let text = try? readRepoText(".github/workflows/ci.yml") else {
            XCTFail("CI: .github/workflows/ci.yml must exist and be readable "
                + "UTF-8 text; it is missing or unreadable under the repo root")
            return ""
        }
        return text
    }

    /// The workflow's non-comment lines: YAML comments (`#` after optional
    /// indentation) are not contract, so the pins below match against code
    /// lines only — a `# run: swift build` comment cannot satisfy the step pin.
    private func codeLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
    }

    /// The workflow file exists — the whole pin is moot without it.
    func testWorkflowFileExists() throws {
        XCTAssertFalse(try loadWorkflowText().isEmpty,
                       "CI: .github/workflows/ci.yml is missing or empty")
    }

    /// The runner is macOS: the package builds a SwiftUI app whose suite
    /// uses AppKit-adjacent APIs, so a Linux or Windows runner cannot run
    /// the check and the suite.
    func testRunnerIsMacOS() throws {
        let lines = codeLines(try loadWorkflowText())
        let runsOn = lines.filter { $0.contains("runs-on:") }
        XCTAssertEqual(runsOn.count, 1,
                       "CI: the workflow must have exactly one `runs-on:` key "
                        + "(one job); found \(runsOn.count)")
        XCTAssertTrue(
            runsOn.first?.contains("macos") == true,
            "CI: the job must run on a macOS runner (`runs-on: ...macos...`); "
                + "found \(runsOn.first ?? "no runs-on key")")
    }

    /// The run steps carry the declared check and the suite, in order:
    /// a `run:` line executes `swift build` before a `run:` line executes
    /// `swift test`. Matching is against `run:` lines only, so a step named
    /// or commented without a `run:` command does not satisfy the pin.
    func testBuildThenTestRunSteps() throws {
        let runLines = codeLines(try loadWorkflowText())
            .filter { $0.contains("run:") }
        let buildIndex = try XCTUnwrap(
            runLines.firstIndex { $0.contains("swift build") },
            "CI: a step must run the project's declared check "
                + "(`run: swift build`); no `run:` line contains it")
        let testIndex = try XCTUnwrap(
            runLines.firstIndex { $0.contains("swift test") },
            "CI: a step must run the suite (`run: swift test`); "
                + "no `run:` line contains it")
        XCTAssertLessThan(buildIndex, testIndex,
                          "CI: the workflow must run `swift build` before "
                          + "`swift test`, in the order the local toolchain "
                          + "runs them")
    }

    /// The headless Xcode project build runs after the suite: a `run:` line
    /// executes `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad` with
    /// `CODE_SIGNING_ALLOWED=NO`, strictly after the `swift test` `run:` line
    /// — the app-project build is a second gate, not a replacement for the
    /// declared check. Matching is against `run:` code lines only (comments
    /// excluded), so a step mentioned only in a comment does not satisfy the
    /// pin.
    func testXcodeBuildRunsAfterTest() throws {
        let runLines = codeLines(try loadWorkflowText())
            .filter { $0.contains("run:") }
        let testIndex = try XCTUnwrap(
            runLines.firstIndex { $0.contains("swift test") },
            "CI: a step must run the suite (`run: swift test`); "
                + "no `run:` line contains it")
        let xcodeIndex = try XCTUnwrap(
            runLines.firstIndex {
                $0.contains("xcodebuild")
                    && $0.contains("-project DrumPad.xcodeproj")
                    && $0.contains("-scheme DrumPad")
                    && $0.contains("CODE_SIGNING_ALLOWED=NO")
            },
            "CI: a step must run the documented headless Xcode build "
                + "(`xcodebuild -project DrumPad.xcodeproj -scheme DrumPad "
                + "... CODE_SIGNING_ALLOWED=NO`); no `run:` line carries "
                + "it")
        XCTAssertGreaterThan(xcodeIndex, testIndex,
                             "CI: the Xcode project build must run AFTER "
                              + "the `swift test` step, not instead of it")
    }

    /// Normalizes a shell command for comparison: joins backslash+newline
    /// line continuations, then collapses whitespace runs to a single space.
    /// The docs block wraps its command across lines and the workflow's
    /// `run:` line carries the same text on one line, so both sides must be
    /// normalized the same way before the equality pin.
    private func normalizedCommand(_ text: String) -> String {
        let joined = text.replacingOccurrences(of: "\\\n", with: "")
        return joined
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// The fenced command block in `path` that follows the `prose` anchor,
    /// normalized; nil when the file, the prose, or a fenced block after it
    /// is missing.
    private func fencedCommandAfterProse(
        in path: String, prose: String
    ) -> String? {
        guard let text = try? readRepoText(path) else { return nil }
        let lines = text.split(whereSeparator: \.isNewline).map(String.init)
        guard let proseIndex = lines.firstIndex(where: {
            $0.contains(prose)
        }) else { return nil }
        guard let openIndex = lines[(proseIndex + 1)...].firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces).hasPrefix("```")
        }) else { return nil }
        var block: [String] = []
        for line in lines[(openIndex + 1)...] {
            if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { break }
            block.append(line)
        }
        guard !block.isEmpty else { return nil }
        return normalizedCommand(block.joined(separator: "\n"))
    }

    /// The headless Xcode build command documented in `docReference` is
    /// identical to the one CI runs: the workflow's `xcodebuild` `run:`
    /// line and the fenced block after the `prose` anchor are normalized
    /// the same way (continuations joined, whitespace collapsed) and
    /// compared, so editing either side without the other turns
    /// `swift test` red — the docs a human follows stay the gate CI
    /// actually enforces. Failures report at the calling test.
    private func assertHeadlessBuildMatchesCi(
        docPath: String,
        docReference: String,
        prose: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let xcodeRunLines = codeLines(try loadWorkflowText())
            .filter { $0.contains("run:") && $0.contains("xcodebuild") }
        XCTAssertEqual(xcodeRunLines.count, 1,
                       "CI: exactly one `run:` line may carry `xcodebuild`; "
                        + "found \(xcodeRunLines.count)",
                       file: file, line: line)
        let ciCommand = try XCTUnwrap(
            xcodeRunLines.first.flatMap { line -> String? in
                guard let colon = line.range(of: "run:") else { return nil }
                return normalizedCommand(
                    String(line[colon.upperBound...])
                        .trimmingCharacters(in: .whitespaces))
            },
            "CI: the `xcodebuild` `run:` line must strip its `run: ` prefix "
                + "to a command", file: file, line: line)
        let docsCommand = try XCTUnwrap(
            fencedCommandAfterProse(in: docPath, prose: prose),
            "docs: \(docReference) must carry a fenced command block "
                + "following the \"\(prose)\" prose", file: file, line: line)
        XCTAssertTrue(docsCommand.contains("xcodebuild"),
                      "docs: the fenced block after \"\(prose)\" must be "
                        + "the xcodebuild command; found \(docsCommand)",
                      file: file, line: line)
        XCTAssertEqual(ciCommand, docsCommand,
                       "CI: the headless build command documented in "
                            + "\(docReference) must be identical to the one "
                            + "CI runs; workflow run: line = \(ciCommand); "
                            + "docs block = \(docsCommand)",
                       file: file, line: line)
    }

    /// The headless Xcode build command a human copies out of
    /// `docs/ios-app.md` is identical to the one CI runs.
    func testDocumentedHeadlessBuildMatchesCi() throws {
        try assertHeadlessBuildMatchesCi(
            docPath: "docs/ios-app.md",
            docReference: "docs/ios-app.md",
            prose: "also builds headlessly:",
            file: #filePath, line: #line)
    }

    /// The headless Xcode build command the M5 shipping runbook tells a
    /// human to run is identical to the one CI runs.
    func testM5RunbookHeadlessBuildMatchesCi() throws {
        try assertHeadlessBuildMatchesCi(
            docPath: "docs/m5-release.md",
            docReference: "docs/m5-release.md §2",
            prose: "Headless Xcode build, exactly as",
            file: #filePath, line: #line)
    }

    /// Both triggers fire: a `push` restricted to the `main` branch and a
    /// `pull_request` trigger. A workflow that only fires on one of them
    /// leaves the other path unguarded on GitHub.
    func testTriggersOnPushToMainAndPullRequest() throws {
        let lines = codeLines(try loadWorkflowText())
        XCTAssertTrue(lines.contains { $0.contains("push:") },
                      "CI: the workflow must trigger on `push:`")
        XCTAssertTrue(
            lines.contains { $0.contains("branches:") && $0.contains("main") },
            "CI: the `push:` trigger must be restricted to the `main` branch "
                + "(`branches:` listing `main`)")
        XCTAssertTrue(lines.contains { $0.contains("pull_request:") },
                      "CI: the workflow must trigger on `pull_request:`")
    }
}
