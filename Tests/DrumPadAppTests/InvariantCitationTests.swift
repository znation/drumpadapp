// InvariantCitationTests.swift — Pins the invariants corpus's two test-citation
// families so the docs' test pins cannot rot silently. `docs/invariants*.md`
// cites tests by name — every behavior's "Pinned by:" names a
// `Tests/…swift` path (plain text in parentheses, backticks optional) and a
// backtick-quoted `test*` symbol. `TestTreePolicyTests.testEveryCitedTestsFileExists`
// already pins the `…Tests.swift` base-name form anywhere in the corpus; this
// file adds what that base-name pin cannot see: the full cited path must exist
// at exactly the cited directory (a moved test file fails even though its base
// name still exists somewhere under `Tests/`), and every backtick-quoted
// `test[A-Z]…` symbol citation must resolve to a `func`/`let`/`var` definition
// under `Sources/` or `Tests/` (the `let`/`var` arm keeps the two non-function
// citations — `testSweepEnded` in `AccessibilityAnnouncer.swift`,
// `testSweepInterval` in `AppState.swift` — green). A rename, move, or
// deletion of any cited test file or function fails the suite naming the
// invariants file, the line, and the dead citation.

import Foundation
import XCTest

final class InvariantCitationTests: XCTestCase {

    // MARK: - Parsers and resolvers (unit-tested on inline samples)

    /// One citation parsed out of an invariants doc: the 1-based line it
    /// starts on, and the citation text.
    private struct Citation {
        let line: Int
        let citation: String
    }

    /// Every `Tests/…swift` path token in `text`, backticks optional: the
    /// corpus writes most path citations as plain text in parentheses
    /// (`(Tests/DrumPadCoreTests/RemapPersistenceTests.swift)`), a few inside
    /// backticks. Tokens must sit on one line — the one citation split across
    /// a line break (docs/invariants-app-layer.md's `(Tests/DrumPadAppTests/` +
    /// `GrownUpsSheetWordingTests.swift)`) is pinned by its base name through
    /// `TestTreePolicyTests.testEveryCitedTestsFileExists`.
    private func parsePathCitations(in text: String) throws -> [Citation] {
        let pattern = try NSRegularExpression(pattern: "Tests/[A-Za-z0-9_/.]+\\.swift")
        return try citations(in: text, pattern: pattern, captureGroup: nil)
    }

    /// Every backtick-quoted `test[A-Z]…` symbol token in `text`. The grammar
    /// is deliberately tight — the whole token between the backticks must be
    /// the symbol — because every symbol citation in the corpus today has
    /// exactly that form; a token with trailing content (`` `testFoo()` ``)
    /// or a lowercase `test`-prefixed word (`testable`, `testSweepInterval`
    /// as prose) is not a citation and is left to the reader.
    private func parseSymbolCitations(in text: String) throws -> [Citation] {
        let pattern = try NSRegularExpression(pattern: "`(test[A-Z][A-Za-z0-9]*)`")
        return try citations(in: text, pattern: pattern, captureGroup: 1)
    }

    /// The matches of `pattern` in `text` as citations: the capture group (or
    /// the whole match when `captureGroup` is nil) is the citation, and the
    /// line is the 1-based count of lines before the match's start.
    private func citations(in text: String, pattern: NSRegularExpression,
                           captureGroup: Int?) throws -> [Citation] {
        let nsText = text as NSString
        return pattern.matches(in: text, range: NSRange(location: 0, length: nsText.length))
            .map { match in
                let range = captureGroup.map { match.range(at: $0) } ?? match.range
                let line = nsText.substring(to: match.range.location)
                    .components(separatedBy: "\n").count
                return Citation(line: line, citation: nsText.substring(with: range))
            }
    }

    /// The symbol names `contents` defines as `func name(`, `let name`, or
    /// `var name`. One extraction regex covers all three declaration forms:
    /// the keyword, whitespace, then the identifier with a non-identifier
    /// character after it — so `func testAlpha(` resolves `testAlpha` (the
    /// `(` is the boundary) while `let testAlphaBar` does not resolve a
    /// citation of `testAlpha`. This inverts the manifest-tests' per-citation
    /// substring scan into a definition set, so each cited symbol is one set
    /// lookup instead of one scan of every source file.
    private func definedSymbolNames(in contents: String) throws -> Set<String> {
        let pattern = try NSRegularExpression(
            pattern: "\\b(?:func|let|var)\\s+([A-Za-z_][A-Za-z0-9_]*)(?![A-Za-z0-9_])")
        let nsContents = contents as NSString
        var names: Set<String> = []
        for match in pattern.matches(in: contents,
                                     range: NSRange(location: 0, length: nsContents.length)) {
            names.insert(nsContents.substring(with: match.range(at: 1)))
        }
        return names
    }

