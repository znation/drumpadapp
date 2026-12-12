// StoreListingGroundingTests.swift — Pins the checkable arithmetic in the
// App Store listing draft `docs/store-listing.md`: every backtick-quoted
// field candidate that carries a "(N characters)" annotation in the App
// name / Subtitle / Keywords sections must (a) actually contain N
// characters, and (b) stay within the per-field limit the doc itself
// states on its "Apple's limit:" lines (read from the doc, not
// hardcoded, so a limit edit in the doc propagates to the check). A
// candidate edited without its count — or pasted over the stated Apple
// limit — fails here, naming the candidate, the stated count, and the
// actual count, because otherwise `swift test` stays green while the
// user walks into App Store Connect with a field the store rejects.
// The pin covers arithmetic only, never wording: the doc is a user-edit
// DRAFT and its copy is deliberately unpinned, so a legitimate reword
// that keeps every stated count and limit true passes. This is a
// `docs/` store-copy pin, outside the invariants corpus's subsystem
// scope (the `StoreDocGroundingTests` / `StoreScreenshotsGroundingTests`
// precedent), so no invariants file changes with it.

import XCTest

final class StoreListingGroundingTests: XCTestCase {

    /// One annotated candidate parsed from the doc.
    private struct Candidate {
        let section: String
        let text: String
        let statedCount: Int
        let line: Int
    }

    /// The three field sections the doc offers candidates for, keyed by
    /// their `## ` heading text.
    private static let sections = ["App name", "Subtitle", "Keywords"]

    /// Test — every "(N characters)"-annotated candidate in the App name /
    /// Subtitle / Keywords sections matches its stated count and stays
    /// within the limit the doc states for its field.
    func testAnnotatedCandidatesMatchStatedCountsAndLimits() throws {
        let doc = try readRepoText("docs/store-listing.md")
        let lines = doc.components(separatedBy: "\n")
        let limitPattern = compiled("Apple's limit: ([0-9]+) characters")
        let candidatePattern =
            compiled("`([^`]+)` \\(([0-9]+) characters\\)")

        // A field's stated limit, from the doc's own "Apple's limit:"
        // lines, so a limit edit in the doc propagates to the check.
        var limits: [String: Int] = [:]
        var section: String?
        var candidates: [Candidate] = []
        for (index, line) in lines.enumerated() {
            if line.hasPrefix("## ") {
                section = String(line.dropFirst(3))
                    .trimmingCharacters(in: .whitespaces)
            }
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            if let current = section, limits[current] == nil,
                let limit = limitPattern.firstMatch(in: line, range: range),
                let countRange = limit.range(at: 1)
                    .range(in: line) {
                limits[current] = Int(line[countRange])
            }
            guard let current = section,
                Self.sections.contains(current) else { continue }
            for match in candidatePattern.matches(in: line, range: range) {
                guard let textRange = match.range(at: 1).range(in: line),
                    let countRange = match.range(at: 2).range(in: line),
                    let stated = Int(line[countRange]) else { continue }
                candidates.append(Candidate(
                    section: current, text: String(line[textRange]),
                    statedCount: stated, line: index + 1))
            }
        }

        // Format guard: every field section must still carry at least one
        // annotated candidate, or the pin silently stops covering the doc.
        for name in Self.sections {
            XCTAssertTrue(
                candidates.contains { $0.section == name },
                """
                docs/store-listing.md's "\(name)" section carries no \
                backtick-quoted candidate annotated "(N characters)" — the \
                annotation format the pin checks changed; correct the test.
                """)
        }

        // (a) Each candidate's actual count equals its stated count, and
        // (b) stays within the limit the doc states for its field.
        for candidate in candidates {
            let actual = candidate.text.count
            XCTAssertEqual(
                actual, candidate.statedCount,
                """
                docs/store-listing.md line \(candidate.line): the candidate \
                "\(candidate.text)" in "\(candidate.section)" is stated as \
                \(candidate.statedCount) characters but is actually \(actual) \
                characters — update the "(N characters)" annotation.
                """)
            guard let limit = limits[candidate.section] else {
                XCTFail(
                    """
                    docs/store-listing.md's "\(candidate.section)" section \
                    states no "Apple's limit: N characters" line, so the \
                    candidate "\(candidate.text)" cannot be checked against \
                    its field limit.
                    """)
                continue
            }
            XCTAssertLessThanOrEqual(
                actual, limit,
                """
                docs/store-listing.md line \(candidate.line): the candidate \
                "\(candidate.text)" in "\(candidate.section)" is \(actual) \
                characters, over the \(limit)-character limit the doc's own \
                "Apple's limit:" line states for that field — the store \
                would reject it.
                """)
        }
    }

    // MARK: - Helpers

    /// Compiles `pattern`; the doc is small and these tests run rarely,
    /// so caching NSRegularExpressions is not worth it.
    private func compiled(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }
}

extension NSRange {
    /// The `Range<String.Index>` this range denotes in `text`, or nil
    /// when the range is not aligned with `text`'s indexing.
    func range(in text: String) -> Range<String.Index>? {
        Range(self, in: text)
    }
}
