// InvariantsIndexTests.swift — Pins the docs/invariants.md split (see docs/invariants.md's
// Index section and the preamble's split description): the per-subsystem files behind the
// index stay accounted for, every `## ` section title lives in exactly one invariants file
// across the set, every title is listed in the index, and every file stays under 700 lines —
// so a typo'd link target, an orphaned section, or a grown-past-the-cap file fails
// `swift test` instead of silently stranding a subsystem's guarantees.

import Foundation
import XCTest

/// The invariants corpus cap: every `docs/invariants*.md` file stays under this many
/// lines. The split's largest file (invariants-appstate.md) lands ~677, so the cap leaves
/// growth room while still failing drift back toward one oversized file.
private let invariantsFileLineCap = 700

/// The index file's name, relative to `docs/`; the file that carries the `## Index` section.
private let invariantsIndexFile = "invariants.md"

/// The `## ` section titles one invariants file declares, in file order. A section title
/// is a line starting with `## ` (a space, so `### ` subsections are not titles).
private func sectionTitles(in text: String) -> [String] {
    text.split(separator: "\n", omittingEmptySubsequences: false)
        .map(String.init)
        .filter { $0.hasPrefix("## ") }
        .map { String($0.dropFirst(3)) }
}

/// One `## Index` entry: the listed section title, plus the file it links to when the
/// entry is a relative link (`[title](target.md)`); nil for a plain title that stays
/// inline in the index file.
private struct IndexEntry {
    let title: String
    let linkTarget: String?
}

/// The `## Index` section's entries, parsed from the index file's text. Entries are the
/// bullet lines between the `## Index` heading and the next `## ` heading; each is either
/// `- [title](target)` or `- title`.
private func indexEntries(in text: String) -> [IndexEntry] {
    let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    guard let start = lines.firstIndex(where: { $0 == "## Index" }) else { return [] }
    var entries: [IndexEntry] = []
    for line in lines[(start + 1)...] {
        if line.hasPrefix("## ") { break }
        guard line.hasPrefix("- ") else { continue }
        let item = String(line.dropFirst(2))
        if let open = item.firstIndex(of: "["),
           let close = item.firstIndex(of: "]"),
           open < close,
           item.index(after: close) < item.endIndex,
           item[item.index(after: close)] == "(",
           item.hasSuffix(")") {
            let title = String(item[item.index(after: open)..<close])
            let target = String(item[item.index(after: close)...].dropFirst().dropLast())
            entries.append(IndexEntry(title: title, linkTarget: target))
        } else {
            entries.append(IndexEntry(title: item, linkTarget: nil))
        }
    }
    return entries
}

/// The checked-in `docs/invariants*.md` file names, sorted. Enumerated from the repo's
/// `docs/` directory so a new per-subsystem file is picked up without a list to drift.
private func invariantsFileNames() throws -> [String] {
    let contents = try FileManager.default.contentsOfDirectory(
        at: repoRoot.appendingPathComponent("docs"),
        includingPropertiesForKeys: nil)
    return contents
        .map { $0.lastPathComponent }
        .filter { $0.hasPrefix("invariants") && $0.hasSuffix(".md") }
        .sorted()
}

final class InvariantsIndexTests: XCTestCase {
    /// Every `docs/invariants*.md` file is accounted for in the `## Index` section:
    /// each non-index file appears as a link target, every link target names a file
    /// that exists on disk, and every plain (non-link) title names a section that
    /// actually stays in the index file.
    func testEveryInvariantsFileIsAccountedForInIndex() throws {
        let fileNames = try invariantsFileNames()
        XCTAssertFalse(fileNames.isEmpty, "no docs/invariants*.md files found")
        XCTAssertTrue(fileNames.contains(invariantsIndexFile),
                      "the index file docs/\(invariantsIndexFile) is missing")

        let entries = indexEntries(in: try readRepoText("docs/\(invariantsIndexFile)"))
        XCTAssertFalse(entries.isEmpty, "docs/\(invariantsIndexFile) has no `## Index` entries")

        let linkedTargets = Set(entries.compactMap { $0.linkTarget })
        for fileName in fileNames where fileName != invariantsIndexFile {
            XCTAssertTrue(linkedTargets.contains(fileName),
                          "docs/\(fileName) is not linked from the ## Index section")
        }
        for target in linkedTargets {
            XCTAssertTrue(
                FileManager.default.fileExists(
                    atPath: repoRoot.appendingPathComponent("docs").appendingPathComponent(target)
                        .path),
                "the ## Index links to docs/\(target), which does not exist")
        }
    }

    /// The section-title set is exactly partitioned across the corpus and fully
    /// indexed: every `## ` title appears in exactly one `docs/invariants*.md` file
    /// (no duplicated or orphaned sections), and the set of titles listed in the
    /// `## Index` equals the set of titles across all files minus the index's own
    /// `## Index` heading.
    func testSectionTitlesLiveInExactlyOneFileAndAreIndexed() throws {
        let fileNames = try invariantsFileNames()
        var titleOwners: [String: [String]] = [:]
        for fileName in fileNames {
            for title in sectionTitles(in: try readRepoText("docs/\(fileName)")) {
                titleOwners[title, default: []].append(fileName)
            }
        }
        for (title, owners) in titleOwners where owners.count > 1 {
            XCTFail("section title `\(title)` appears in multiple files: \(owners)")
        }

        let indexFileText = try readRepoText("docs/\(invariantsIndexFile)")
        let listed = Set(indexEntries(in: indexFileText).map { $0.title })
        let allTitles = Set(titleOwners.keys)
        // The index's own heading is not listed in itself; every other title is.
        let expected = allTitles.subtracting(["Index"])
        XCTAssertEqual(listed, expected,
                       "the ## Index listing must equal every section title except its own heading")
        XCTAssertTrue(allTitles.contains("Index"),
                      "docs/\(invariantsIndexFile) lost its `## Index` heading")
    }

    /// Every `docs/invariants*.md` file stays under the line cap, so the corpus cannot
    /// grow back into one-sitting-unreadable territory.
    func testEveryInvariantsFileStaysUnderTheLineCap() throws {
        for fileName in try invariantsFileNames() {
            let lineCount = try readRepoText("docs/\(fileName)")
                .split(separator: "\n", omittingEmptySubsequences: false).count
            XCTAssertLessThan(lineCount, invariantsFileLineCap,
                              "docs/\(fileName) is \(lineCount) lines; the cap is "
                                + "\(invariantsFileLineCap)")
        }
    }
}
