// IosAppDocIndexTests.swift — Pins the repo's "What is where" index
// (`docs/ios-app.md`) to the docs tree it maps: every shipped `docs/*.md`
// file must be listed by the index, and every path-like token the index
// cites in backticks must resolve to a file in the tree. A doc added
// without an index bullet, or a rename/move of a cited path, fails
// `swift test` naming the doc and the drifted path, instead of leaving a
// human navigating the repo by a stale map while `swift test` stays green.
// The invariants corpus (`docs/invariants*.md`) is auto-indexed by
// `docs/invariants.md` and pinned by `InvariantsIndexTests`, so it is
// outside this index's scope; the index file itself is not required to
// self-cite. This pin is about the index doc, outside the invariants
// corpus's subsystem scope, so no invariants file changes with it (the
// repo's pin-test convention, the `StoreDocGroundingTests` precedent).

import XCTest

final class IosAppDocIndexTests: XCTestCase {

    /// Test A, index completeness: every `docs/*.md` file except the
    /// invariants corpus and the index itself must appear in the index's
    /// text as `docs/<name>.md`. A new doc added without a bullet fails
    /// here, naming the index and the missing path.
    func testEveryShippedDocIsListedInTheIndex() throws {
        let index = try readRepoText("docs/ios-app.md")
        let contents = try FileManager.default.contentsOfDirectory(
            at: repoRoot.appendingPathComponent("docs"),
            includingPropertiesForKeys: nil)
        var missing: [String] = []
        for url in contents where url.pathExtension == "md" {
            let name = url.lastPathComponent
            // The invariants corpus is auto-indexed by `docs/invariants.md`
            // and pinned by `InvariantsIndexTests` — outside this index's
            // scope; the index file itself need not self-cite.
            if name == "ios-app.md" || name.hasPrefix("invariants") { continue }
            if !index.contains("docs/\(name)") {
                missing.append("docs/\(name)")
            }
        }
        missing.sort()
        XCTAssertTrue(missing.isEmpty,
            "docs/ios-app.md's index omits shipped docs: \(missing). "
            + "Add a bullet for each (or, for the invariants corpus, none — "
            + "it is indexed by docs/invariants.md).")
    }

    /// Test B, cited paths exist: every backtick-quoted token in the index
    /// that reads as a repo path — contains `/`, ends in `.swift`, `.plist`,
    /// or `.md`, and carries no whitespace (command tokens like
    /// `swift Tools/make_app_icon.swift` are instructions, not bare path
    /// citations) — must resolve to an existing file relative to the repo
    /// root. Catches a rename or move of any path the index cites.
    func testCitedPathsExist() throws {
        let index = try readRepoText("docs/ios-app.md")
        var missing: [String] = []
        for token in Set(backtickTokens(in: index)) where isPathCitation(token) {
            let url = repoRoot.appendingPathComponent(token)
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
                  !isDir.boolValue else {
                missing.append(token)
                continue
            }
        }
        missing.sort()
        XCTAssertTrue(missing.isEmpty,
            "docs/ios-app.md cites paths that do not exist in the tree: "
            + "\(missing). Update the index to the renamed/moved paths.")
    }

    /// The backtick-quoted spans of a text: splitting on the backtick
    /// character, the odd-indexed segments are the ones inside quotes
    /// (the `M5RunbookGroundingTests` extraction precedent).
    private func backtickTokens(in text: String) -> [String] {
        text.components(separatedBy: "`")
            .enumerated()
            .filter { !$0.offset.isMultiple(of: 2) }
            .map(\.element)
    }

    /// A token reads as a repo-path citation when it contains `/`, ends in
    /// one of the pinned extensions, and is a single path — a token with
    /// whitespace is a command or prose, not a bare path.
    private func isPathCitation(_ token: String) -> Bool {
        guard token.contains("/"), !token.contains(where: { $0.isWhitespace }) else {
            return false
        }
        return [".swift", ".plist", ".md"].contains { token.hasSuffix($0) }
    }
}
