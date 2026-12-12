// CoverageIndexTests.swift — pins the completeness claim of the
// `## Coverage index (every source file)` section at the tail of
// `docs/invariants.md`: every `.swift` file under `Sources/DrumPadCore/` and
// `Sources/DrumPadApp/` must be named there, so a new source file that the
// section does not name turns `swift test` red instead of silently rotting
// the "every source file" title.

import XCTest

final class CoverageIndexTests: XCTestCase {
    /// Every source-file basename under `Sources/DrumPadCore/` and
    /// `Sources/DrumPadApp/` appears in the coverage-index section text.
    /// Basename matching (the name without the `.swift` extension) accepts
    /// the section's grouped spellings like `SynthKit/SynthKitDrums/...`.
    func testCoverageIndexNamesEverySourceFile() throws {
        let text = try readRepoText("docs/invariants.md")
        guard let headingRange = text.range(of: "## Coverage index") else {
            XCTFail("docs/invariants.md has no `## Coverage index` heading")
            return
        }
        // The coverage index is the last `## ` section, so everything from
        // its heading to end of file is its text.
        let section = String(text[headingRange.lowerBound...])

        let sourceDirs = ["Sources/DrumPadCore", "Sources/DrumPadApp"]
        var basenames: [String] = []
        for dir in sourceDirs {
            let contents = try FileManager.default.contentsOfDirectory(
                at: repoRoot.appendingPathComponent(dir),
                includingPropertiesForKeys: nil)
            basenames.append(contentsOf: contents
                .map { $0.lastPathComponent }
                .filter { $0.hasSuffix(".swift") }
                .map { String($0.dropLast(".swift".count)) })
        }
        XCTAssertFalse(basenames.isEmpty, "no source files found under \(sourceDirs)")

        let missing = basenames.filter { !section.contains($0) }.sorted()
        XCTAssertTrue(missing.isEmpty,
                      "the ## Coverage index section does not name: \(missing.joined(separator: ", "))")
    }
}
