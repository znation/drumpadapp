// InvariantMethodCitationTests.swift — Pins the invariants corpus's
// method-call-form citations: a backtick-quoted token whose content starts
// with an optional `Type.` prefix, a lowercase name, and `(` (e.g.
// `sync()`, `AppState.strike(pad:velocity:)`, `KitAssignmentError.incomplete(count:)`)
// cites a method or enum case that must still have a `func <name>(` or
// `case <name>` declaration under `Sources/` or `Tests/`. A rename, move,
// or deletion of a cited method fails here — the docs' method-level
// guarantees stop being able to rot silently. The parser is unit-tested
// against inline samples, never the real docs; the doc scan is the
// anti-rot pin. `TestTreePolicyTests.testEveryCitedTestsFileExists` pins
// the neighboring `*Tests.swift` file-citation family; this file pins the
// method-call family nothing else covered.

import Foundation
import XCTest

/// One method-call-form citation found in a doc: the bare method name
/// (the `Type.` prefix, when present, is not resolved — only the name is)
/// and the 1-based line the token appears on.
struct MethodCitation {
    let name: String
    let line: Int
}

/// The stdlib/system APIs the corpus cites in prose that have no in-repo
/// declaration. Verified 2026-12-11 by scan: exactly these five names
/// among all cited method names resolve to nothing under `Sources/` or
/// `Tests/`. A *new* stdlib citation fails the suite loudly — add it here
/// deliberately (with its API named) or fix the citation.
let stdlibMethodCitationExclusions: Set<String> = [
    "max",       // Swift standard library — `Sequence.max()`
    "double",    // Foundation — `UserDefaults.double(forKey:)`
    "read",      // system stream API — `read(into:)`
    "setActive", // AVFoundation — `AVAudioSession.setActive(_:withOptions:)`
    "activate",  // AVFoundation — `AVAudioSession.activate(options:completionHandler:)`
    "source",    // CoreMIDI C API — `MIDIEndpointGetSource`-family prose
]

final class InvariantMethodCitationTests: XCTestCase {

    // MARK: - Parser

