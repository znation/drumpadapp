// TestTreePolicyTests.swift — Pins the Tests tree to the same
// read-in-one-sitting bound the rest of the repo holds: no `.swift` file
// under `Tests/` exceeds 700 lines (the cap `SourceSizePolicyTests` pins
// on `Sources/` and `InvariantsIndexTests` on `docs/invariants*.md`), and
// every test-file citation in the invariants corpus names a file that
// exists — the test-split (PadSessionTests → seven PadSession*Tests files,
// AppStateRecordTests → three AppStateRecord*Tests files, both plus their
// fixture support files) repointed every citation, and this guard fails on
// the next stale one instead of letting the docs' test pins rot silently.

import Foundation
import XCTest

final class TestTreePolicyTests: XCTestCase {
    /// The per-file line cap, matching `SourceSizePolicyTests`' source bound
    /// and the invariants-corpus cap. Counts via the shared
    /// `lineCount(of:)` helper, so a file's terminating newline never
    /// counts as an extra line.
    private let testsFileLineCap = 700

    /// Every `.swift` file under `Tests/` (recursively), as base names —
    /// the citation check matches by base name, since the docs cite both
    /// full paths (`Tests/DrumPadCoreTests/…`) and bare names.
    private func swiftFilesUnderTests() throws -> [URL] {
        let testsDir = repoRoot.appendingPathComponent("Tests")
        var result: [URL] = []
        guard let enumerator = FileManager.default.enumerator(
                at: testsDir, includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]) else { return result }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result.append(url)
        }
        return result
    }

    /// The checked-in `docs/invariants*.md` file URLs, sorted — enumerated
    /// from `docs/` so a new per-subsystem file is picked up without a list
    /// to drift (same walk `InvariantsIndexTests` does).
    private func invariantsDocURLs() throws -> [URL] {
        let docsDir = repoRoot.appendingPathComponent("docs")
        return try FileManager.default.contentsOfDirectory(at: docsDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("invariants")
                        && $0.lastPathComponent.hasSuffix(".md") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// Every `.swift` file under `Tests/` stays under `testsFileLineCap`
    /// lines, so the test tree cannot re-grow into a monolith: a future
    /// cluster bolted onto one themed file fails the suite here, naming the
    /// file and its line count.
    func testEveryTestsFileStaysUnderTheLineCap() throws {
        var offenders: [String] = []
        for url in try swiftFilesUnderTests() {
            let lines = lineCount(of: try String(contentsOf: url, encoding: .utf8))
            if lines > testsFileLineCap {
                offenders.append("\(url.path.replacingOccurrences(of: repoRoot.path + "/", with: "")) "
                    + "is \(lines) lines")
            }
        }
        XCTAssertTrue(offenders.isEmpty,
                      "test files over the \(testsFileLineCap)-line cap: "
                        + offenders.joined(separator: "; "))
    }

    /// Every token in `docs/invariants*.md` matching `[A-Za-z0-9_+]+Tests.swift`
    /// (both the full-path and the bare-name citation forms) names a file
    /// that exists under `Tests/`. The failure message quotes the doc file,
    /// the line, and the missing name, so a stale citation after a rename or
    /// split is fixed by reading the failure.
    func testEveryCitedTestsFileExists() throws {
        let existing = Set(try swiftFilesUnderTests().map { $0.lastPathComponent })
        let pattern = try NSRegularExpression(pattern: "[A-Za-z0-9_+]+Tests\\.swift")
        var missing: [String] = []
        for docURL in try invariantsDocURLs() {
            let text = try String(contentsOf: docURL, encoding: .utf8)
            let nsText = text as NSString
            for match in pattern.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
                let name = nsText.substring(with: match.range)
                guard !existing.contains(name) else { continue }
                let line = nsText.substring(to: match.range.location)
                    .components(separatedBy: "\n").count
                missing.append("\(docURL.lastPathComponent):\(line) cites \(name)")
            }
        }
        XCTAssertTrue(missing.isEmpty,
                      "invariant docs cite test files that do not exist under Tests/: "
                        + missing.joined(separator: "; "))
    }
}
