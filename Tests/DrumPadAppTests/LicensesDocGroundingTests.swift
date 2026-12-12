// LicensesDocGroundingTests.swift — Pins the provenance record
// `docs/licenses.md` to the code it describes: every backtick-quoted file
// path the doc cites must exist at the repo root, the §3 import-allowlist
// and the §1 audio-extension command the doc quotes must agree with
// `SourceImportManifestTests.allowedModules` and
// `LicenseBaggageTests.audioExtensions` in both directions, and each
// (cited file, anchor) pairing must resolve in both directions (the anchor
// still lives in the cited file AND the doc still cites that file). A test
// edit that changes an allowlist or extension set without correcting the
// doc — or a rename of any file the record cites — fails here, naming the
// doc and the drifted set or citation, so the one document an App Store
// reviewer or future contributor is told to check is corrected in the same
// change. This pin is about the provenance record doc, outside the
// invariants corpus's subsystem scope, so no invariants file changes with
// it (the repo's pin-test convention); same repo-root precedent as
// `StoreScreenshotsGroundingTests` via `RepoRootTestSupport`. Deliberately
// not pinned: the §2 regeneration commands' exact spelling beyond path
// existence, the §5 symbol citations `RecordingSession`/
// `VoicePool.setOverride` (symbol-name pins across Sources are
// `InvariantMethodCitationTests`'s lane, and the doc cites them without
// paths), the §6 future-rule prose, and the header's "Verified against
// main" date (a dated claim, not a resolvable one).

import XCTest
import Foundation

final class LicensesDocGroundingTests: XCTestCase {