    /// Extracts every method-form citation from `text`: a backtick-quoted
    /// token whose content *starts with* `([A-Z][A-Za-z0-9_]*\.)?[a-z]
    /// [A-Za-z0-9_]*\(`. Content after the closing paren (e.g.
    /// `` `HapticsStore.load() ?? true` ``) is allowed and ignored. The
    /// `Type.` prefix is captured but not resolved; only the bare name is.
    func extractMethodCitations(in text: String) -> [MethodCitation] {
        let pattern = "`(?:[A-Z][A-Za-z0-9_]*\\.)?([a-z][A-Za-z0-9_]*)\\("
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsText = text as NSString
        var citations: [MethodCitation] = []
        for match in regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
            let line = nsText.substring(to: match.range.location)
                .components(separatedBy: "\n").count
            citations.append(MethodCitation(name: nsText.substring(with: match.range(at: 1)),
                                             line: line))
        }
        return citations
    }

    /// The citations among `citations` that resolve to neither an
    /// in-repo declaration nor a stdlib exclusion. A name resolves when
    /// `declaredNames` contains it.
    func missingCitations(_ citations: [MethodCitation], declaredNames: Set<String>) -> [MethodCitation] {
        citations.filter { !declaredNames.contains($0.name)
            && !stdlibMethodCitationExclusions.contains($0.name) }
    }

    /// Every name declared as `func <name>(` or `case <name>` in any
    /// `.swift` file under `rootPath` (recursive). The `case` arm is
    /// required: `KitAssignmentError.incomplete(count:)` is declared
    /// `case incomplete(count: Int)` in `Sources/DrumPadCore/KitAssignment.swift`.
    func declaredNamesUnder(_ rootPath: String) throws -> Set<String> {
        var names: Set<String> = []
        let funcPattern = try NSRegularExpression(pattern: "\\bfunc ([a-z][A-Za-z0-9_]*)\\(")
        let casePattern = try NSRegularExpression(pattern: "\\bcase ([a-z][A-Za-z0-9_]*)")
        guard let enumerator = FileManager.default.enumerator(
                at: URL(fileURLWithPath: rootPath), includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]) else { return names }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            let nsText = text as NSString
            let range = NSRange(location: 0, length: nsText.length)
            for match in funcPattern.matches(in: text, range: range) {
                names.insert(nsText.substring(with: match.range(at: 1)))
            }
            for match in casePattern.matches(in: text, range: range) {
                names.insert(nsText.substring(with: match.range(at: 1)))
            }
        }
        return names
    }

    // MARK: - Parser unit tests (inline samples, never the real docs)

    func testParserExtractsPrefixedAndBareNames() {
        let citations = extractMethodCitations(in: """
        Call `sync()` first.
        Then `AppState.strike(pad:velocity:)` and the error `KitAssignmentError.incomplete(count:)`.
        A path `Docs/Thing.swift` is not a citation, nor is `.hidden` or `CamelCase()`.
        """)
        XCTAssertEqual(citations.map(\.name), ["sync", "strike", "incomplete"])
        XCTAssertEqual(citations.map(\.line), [1, 2, 2])
    }

    func testParserKeepsTrailingContentAfterClosingParen() {
        // `load() ?? true` — content after the closing paren is allowed,
        // and the token is still a citation, not skipped.
        let citations = extractMethodCitations(in: "The flag is `HapticsStore.load() ?? true` here.")
        XCTAssertEqual(citations.map(\.name), ["load"])
    }

    func testRenamedMethodFailsNamingTheCitation() {
        // A rename in Sources/ leaves the doc citing `strikeAt(_:)`, which
        // no longer has a declaration: the missing list must name it.
        let citations = extractMethodCitations(in: "Use `strikeAt(_:)` to hit a pad.")
        let declared: Set<String> = ["strike"] // renamed away from strikeAt
        let missing = missingCitations(citations, declaredNames: declared)
        XCTAssertEqual(missing.count, 1)
        XCTAssertEqual(missing.first?.name, "strikeAt")
    }

    func testStdlibExcludedSamplePasses() {
        let citations = extractMethodCitations(in: "Take the `max()` of the values stored via `double(forKey:)`.")
        XCTAssertTrue(missingCitations(citations, declaredNames: []).isEmpty)
    }

    func testCaseArmResolvesEnumCitations() {
        let citations = extractMethodCitations(in: "`KitAssignmentError.incomplete(count:)` marks a partial kit.")
        XCTAssertTrue(missingCitations(citations, declaredNames: ["incomplete"]).isEmpty)
    }

    // MARK: - Anti-vacuity + the real-docs pin

    func testEveryCitedMethodExists() throws {
        var declared: Set<String> = []
        for dir in ["Sources", "Tests"] {
            declared.formUnion(try declaredNamesUnder(repoRoot.appendingPathComponent(dir).path))
        }
        let docsDir = repoRoot.appendingPathComponent("docs")
        let docURLs = try FileManager.default.contentsOfDirectory(at: docsDir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("invariants")
                        && $0.lastPathComponent.hasSuffix(".md") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var total = 0
        var missing: [String] = []
        for docURL in docURLs {
            let text = try String(contentsOf: docURL, encoding: .utf8)
            let citations = extractMethodCitations(in: text)
            total += citations.count
            for citation in missingCitations(citations, declaredNames: declared) {
                missing.append("\(docURL.lastPathComponent):\(citation.line) cites \(citation.name)")
            }
        }
        // Anti-vacuity: a broken parser finding zero citations would pass
        // silently; fail loudly and print the counts it saw instead.
        XCTAssertGreaterThan(total, 0,
            "parser found zero method citations across \(docURLs.count) invariants docs — "
                + "the grammar or the scan is broken; check the backtick pattern")
        XCTAssertTrue(missing.isEmpty,
                      "invariants docs cite methods with no declaration under Sources/ or Tests/: "
                        + missing.joined(separator: "; ")
                        + ". Fix the citation, or if it is a stdlib/system API with no in-repo "
                        + "declaration, add it to stdlibMethodCitationExclusions with its API named.")
    }
}
