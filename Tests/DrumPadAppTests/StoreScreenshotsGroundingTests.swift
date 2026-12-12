// StoreScreenshotsGroundingTests.swift — Pins the App Store screenshots
// capture runbook `docs/store-screenshots.md` to the code it cites: every
// backtick-quoted file path in the doc must exist at the repo root, every
// (cited file, anchor) pairing must resolve in both directions (the anchor
// still lives in the file AND the doc still cites that file), and the
// doc's "leads with the two landscape orientations" claim must match
// `DrumPad/Info.plist`'s shipped `UISupportedInterfaceOrientations~ipad`
// order. A rename, move, anchor removal, or orientation reorder that would
// send the user on capture day to source that no longer renders the shot
// fails here, naming the doc and the drifted citation or key. This pin is
// about the runbook doc, outside the invariants corpus's subsystem scope,
// so no invariants file changes with it (the repo's pin-test convention);
// same repo-root precedent as `StoreDocGroundingTests` via
// `RepoRootTestSupport`. Shot selection and order stay the user's call and
// are deliberately not pinned, nor are pixel dimensions (the doc refuses to
// hardcode them), the `xcrun simctl` command, or `docs/store-listing.md`'s
// contents (a user-edit DRAFT — only its path is pinned, by Test A).

import XCTest
import Foundation

final class StoreScreenshotsGroundingTests: XCTestCase {

    /// Collapses every whitespace run to a single space: the doc wraps
    /// lines mid-citation, so a citation split across lines still matches
    /// the file path it names.
    private func normalized(_ text: String) -> String {
        text.components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Parses a repo-root plist as a top-level dictionary (the
    /// `ShippingManifestTests.loadPlist` precedent, local to this file).
    private func loadPlist(_ relativePath: String) throws -> [String: Any] {
        let url = repoRoot.appendingPathComponent(relativePath)
        let data = try Data(contentsOf: url)
        var format = PropertyListSerialization.PropertyListFormat.xml
        let object = try PropertyListSerialization.propertyList(
            from: data, options: [], format: &format)
        guard let dict = object as? [String: Any] else {
            XCTFail("\(relativePath) must parse as a top-level plist dictionary")
            return [:]
        }
        return dict
    }

    /// Test A — every backtick-quoted token in the doc that contains a `/`
    /// and ends in `.swift`, `.plist`, or `.md` must resolve to an existing
    /// file relative to the repo root. Catches a move or rename of any
    /// cited file (including `docs/store-listing.md`, whose existence the
    /// corrected doc now cites by path).
    func testCitedPathsExist() throws {
        let doc = try readRepoText("docs/store-screenshots.md")
        // Backtick-delimited segments: odd indices are the spans between
        // pairs of backticks (the `StoreDocGroundingTests` precedent).
        var citedPaths: [String] = []
        for (index, segment) in doc.components(separatedBy: "`").enumerated()
        where index % 2 == 1 {
            let token = segment.trimmingCharacters(in: .whitespacesAndNewlines)
            if token.contains("/")
                && (token.hasSuffix(".swift") || token.hasSuffix(".plist")
                    || token.hasSuffix(".md")) {
                citedPaths.append(token)
            }
        }
        XCTAssertFalse(
            citedPaths.isEmpty,
            """
            docs/store-screenshots.md cites no backtick-quoted .swift, \
            .plist, or .md paths — the citation format the pin checks \
            changed; correct the test.
            """)
        for path in citedPaths {
            let url = repoRoot.appendingPathComponent(path)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path),
                """
                docs/store-screenshots.md cites \(path), which does not \
                exist at the repo root — the file was renamed or moved; \
                correct the runbook to cite its successor.
                """)
        }
    }

    /// Test B — the (cited file, anchor) table: for each pair, the anchor
    /// must be a substring of the cited file's text AND the cited path must
    /// be a substring of the doc's whitespace-normalized text. Both
    /// directions, so a rename inside a file fails and so does deleting or
    /// re-pointing the doc's `Source:` line.
    func testEntryAnchorsResolveBothDirections() throws {
        let doc = normalized(try readRepoText("docs/store-screenshots.md"))
        for (file, anchor) in anchorTable() {
            let fileText = try readRepoText(file)
            XCTAssertTrue(
                fileText.contains(anchor),
                """
                docs/store-screenshots.md grounds an entry in \
                \(file)'s \(anchor), but that file no longer contains \
                \(anchor) — the mechanism was renamed or removed; correct \
                the runbook to cite its successor.
                """)
            XCTAssertTrue(
                doc.contains(file),
                """
                docs/store-screenshots.md no longer cites \(file), the \
                source the \(anchor) entry names — the doc's `Source:` line \
                was deleted or re-pointed; correct the runbook.
                """)
        }
    }

    /// The pairing table, verified resolving at main's tip 2026-12-11. The
    /// doc's entry 1 cites `RootView.swift` for `RootView.statusText`, whose
    /// definition lives in `RootViewWording.swift` (an `extension RootView`);
    /// the anchor `statusText` is deliberately the bare call-site name that
    /// appears literally in `RootView.swift`, the file the entry names as
    /// what renders the screen.
    private func anchorTable() -> [(file: String, anchor: String)] {
        [
            ("Sources/DrumPadApp/RootView.swift", "statusText"),
            ("Sources/DrumPadApp/RootView.swift", "Session-recording marker"),
            ("Sources/DrumPadApp/GrownUpsSheet.swift", "Remap"),
            ("Sources/DrumPadApp/GrownUpsSheet.swift", "Master volume"),
            ("Sources/DrumPadApp/GrownUpsSheet.swift", "Sounds"),
            ("Sources/DrumPadCore/GridSessionState.swift", "defaultFlashDurationSeconds"),
            ("Sources/DrumPadApp/RootView.swift", "flashingPads"),
            ("Sources/DrumPadApp/RecordingGesture.swift", "captureArmed"),
            ("Sources/DrumPadApp/BluetoothStatus.swift", "blocker"),
            ("Sources/DrumPadApp/RootView.swift", "HowToConnectView"),
        ]
    }

    /// Test C — the doc claims `DrumPad/Info.plist`'s
    /// `UISupportedInterfaceOrientations~ipad` leads with the two landscape
    /// orientations; a reorder (e.g. Portrait first) fails naming the doc's
    /// claim and the drifted key.
    func testOrientationClaimMatchesInfoPlist() throws {
        let doc = try readRepoText("docs/store-screenshots.md")
        XCTAssertTrue(
            doc.contains("leads with"),
            """
            docs/store-screenshots.md no longer makes the "leads with" \
            orientation claim this test pins; if the runbook's orientation \
            guidance changed, correct the test to match the new claim.
            """)
        let info = try loadPlist("DrumPad/Info.plist")
        let orientations = info["UISupportedInterfaceOrientations~ipad"]
            as? [String] ?? []
        XCTAssertEqual(
            Array(orientations.prefix(2)),
            ["UIInterfaceOrientationLandscapeLeft",
             "UIInterfaceOrientationLandscapeRight"],
            """
            docs/store-screenshots.md tells the user to capture in landscape \
            because DrumPad/Info.plist's \
            UISupportedInterfaceOrientations~ipad leads with \
            UIInterfaceOrientationLandscapeLeft/UIInterfaceOrientationLandscapeRight, \
            but that key now reads \(orientations) — the orientation order \
            drifted; correct the runbook or the plist.
            """)
    }
}