    /// Test A — every backtick-quoted word in the doc that contains a `/`
    /// and ends in `.swift`, `.md`, `.plist`, or `.xcprivacy` must resolve
    /// to an existing file relative to the repo root. Catches a move or
    /// rename of any file the provenance record cites by path. Words
    /// without a `/` (`Package.swift`, `PLAN.md`) and extension-less words
    /// (`swift` in "swift Tools/make_app_icon.swift") are skipped per the
    /// rule.
    func testCitedPathsExist() throws {
        let doc = try readRepoText("docs/licenses.md")
        // Backtick-delimited segments: odd indices are the spans between
        // pairs of backticks (the `StoreScreenshotsGroundingTests`
        // precedent).
        var citedPaths: [String] = []
        for (index, segment) in doc.components(separatedBy: "`").enumerated()
        where index % 2 == 1 {
            for word in segment.split(whereSeparator: { $0.isWhitespace }) {
                let token = String(word)
                if token.contains("/")
                    && (token.hasSuffix(".swift") || token.hasSuffix(".md")
                        || token.hasSuffix(".plist")
                        || token.hasSuffix(".xcprivacy")) {
                    citedPaths.append(token)
                }
            }
        }
        XCTAssertFalse(
            citedPaths.isEmpty,
            """
            docs/licenses.md cites no backtick-quoted .swift, .md, .plist, \
            or .xcprivacy paths — the citation format the pin checks changed; \
            correct the test.
            """)
        for path in citedPaths {
            let url = repoRoot.appendingPathComponent(path)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path),
                """
                docs/licenses.md cites \(path), which does not exist at the \
                repo root — the file was renamed or moved; correct the \
                provenance record to cite its successor.
                """)
        }
    }

    /// The doc's current §3 Expected module list, as a hardcoded table:
    /// the modules the doc says appear besides `import DrumPadCore`.
    /// Verified against the doc at main's tip 2026-12-11.
    private static let docExpectedModules: Set<String> = [
        "AVFoundation", "CoreBluetooth", "CoreHaptics", "CoreMIDI",
        "Foundation", "SwiftUI", "UIKit", "os",
    ]

    /// Parses the doc's §3 "Expected (besides ...)" list: the words between
    /// the list's colon and the "— no third-party" dash, de-punctuated.
    /// Returns nil when the doc no longer carries that sentence, so the
    /// caller fails naming the changed contract rather than silently
    /// matching nothing.
    private func parsedExpectedModules(in doc: String) -> Set<String>? {
        guard let colonRange = doc.range(
                of: "Expected (besides `import DrumPadCore`):"),
              let dashRange = doc.range(of: "— no third-party",
                                        range: colonRange.upperBound..<doc.endIndex)
        else { return nil }
        let listText = doc[colonRange.upperBound..<dashRange.lowerBound]
        var names: Set<String> = []
        for rawWord in listText.split(whereSeparator: { !$0.isLetter && !$0.isNumber }) {
            let word = String(rawWord)
            if word != "and" && !word.isEmpty { names.insert(word) }
        }
        return names.isEmpty ? nil : names
    }

    /// Test B — the §3 import-allowlist agreement, both directions: the
    /// doc's Expected list must equal the hardcoded table AND
    /// table ∪ {DrumPadCore} must equal `SourceImportManifestTests
    /// .allowedModules`, so editing either the test's allowlist or the doc's
    /// list without the other fails, naming the doc and §3. Each table name
    /// must also appear in the doc's text.
    func testImportAllowlistAgreesWithDocSection3() throws {
        let doc = try readRepoText("docs/licenses.md")
        guard let docModules = parsedExpectedModules(in: doc) else {
            XCTFail(
                """
                docs/licenses.md §3 no longer carries the "Expected \
                (besides `import DrumPadCore`): ... — no third-party module" \
                list this test pins; if the allowlist presentation changed, \
                correct the test to match the new contract.
                """)
            return
        }
        XCTAssertEqual(
            docModules, Self.docExpectedModules,
            """
            docs/licenses.md §3's Expected list (\(docModules.sorted())) has \
            drifted from the pinned table \
            (\(Self.docExpectedModules.sorted())) — update the table in this \
            test and docs/licenses.md §3 together, and keep \
            SourceImportManifestTests.allowedModules in step.
            """)
        XCTAssertEqual(
            Self.docExpectedModules.union(["DrumPadCore"]),
            SourceImportManifestTests.allowedModules,
            """
            docs/licenses.md §3's Expected list plus `DrumPadCore` must be \
            exactly SourceImportManifestTests.allowedModules; the two sets \
            drifted — update the allowlist and docs/licenses.md §3 together.
            """)
        for name in Self.docExpectedModules {
            XCTAssertTrue(
                doc.contains(name),
                """
                docs/licenses.md no longer mentions the module \(name) that \
                SourceImportManifestTests.allowedModules permits — the doc's \
                §3 was edited to drop it; restore the citation or correct \
                the test.
                """)
        }
    }

    /// The doc's current §1 audio-extension set, as a hardcoded table: the
    /// extensions the doc's quoted `git ls-files | grep -Ei ...` command
    /// matches. Verified against the doc and `LicenseBaggageTests
    /// .audioExtensions` at main's tip 2026-12-11.
    private static let docAudioExtensions: Set<String> =
        ["wav", "aif", "aiff", "mp3", "m4a", "flac", "ogg", "aac"]

    /// The doc's quoted verification command's ERE, spelled exactly: the
    /// quoted command is itself the contract, so both sides must move
    /// together.
    private static let docAudioERE = "\\.(wav|aif|aiff|mp3|m4a|flac|ogg|aac)$"

    /// Test C — the §1 audio-extension agreement: the hardcoded extension
    /// table must equal `LicenseBaggageTests.audioExtensions` AND the doc
    /// must still quote the exact ERE. Extending the code's set without the
    /// doc, or editing the doc's ERE without the code, fails naming the
    /// doc's §1 command.
    func testAudioExtensionsAgreeWithDocSection1() throws {
        let doc = try readRepoText("docs/licenses.md")
        XCTAssertEqual(
            Self.docAudioExtensions, LicenseBaggageTests.audioExtensions,
            """
            docs/licenses.md §1's audio-extension set (\
            \(Self.docAudioExtensions.sorted())) has drifted from \
            LicenseBaggageTests.audioExtensions (\
            \(LicenseBaggageTests.audioExtensions.sorted())) — update both \
            together, including the doc's quoted grep command.
            """)
        XCTAssertTrue(
            doc.contains(Self.docAudioERE),
            """
            docs/licenses.md §1 no longer quotes the verification command \
            containing \(Self.docAudioERE) — the doc's ERE was edited or \
            the command removed; restore the command or correct the test to \
            the new contract, keeping LicenseBaggageTests.audioExtensions \
            in step.
            """)
    }

    /// Test D — the (cited file, anchor) table: for each pair, the anchor
    /// must be a substring of the cited file's text AND the cited path must
    /// be a substring of the doc's text. Both directions, so a mechanism
    /// removal inside a cited file fails and so does deleting or
    /// re-pointing the doc's citation.
    func testCitedFileAnchorsResolveBothDirections() throws {
        let doc = try readRepoText("docs/licenses.md")
        for (file, anchor) in anchorTable() {
            let fileText = try readRepoText(file)
            XCTAssertTrue(
                fileText.contains(anchor),
                """
                docs/licenses.md grounds a claim in \(file)'s \(anchor), but \
                that file no longer contains \(anchor) — the mechanism was \
                renamed or removed; correct the provenance record to cite \
                its successor.
                """)
            XCTAssertTrue(
                doc.contains(file),
                """
                docs/licenses.md no longer cites \(file), the source the \
                \(anchor) claim names — the doc's citation was deleted or \
                re-pointed; restore it or correct the test.
                """)
        }
    }

    /// The pairing table, verified resolving at main's tip 2026-12-11:
    /// `gearshape` is the SF Symbol §3 names in `RootView.swift`,
    /// `CoreBluetooth` is the import §3 attributes to `BluetoothStatus.swift`,
    /// and `CaseIterable` backs the `KitSound.allCases` catalog claim in §1.
    private func anchorTable() -> [(file: String, anchor: String)] {
        [
            ("Sources/DrumPadApp/RootView.swift", "gearshape"),
            ("Sources/DrumPadApp/BluetoothStatus.swift", "CoreBluetooth"),
            ("Sources/DrumPadCore/KitSound.swift", "CaseIterable"),
        ]
    }
}