    /// Anti-vacuity: a corpus scan that finds zero citations means the parsers
    /// broke, not that the docs are clean — the corpus test fails on a false
    /// result instead of passing silently.
    static func citationScanIsMeaningful(pathCount: Int, symbolCount: Int) -> Bool {
        pathCount > 0 && symbolCount > 0
    }

    /// Scan one document: parse both citation families, resolve every
    /// citation through the injected resolvers, and report each dead citation
    /// as "<docName>:<line> cites …" — the shape
    /// `TestTreePolicyTests.testEveryCitedTestsFileExists` uses — alongside
    /// the citation counts the anti-vacuity guard keys on.
    private func scanCitations(
        in text: String, docName: String,
        pathExists: (String) -> Bool,
        symbolDefined: (String) -> Bool
    ) throws -> (violations: [String], pathCount: Int, symbolCount: Int) {
        var violations: [String] = []
        let paths = try parsePathCitations(in: text)
        let symbols = try parseSymbolCitations(in: text)
        for path in paths where !pathExists(path.citation) {
            violations.append("\(docName):\(path.line) cites \(path.citation)")
        }
        for symbol in symbols where !symbolDefined(symbol.citation) {
            violations.append("\(docName):\(symbol.line) cites \(symbol.citation)")
        }
        return (violations, paths.count, symbols.count)
    }

    // MARK: - Parser unit tests (inline samples, never the real docs)

    func testPathParserExtractsBacktickedAndPlainCitationsWithLineNumbers() throws {
        let sample = """
        intro line
        `Tests/DrumPadAppTests/AppStateTests.swift`
        pinned by (Tests/DrumPadCoreTests/RemapPersistenceTests.swift) and prose
        Tests/Three/NotASwiftFile
        """
        let citations = try parsePathCitations(in: sample)
        XCTAssertEqual(citations.map(\.citation),
                       ["Tests/DrumPadAppTests/AppStateTests.swift",
                        "Tests/DrumPadCoreTests/RemapPersistenceTests.swift"])
        XCTAssertEqual(citations.map(\.line), [2, 3])
    }

    func testSymbolParserExtractsWholeBacktickedTestTokensOnly() throws {
        let sample = "`testAlpha` and `testBeta` plus `testable`, `test()`, "
            + "`testFoo()` and `Tests/DrumPadAppTests/MIDILinkTests.swift`"
        let citations = try parseSymbolCitations(in: sample)
        XCTAssertEqual(citations.map(\.citation), ["testAlpha", "testBeta"])
    }

    func testDefinitionsResolveFuncLetAndVarButNotLongerNames() throws {
        XCTAssertTrue(try definedSymbolNames(in: "func testAlpha(a: Int) {}")
            .contains("testAlpha"))
        XCTAssertTrue(try definedSymbolNames(in: "let testSweepEnded = 0")
            .contains("testSweepEnded"))
        XCTAssertTrue(try definedSymbolNames(in: "var testGamma = 1")
            .contains("testGamma"))
        XCTAssertFalse(try definedSymbolNames(in: "let testAlphaBar = 0")
            .contains("testAlpha"))
        XCTAssertFalse(try definedSymbolNames(in: "func testAlphaBar() {}")
            .contains("testAlpha"))
        XCTAssertFalse(try definedSymbolNames(in: "testAlpha() // call site, no keyword")
            .contains("testAlpha"))
    }

    func testMissingPathCitationFailsLoudlyNamingFileLineAndPath() throws {
        // The resolver is injected, so the sample path's on-disk existence is
        // irrelevant: the resolver reports every path missing, and the
        // violation must name the citation.
        let result = try scanCitations(
            in: "pinned by\n(Tests/DrumPadAppTests/AppStateTests.swift).",
            docName: "invariants-sample.md",
            pathExists: { _ in false },
            symbolDefined: { _ in false })
        XCTAssertEqual(result.violations,
                       ["invariants-sample.md:2 cites Tests/DrumPadAppTests/AppStateTests.swift"])
        XCTAssertEqual(result.pathCount, 1)
    }

