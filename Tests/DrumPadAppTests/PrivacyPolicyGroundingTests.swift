// PrivacyPolicyGroundingTests.swift — Pins docs/privacy-policy.md, the hosted
// privacy policy draft App Store Connect reads, against what the app ships:
// the mic-notice sentence the policy quotes (tracking
// `RootView.micPromptMessage`) and the required-reason API pairs in
// `DrumPad/PrivacyInfo.xcprivacy`. The code-side wording is already exact-pinned
// by `PrivacyPromiseWordingTests` and the manifest's shape by
// `ShippingManifestTests`, but neither reads the doc — a wording change that
// updates the code-side pin, or a manifest pair added or removed without
// tripping the presence checks, would leave the hosted policy silently false
// while `swift test` stays green. This pin is about the `docs/` policy draft,
// outside the invariants corpus's subsystem scope, so no invariants file
// documents it — the repo's pin-test convention (see `M0LogFormatAgreementTests`,
// `StoreDocGroundingTests`).

import Foundation
import XCTest
@testable import DrumPadApp

@MainActor
final class PrivacyPolicyGroundingTests: XCTestCase {
    /// The mic-notice sentence the policy quotes verbatim from the shipped
    /// mic prompt.
    private let micNoticeQuote = "Nothing is saved or shared."

    /// The repo-root-relative path of the hosted policy draft.
    private let policyPath = "docs/privacy-policy.md"

    /// The heading that opens the policy's required-reason section — the last
    /// section of the doc, so §4 runs from this heading to end of file.
    private let section4Heading = "## 4. Required-reason API uses"

    /// The doc wording each manifest category is described under in §4. A
    /// manifest category missing from this map is drift the map (and the doc)
    /// must answer, not a silent pass.
    private let categoryDocWording: [String: String] = [
        "NSPrivacyAccessedAPICategoryUserDefaults": "UserDefaults",
        "NSPrivacyAccessedAPICategorySystemBootTime": "System uptime",
    ]

    /// Reads a checked-in repo text file and collapses every whitespace run to
    /// a single space: the policy wraps lines mid-sentence, so substring pins
    /// must match across the wraps. The doc's quotes are plain ASCII, so no
    /// quote-character mapping is needed.
    private func normalizedText(_ relativePath: String) throws -> String {
        try readRepoText(relativePath)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// Parses a checked-in plist at `relativePath` into a top-level dictionary
    /// (the `ShippingManifestTests.loadPlist` precedent; that loader is private
    /// there, so this file keeps its own). A file that fails to parse is drift
    /// too, so the failure names the manifest.
    private func loadPlist(_ relativePath: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repoRoot.appendingPathComponent(relativePath))
        var format = PropertyListSerialization.PropertyListFormat.xml
        let object = try PropertyListSerialization.propertyList(
            from: data, options: [], format: &format)
        guard let dict = object as? [String: Any] else {
            XCTFail("\(relativePath) must parse as a top-level plist dictionary")
            return [:]
        }
        return dict
    }

    /// The manifest's required-reason declarations as (category, reasons)
    /// pairs, from `NSPrivacyAccessedAPITypes`.
    private func manifestRequiredReasonPairs() throws -> [(category: String, reasons: [String])] {
        let dict = try loadPlist("DrumPad/PrivacyInfo.xcprivacy")
        let types = dict["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
        return types.map { entry in
            (category: entry["NSPrivacyAccessedAPIType"] as? String ?? "<missing category>",
             reasons: entry["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? [])
        }
    }

    /// The Apple required-reason codes (shape `XXXX.9`, e.g. `CA92.1`)
    /// appearing in `text`.
    private func reasonCodes(in text: String) throws -> Set<String> {
        let regex = try NSRegularExpression(pattern: "[0-9A-Z]{4}\\.[0-9]")
        let range = NSRange(text.startIndex..., in: text)
        return Set(regex.matches(in: text, range: range).compactMap { match in
            guard let matched = Range(match.range, in: text) else { return nil }
            return String(text[matched])
        })
    }

    /// The policy's §2 mic-permission bullet quotes the shipped mic prompt's
    /// promise. The both-directions form matters: a wording change that
    /// updates `PrivacyPromiseWordingTests`' code-side pin but leaves the doc
    /// quote stale fails here, and so does a doc edit the shipped prompt no
    /// longer supports.
    func testMicNoticeQuoteMatchesShippedPrompt() throws {
        let message = RootView.micPromptMessage // bind the MainActor static first
        let policy = try normalizedText(policyPath)
        XCTAssertTrue(
            message.contains(micNoticeQuote),
            "The shipped mic prompt no longer says \"\(micNoticeQuote)\" — "
                + "\(policyPath) quotes it and would be false.")
        XCTAssertTrue(
            policy.contains(micNoticeQuote),
            "\(policyPath) must keep quoting the mic-notice promise "
                + "\"\(micNoticeQuote)\" verbatim; the hosted policy and the "
                + "shipped prompt disagree.")
    }

    /// The policy's §4 required-reason section must agree with the shipped
    /// manifest in both directions: every reason code the manifest declares is
    /// listed in §4 (a manifest pair the policy misses fails), every code §4
    /// lists is declared in the manifest (a stale policy code fails), and each
    /// manifest category appears in §4 under its doc wording.
    func testRequiredReasonSectionMatchesManifest() throws {
        let policy = try normalizedText(policyPath)
        guard let headingRange = policy.range(of: section4Heading) else {
            XCTFail("\(policyPath) no longer has a \"\(section4Heading)\" section "
                + "for the privacy manifest to agree with.")
            return
        }
        let section4 = String(policy[headingRange.upperBound...])

        let pairs = try manifestRequiredReasonPairs()
        let manifestReasons = Set(pairs.flatMap(\.reasons))
        let docCodes = try reasonCodes(in: section4)

        let missing = manifestReasons.subtracting(docCodes).sorted()
        let stale = docCodes.subtracting(manifestReasons).sorted()
        XCTAssertTrue(
            stale.isEmpty,
            "\(policyPath) §4 lists required-reason code(s) the manifest does not "
                + "declare — correct the policy or "
                + "DrumPad/PrivacyInfo.xcprivacy: \(stale.joined(separator: ", "))")
        XCTAssertTrue(
            missing.isEmpty,
            "DrumPad/PrivacyInfo.xcprivacy declares required-reason code(s) "
                + "\(policyPath) §4 does not list — the hosted policy is stale: "
                + "\(missing.joined(separator: ", "))")

        for category in pairs.map(\.category).sorted() {
            guard let wording = categoryDocWording[category] else {
                XCTFail("The manifest declares category \(category), which "
                    + "\(policyPath) §4 does not describe — add its doc wording to "
                    + "this test's category map, or correct the manifest.")
                continue
            }
            XCTAssertTrue(
                section4.contains(wording),
                "\(policyPath) §4 no longer describes the manifest category "
                    + "\(category) as \"\(wording)\".")
        }
    }
}
