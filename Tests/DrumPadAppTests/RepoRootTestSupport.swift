// RepoRootTestSupport.swift — the repo-root locator shared by the text-pin
// test files that read checked-in repo files at test time (`Package.swift`,
// the CI workflow, the `Tools/` asset generators, the shipping manifests
// and the plist-reading grounding pins, the Sources import allowlist). The walk-up from `#filePath` was a private
// copy inside each of those files; it lives here once so the depth cannot
// drift apart. Also hosts `normalized(_:)` (whitespace-collapsing for
// grounding-test substring matches) and `loadPlist(_:)` (plist parse guard).
// Every consumer sits in `Tests/DrumPadAppTests/`, so this
// file's own `#filePath` anchors the same root for all of them.

import Foundation
import XCTest

/// Repo root, found by walking up from this file:
/// `<root>/Tests/DrumPadAppTests/RepoRootTestSupport.swift`.
let repoRoot: URL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // Tests/DrumPadAppTests
    .deletingLastPathComponent() // Tests
    .deletingLastPathComponent() // repo root

/// Reads a checked-in text file at `relativePath` (repo-root-relative) as
/// UTF-8. A missing or unreadable file throws, so each consumer's `try`
/// surfaces the failure naming the file. The manifest/script/workflow
/// text-pin loaders each used to anchor `repoRoot` and spell the UTF-8
/// encoding themselves; the read lives here once, so root-anchoring and
/// encoding cannot drift apart between files.
func readRepoText(_ relativePath: String) throws -> String {
    try String(contentsOf: repoRoot.appendingPathComponent(relativePath),
               encoding: .utf8)
}

/// Reads a checked-in text file at `relativePath` (repo-root-relative),
/// reporting a missing or unreadable file as a test failure that names
/// `label` and the path, and returning empty text so the caller's pins fail
/// loudly instead of surfacing a raw read error. The Xcode-project and CI-
/// workflow pin files each carried a private copy of this guard; it lives
/// here once so the failure wording cannot drift apart between them. The
/// default `file`/`line` evaluate at the call site, so failures report at the
/// calling loader, not inside the helper.
func readRepoTextOrXCTFail(
    _ relativePath: String,
    label: String,
    file: StaticString = #filePath,
    line: UInt = #line
) -> String {
    guard let text = try? readRepoText(relativePath) else {
        XCTFail("\(label): \(relativePath) must exist and be readable UTF-8 text; "
            + "it is missing or unreadable under the repo root",
            file: file, line: line)
        return ""
    }
    return text
}

/// Parses a checked-in plist at `relativePath` (repo-root-relative) into a
/// top-level dictionary. A file that fails to parse is drift too, so the
/// failure names the manifest rather than surfacing a raw parse error. The
/// shipping-manifest, store-screenshot, and privacy-policy pin files each
/// used to carry a private copy of this loader; it lives here once, so the
/// parse and the failure wording cannot drift apart between them.
func loadPlist(_ relativePath: String) throws -> [String: Any] {
    let data = try Data(
        contentsOf: repoRoot.appendingPathComponent(relativePath))
    var format = PropertyListSerialization.PropertyListFormat.xml
    let object = try PropertyListSerialization.propertyList(
        from: data, options: [], format: &format)
    guard let dict = object as? [String: Any] else {
        XCTFail("\(relativePath) must parse as a top-level plist dictionary")
        return [:]
    }
    return dict
}

