// RepoRootTestSupportTests.swift — Pins the counting contract of the shared
// `lineCount(of:)` helper the line-cap guards measure files with
// (`SourceSizePolicyTests`, `InvariantsIndexTests`): a file's terminating
// newline is not a line of its own, so a file exactly at a cap passes and
// the failure message names the true line count.

import XCTest

final class RepoRootTestSupportTests: XCTestCase {
    /// Hand-computed contract cases: empty text is 0; a trailing newline does
    /// not add a line; an unfinished last line counts as one; an interior
    /// empty line counts.
    func testLineCountContract() {
        XCTAssertEqual(lineCount(of: ""), 0)
        XCTAssertEqual(lineCount(of: "\n"), 1)
        XCTAssertEqual(lineCount(of: "\n\n"), 2)
        XCTAssertEqual(lineCount(of: "one"), 1)
        XCTAssertEqual(lineCount(of: "one\n"), 1)
        XCTAssertEqual(lineCount(of: "one\ntwo"), 2)
        XCTAssertEqual(lineCount(of: "one\ntwo\n"), 2)
        XCTAssertEqual(lineCount(of: "one\n\ntwo\n"), 3)
    }

    /// Cross-check on a real checked-in file against an independent
    /// computation (newline tally), so the contract holds on real text too.
    func testLineCountMatchesIndependentTallyOnRepoFile() throws {
        let text = try readRepoText("README.md")
        let newlines = text.filter { $0 == "\n" }.count
        let expected = text.hasSuffix("\n") ? newlines : newlines + 1
        XCTAssertEqual(lineCount(of: text), expected)
    }
}