    func testRenamedFunctionCitationFailsLoudlyNamingFileLineAndSymbol() throws {
        let result = try scanCitations(
            in: "Pinned by `testOldName` (Tests/DrumPadAppTests/AppStateTests.swift).",
            docName: "invariants-sample.md",
            pathExists: { _ in true },
            symbolDefined: { _ in false })
        XCTAssertEqual(result.violations,
                       ["invariants-sample.md:1 cites testOldName"])
        XCTAssertEqual(result.symbolCount, 1)
    }

    func testLiveCitationsPassClean() throws {
        let result = try scanCitations(
            in: "`testLive` (Tests/DrumPadAppTests/RootViewStatusTests.swift).",
            docName: "invariants-sample.md",
            pathExists: { $0 == "Tests/DrumPadAppTests/RootViewStatusTests.swift" },
            symbolDefined: { $0 == "testLive" })
        XCTAssertTrue(result.violations.isEmpty)
        XCTAssertEqual(result.pathCount, 1)
        XCTAssertEqual(result.symbolCount, 1)
    }

    func testEmptyCorpusSampleFailsAntiVacuity() throws {
        let result = try scanCitations(
            in: "", docName: "empty.md",
            pathExists: { _ in true }, symbolDefined: { _ in true })
        XCTAssertEqual(result.pathCount, 0)
        XCTAssertEqual(result.symbolCount, 0)
        XCTAssertFalse(InvariantCitationTests.citationScanIsMeaningful(
            pathCount: result.pathCount, symbolCount: result.symbolCount))
        XCTAssertTrue(InvariantCitationTests.citationScanIsMeaningful(
            pathCount: 1, symbolCount: 1))
    }

    // MARK: - The real corpus

    /// Every `Tests/…swift` path token cited in `docs/invariants*.md` exists
    /// on disk at exactly the cited path, and every backtick-quoted `test*`
    /// symbol citation resolves to a `func`/`let`/`var` definition under
    /// `Sources/` or `Tests/`. The anti-vacuity guard fails the test on a
    /// zero-citation corpus, so a broken parser cannot pass silently; the
    /// failure message names the invariants file, the line, and the dead
    /// citation for every violation.
    func testEveryCitedTestsPathAndSymbolStillExists() throws {
        let definitions = try definedSymbolsUnderSourcesAndTests()
        var violations: [String] = []
        var pathCount = 0
        var symbolCount = 0
        for docURL in try invariantsDocURLs() {
            let text = try String(contentsOf: docURL, encoding: .utf8)
            let result = try scanCitations(
                in: text, docName: docURL.lastPathComponent,
                pathExists: { FileManager.default.fileExists(
                    atPath: repoRoot.appendingPathComponent($0).path) },
                symbolDefined: { definitions.contains($0) })
            violations += result.violations
            pathCount += result.pathCount
            symbolCount += result.symbolCount
        }
        XCTAssertTrue(
            InvariantCitationTests.citationScanIsMeaningful(
                pathCount: pathCount, symbolCount: symbolCount),
            "citation parsers found \(pathCount) path and \(symbolCount) symbol "
                + "citations across docs/invariants*.md — a zero count means the "
                + "parsers broke, not that the docs are clean")
        XCTAssertTrue(violations.isEmpty,
                      "invariant docs cite tests that do not exist: "
                        + violations.joined(separator: "; "))
        print("invariant citation scan: \(pathCount) path citations, "
            + "\(symbolCount) symbol citations, \(violations.count) dead")
    }

    /// The union of every symbol defined as `func`/`let`/`var` under
    /// `Sources/` and `Tests/` — the resolution set for the corpus's symbol
    /// citations, built once by reading each Swift file a single time.
    private func definedSymbolsUnderSourcesAndTests() throws -> Set<String> {
        var names: Set<String> = []
        for dir in ["Sources", "Tests"] {
            let root = repoRoot.appendingPathComponent(dir)
            guard let enumerator = FileManager.default.enumerator(
                    at: root, includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]) else { continue }
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                names.formUnion(try definedSymbolNames(
                    in: try String(contentsOf: url, encoding: .utf8)))
            }
        }
        XCTAssertFalse(names.isEmpty, "no Swift sources found under Sources/ or Tests/")
        return names
    }

    /// The checked-in `docs/invariants*.md` file URLs, sorted — the same
    /// enumeration `TestTreePolicyTests` and `InvariantsIndexTests` use, so a
    /// new per-subsystem file is picked up without a list to drift.
    private func invariantsDocURLs() throws -> [URL] {
        let docsDir = repoRoot.appendingPathComponent("docs")
        return try FileManager.default.contentsOfDirectory(
            at: docsDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("invariants")
                        && $0.lastPathComponent.hasSuffix(".md") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