/// The checked-in `docs/invariants*.md` file URLs, sorted by name —
/// enumerated from `docs/` so a new per-subsystem invariants file is picked
/// up without a list to drift. The citation, method-citation, and
/// test-tree-policy pins each carried a private copy of this enumeration;
/// it lives here once so the filter and the sort order cannot drift apart.
/// `InvariantsIndexTests` deliberately keeps its own name-based variant
/// (it pins link names, not URLs) — do not merge the two.
func invariantsDocURLs() throws -> [URL] {
    let docsDir = repoRoot.appendingPathComponent("docs")
    return try FileManager.default.contentsOfDirectory(
        at: docsDir, includingPropertiesForKeys: nil)
        .filter { $0.lastPathComponent.hasPrefix("invariants")
                    && $0.lastPathComponent.hasSuffix(".md") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
}

/// Whitespace-normalizes a text: splits on whitespace/newline boundaries,
/// drops empty segments, and joins with single spaces. The M5-runbook and
/// store-screenshot pin files use it for their doc-vs-code substring matches
/// so line-wrap or indentation differences do not cause false failures; each
/// used to carry a private copy, and it lives here once so the normalization
/// cannot drift apart between the two. `StoreDocGroundingTests` deliberately
/// keeps its own private near-variant that also unescapes the docs' escaped
/// quotes (`\"`) — the two must not be merged: this shared one does not
/// unescape.
func normalized(_ text: String) -> String {
    text.components(separatedBy: .whitespacesAndNewlines)
        .filter { !$0.isEmpty }
        .joined(separator: " ")
}

/// Extracts the backtick-quoted spans of a text: splitting on the backtick
/// character, the odd-indexed segments are the ones inside quotes. The
/// doc-grounding pin files (`LicensesDocGroundingTests`,
/// `M5RunbookGroundingTests`, `StoreDocGroundingTests`,
/// `StoreScreenshotsGroundingTests`, `IosAppDocIndexTests`) each used to
/// spell this parse out per cited-path filter; the extraction lives here
/// once so the quoted-span convention cannot drift apart between the pins.
/// The caller owns the per-doc citation filter and failure wording.
func backtickTokens(in text: String) -> [String] {
    text.components(separatedBy: "`")
        .enumerated()
        .filter { !$0.offset.isMultiple(of: 2) }
        .map(\.element)
}

/// Asserts `relativePath` exists at the repo root, failing with `message`.
/// The doc-grounding pin files (`LicensesDocGroundingTests`,
/// `M5RunbookGroundingTests`, `StoreDocGroundingTests`,
/// `StoreScreenshotsGroundingTests`) each used to anchor `repoRoot` and spell
/// the `fileExists` check per cited path; the existence check lives here once,
/// so the anchoring cannot drift from the pins' meaning. The caller owns the
/// failure wording (each pin names its own doc and remedy).
func assertRepoFileExists(_ relativePath: String, _ message: String) {
    XCTAssertTrue(
        FileManager.default.fileExists(
            atPath: repoRoot.appendingPathComponent(relativePath).path),
        message)
}

/// Shared tail of the cited-path grounding pins: fails when the collected
/// citation list is empty (naming `emptyMessage`), then asserts every cited
/// path exists via `assertRepoFileExists`, failing with `pathMessage(path)`.
/// The four cited-path pins (`StoreDocGroundingTests`,
/// `M5RunbookGroundingTests`, `LicensesDocGroundingTests`,
/// `StoreScreenshotsGroundingTests`) each carried a copy of the guard and
/// existence loop; the tail lives here once so a pin cannot lose the
/// non-empty assertion or drift in how it walks the list. The caller owns
/// the citation filter (each doc's citation format differs) and both failure
/// messages.
func assertCitedPathsExist(
    _ citedPaths: [String],
    emptyMessage: String,
    pathMessage: (String) -> String
) {
    XCTAssertFalse(citedPaths.isEmpty, emptyMessage)
    for path in citedPaths {
        assertRepoFileExists(path, pathMessage(path))
    }
}

/// Pins a grounding doc's (cited file, anchor) table in both directions:
/// every anchor must still be a substring of its cited file (a rename inside
/// the file fails) AND the doc must still cite every cited path (deleting or
/// re-pointing a citation fails). `docPath` names the doc in failure messages;
/// `groundsKind` is the noun for what the doc grounds ("claim" / "entry").
/// The caller decides whether `docText` is raw or `normalized(...)` text.
/// The default `file`/`line` evaluate at the call site, so failures report at
/// the calling test, not inside the helper. The licenses-doc and
/// store-screenshots pins each carried a private copy of this loop; it lives
/// here once so the both-directions semantics cannot drift apart.
func assertAnchorTableResolvesBothDirections(
    docPath: String,
    docText: String,
    groundsKind: String,
    table: [(file: String, anchor: String)],
    file: StaticString = #filePath,
    line: UInt = #line
) throws {
    for (citedFile, anchor) in table {
        let fileText = try readRepoText(citedFile)
        XCTAssertTrue(
            fileText.contains(anchor),
            """
            \(docPath) grounds a \(groundsKind) in \(citedFile)'s \(anchor), \
            but that file no longer contains \(anchor) — the mechanism was \
            renamed or removed; correct the doc to cite its successor.
            """,
            file: file, line: line)
        XCTAssertTrue(
            docText.contains(citedFile),
            """
            \(docPath) no longer cites \(citedFile), the source the \
            \(anchor) \(groundsKind) names — the doc's citation was deleted \
            or re-pointed; restore it or correct the doc.
            """,
            file: file, line: line)
    }
}

/// Counts the lines of a checked-in file's text: the number of `\n` characters,
/// plus one more when the text ends in an unfinished last line. The trailing
/// newline that terminates a file is not a line of its own, so a 700-line file
/// counts as 700 — the line-cap guards (`SourceSizePolicyTests`,
/// `InvariantsIndexTests`) measure the lines a human sees, not an off-by-one
/// inflated count. Empty text counts as 0.
func lineCount(of text: String) -> Int {
    if text.isEmpty { return 0 }
    return text.split(separator: "\n", omittingEmptySubsequences: false).count
        - (text.hasSuffix("\n") ? 1 : 0)
}
