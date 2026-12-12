// StoreDocGroundingTests.swift — Pins the App Store submission kit's two
// user-facing documents to the code they quote and cite:
// `docs/support-page.md` quotes live UI wording (the Bluetooth-blocker
// rows, the stale-remap row, the mic privacy promise, the status line's
// discovery text, "Start remap") and `docs/app-review-notes.md` cites
// shipped grounding files. A wording edit or rename that invalidates either
// document fails here, naming the doc and the quote or path that drifted,
// instead of leaving stale copy to paste into App Store Connect or a hosted
// Support page. This pin is about `docs/` store copies, outside the
// invariants corpus's subsystem scope, so no invariants file changes with
// it (the repo's pin-test convention). Same repo-root precedent as
// `TestTreePolicyTests`' citation scan via `RepoRootTestSupport`.

import XCTest
@testable import DrumPadApp

@MainActor
final class StoreDocGroundingTests: XCTestCase {

    /// Normalizes text before comparing a doc's quote against a static's
    /// output: maps the docs' escaped quotes (`\"`) to plain `"` (the
    /// support page writes them inside its quoted bullets) and collapses
    /// every whitespace run to a single space (the docs wrap lines
    /// mid-quote; the wording statics join across concatenated literals).
    private func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\\\"", with: "\"")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// The quote table: a snippet the support page quotes, the static that
    /// produces it, and the static's name for the failure message. Each
    /// snippet must resolve in BOTH the normalized `docs/support-page.md`
    /// text AND the normalized static output — a one-direction check would
    /// pass off a wording-only edit, which is the drift this pin catches.
    private func quoteTable() throws -> [(snippet: String, output: String, producer: String)] {
        // The MainActor-isolated statics bind to locals first: an
        // XCTAssertEqual autoclosure stays nonisolated across the XCTest
        // module boundary, so referencing a MainActor static inside it is a
        // Swift-6 error even from an isolated test method (the
        // `PrivacyPromiseWordingTests` precedent).
        let denied = GrownUpsSheet.bluetoothBlockerRow(.denied) ?? ""
        let poweredOff = GrownUpsSheet.bluetoothBlockerRow(.poweredOff) ?? ""
        let stale = GrownUpsSheet.staleRemapRow(remapLooksStale: true) ?? ""
        let micPrompt = RootView.micPromptMessage
        let listening = RootView.statusText(connection: .disconnected,
                                            isMapped: false,
                                            observedCount: 0)
        let startRemap = GrownUpsSheet.remapRowTitle(learningPad: nil)
        let degradedAudio = RootView.degradedAudioNote(audioDegraded: true) ?? ""
        return [
            ("Bluetooth is off for DrumPad. Turn it on in the Settings app (Settings → DrumPad)",
             denied, "GrownUpsSheet.bluetoothBlockerRow(.denied)"),
            ("then close and reopen this sheet",
             denied, "GrownUpsSheet.bluetoothBlockerRow(.denied)"),
            ("Bluetooth is off on this iPad. Turn Bluetooth on",
             poweredOff, "GrownUpsSheet.bluetoothBlockerRow(.poweredOff)"),
            ("then close and reopen this sheet",
             poweredOff, "GrownUpsSheet.bluetoothBlockerRow(.poweredOff)"),
            ("Strikes aren't sounding — the remap may not match the controller's current preset or bank. Hold \\\"Reset remap\\\" to rebuild it, then strike every pad once.",
             stale, "GrownUpsSheet.staleRemapRow(remapLooksStale: true)"),
            ("Nothing is saved or shared.",
             micPrompt, "RootView.micPromptMessage"),
            ("Listening for pads…",
             listening, "RootView.statusText(connection: .disconnected, isMapped: false, observedCount: 0)"),
            ("Start remap",
             startRemap, "GrownUpsSheet.remapRowTitle(learningPad: nil)"),
            ("Audio unavailable — pads are silent; retrying on the next foreground return",
             degradedAudio, "RootView.degradedAudioNote(audioDegraded: true)"),
        ]
    }

    /// Every quote `docs/support-page.md` makes of the shipping wording must
    /// still resolve in the static that produces it AND in the doc itself;
    /// drift on either side fails naming the doc, the snippet, and the
    /// static.
    func testSupportPageQuotesMatchShippingWording() throws {
        let supportPage = normalized(try readRepoText("docs/support-page.md"))
        for entry in try quoteTable() {
            let snippet = normalized(entry.snippet)
            let output = normalized(entry.output)
            XCTAssertTrue(
                supportPage.contains(snippet),
                """
                docs/support-page.md no longer quotes: "\(entry.snippet)" \
                — the quoted wording or the doc itself drifted; correct the \
                doc to match the app.
                """)
            XCTAssertTrue(
                output.contains(snippet),
                """
                \(entry.producer) no longer produces the wording \
                docs/support-page.md quotes: "\(entry.snippet)" — the static \
                drifted; correct the doc to match the shipped string.
                """)
        }
    }

    /// Every `Sources/…swift` path and `DrumPad/Info.plist` that
    /// `docs/app-review-notes.md` cites in backticks must exist at the repo
    /// root, and the one symbol the doc attributes to a named file
    /// (`.onTapGesture` in `RootView.swift`) must still be in that file —
    /// a rename or removal fails naming the cited path.
    func testReviewNotesCiteExistingFiles() throws {
        let notes = try readRepoText("docs/app-review-notes.md")
        // Backtick-delimited segments: odd indices are the spans between
        // pairs of backticks.
        var citedPaths: [String] = []
        for (index, segment) in notes.components(separatedBy: "`").enumerated()
        where index % 2 == 1 {
            if (segment.hasPrefix("Sources/") && segment.hasSuffix(".swift"))
                || segment == "DrumPad/Info.plist" {
                citedPaths.append(segment)
            }
        }
        XCTAssertFalse(
            citedPaths.isEmpty,
            "docs/app-review-notes.md cites no Sources/…swift or DrumPad/Info.plist paths — the citation format the pin checks changed.")
        for path in citedPaths {
            let url = repoRoot.appendingPathComponent(path)
            XCTAssertTrue(
                FileManager.default.fileExists(atPath: url.path),
                """
                docs/app-review-notes.md cites \(path), which does not exist \
                at the repo root — the file was renamed or removed; correct \
                the notes to cite its successor.
                """)
        }
        let rootView = try readRepoText("Sources/DrumPadApp/RootView.swift")
        XCTAssertTrue(
            rootView.contains("onTapGesture"),
            """
            docs/app-review-notes.md grounds tap-to-strike in \
            `Sources/DrumPadApp/RootView.swift`'s `.onTapGesture`, but that \
            file no longer contains `onTapGesture` — the tap gesture moved \
            or was renamed; correct the notes.
            """)
    }
}
