// M5RunbookGroundingTests.swift — Pins the M5 shipping runbook
// (`docs/m5-release.md`) to the repo contracts it cites by exact name: the
// `Sources/…swift` grounding paths and the symbol/test quotes
// (`AppVersion.summary(from:)`, `GrownUpsSheetWording.latencyRow`,
// `ShippingManifestTests.testRequiredReasonSourceUsageIsDeclaredInManifest`,
// `AssetFreshnessTests`). A rename or move of a cited symbol or test, or a
// doc edit that drops a citation, fails `swift test` naming the doc and the
// citation, instead of leaving the shipping pass silently misdirecting the
// user at submission time. The runbook's headless-build command is pinned
// separately by `CIWorkflowTests.testM5RunbookHeadlessBuildMatchesCi`. This
// pin is about a `docs/` runbook, outside the invariants corpus's subsystem
// scope, so no invariants file changes with it (the repo's pin-test
// convention, the `StoreDocGroundingTests` precedent).

import XCTest

final class M5RunbookGroundingTests: XCTestCase {

    /// Collapses every whitespace run in the doc to a single space: the
    /// runbook wraps lines mid-citation, so a citation pinned against the
    /// raw text would break on a harmless rewrap.
    private func normalized(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The citation table: the exact string the runbook cites, the file that
    /// must ground it, and the tokens that file must still carry. The doc
    /// check pins the citation's presence; the file check pins that the
    /// grounding survived. `GrownUpsSheetWording.latencyRow` cites the file
    /// name as a prefix (the static lives on `GrownUpsSheet`), so only the
    /// member token is pinned in the file — the type-name token would pass
    /// off the file's header comment alone.
    private func citationTable() -> [(citation: String, file: String, inFile: [String])] {
        [
            ("AppVersion.summary(from:)",
             "Sources/DrumPadApp/AppVersion.swift",
             ["AppVersion", "summary(from"]),
            ("GrownUpsSheetWording.latencyRow",
             "Sources/DrumPadApp/GrownUpsSheetWording.swift",
             ["latencyRow("]),
            ("testRequiredReasonSourceUsageIsDeclaredInManifest",
             "Tests/DrumPadAppTests/ShippingManifestTests.swift",
             ["testRequiredReasonSourceUsageIsDeclaredInManifest"]),
            ("AssetFreshnessTests",
             "Tests/DrumPadAppTests/AssetFreshnessTests.swift",
             ["AssetFreshnessTests"]),
        ]
    }

    /// Every `Sources/…swift` path the runbook cites in backticks must exist
    /// at the repo root — a file move or rename that the doc does not follow
    /// fails naming the missing path.
    func testRunbookCitesExistingSourceFiles() throws {
        let doc = try readRepoText("docs/m5-release.md")
        // Backtick-delimited segments: odd indices are the spans between
        // pairs of backticks (the `StoreDocGroundingTests` precedent).
        var citedPaths: [String] = []
        for (index, segment) in doc.components(separatedBy: "`").enumerated()
        where index % 2 == 1 {
            if segment.hasPrefix("Sources/") && segment.hasSuffix(".swift") {
                citedPaths.append(segment)
            }
        }
        XCTAssertFalse(
            citedPaths.isEmpty,
            "docs/m5-release.md cites no Sources/…swift paths — the citation "
                + "format the pin checks changed.")
        for path in citedPaths {
            let url = repoRoot.appendingPathComponent(path)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path),
                """
                docs/m5-release.md cites \(path), which does not exist at \
                the repo root — the file was renamed or removed; correct the \
                runbook to cite its successor.
                """)
        }
    }

    /// Every symbol/test citation in the runbook's table must still resolve:
    /// the normalized doc text carries the cited string AND the cited file
    /// carries the grounding tokens. Drift on either side fails naming the
    /// doc, the citation, and the file, so a rename updates the runbook in
    /// the same change instead of misdirecting the shipping pass.
    func testRunbookCitationsResolveInCitedFiles() throws {
        let doc = normalized(try readRepoText("docs/m5-release.md"))
        for entry in citationTable() {
            XCTAssertTrue(
                doc.contains(entry.citation),
                """
                docs/m5-release.md no longer cites "\(entry.citation)" \
                — the citation or the doc itself drifted; correct the doc to \
                match the code it grounds.
                """)
            let fileText = try readRepoText(entry.file)
            for token in entry.inFile {
                XCTAssertTrue(
                    fileText.contains(token),
                    """
                    \(entry.file) no longer contains "\(token)", the grounding \
                    for the citation "\(entry.citation)" in \
                    docs/m5-release.md — the symbol or test was renamed or \
                    moved; correct the runbook to cite its successor.
                    """)
            }
        }
    }
}
