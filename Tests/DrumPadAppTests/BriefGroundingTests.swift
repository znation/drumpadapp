// BriefGroundingTests.swift — Pins BRIEF.md's permission constraint against
// the manifest the app actually ships: the Constraints section must carry the
// exact privacy-clean contract line, and the permission families that line
// names must be exactly the families `DrumPad/Info.plist` declares with
// `*UsageDescription` keys — no declared family unnamed, no named family
// absent from the plist. BRIEF.md was the only top-level doc no test read;
// the 2026-12-11 permission widening (microphone-only → microphone +
// Bluetooth) landed in both files, but nothing stopped BRIEF.md from drifting
// from the manifest again — the same drift class the StoreListing and
// PrivacyPolicy grounding tests exist to stop. The tests read BRIEF.md and
// Info.plist only — never the README brief block, which is pinned separately
// and must not make this pin depend on a pending user-side edit.

import Foundation
import XCTest

final class BriefGroundingTests: XCTestCase {
    /// The repo-root-relative path of the project brief.
    private let briefPath = "BRIEF.md"

    /// The repo-root-relative path of the shipping app manifest.
    private let manifestPath = "DrumPad/Info.plist"

    /// The exact contract line BRIEF.md's Constraints section must contain.
    private let contractLine =
        "- Privacy-clean: App Store label \"Data Not Collected\"; "
        + "Microphone and Bluetooth are the only permissions."

    /// Each `*UsageDescription` key the manifest may declare, mapped to the
    /// permission-family word BRIEF.md must use when naming it. A key absent
    /// from this map is drift the map must answer, not a silent pass.
    private let familyByKey: [String: String] = [
        "NSMicrophoneUsageDescription": "Microphone",
        "NSBluetoothAlwaysUsageDescription": "Bluetooth",
    ]

    /// Permission-family words a drifted BRIEF.md line might name that this
    /// app does not declare. Each named family must have a declared key, so
    /// the check runs over this list; a family outside it that somehow
    /// appears in the line is caught by the exact-contract-line test.
    private let knownFamilies = ["Microphone", "Bluetooth", "Camera", "Location"]

    /// The permission sentence of BRIEF.md's Constraints section — the line
    /// stating which permissions the app uses. Fails if the contract line is
    /// gone, so both tests share one locator failure.
    private func permissionLine() throws -> String {
        let brief = try readRepoText(briefPath)
        let line = brief.split(separator: "\n")
            .map(String.init)
            .first { $0.contains("are the only permissions") }
        XCTAssertNotNil(
            line,
            "\(briefPath) must state the permission contract in a line "
            + "ending \"are the only permissions\"; expected exactly:\n\(contractLine)")
        return try XCTUnwrap(line)
    }

    func testBriefNamesTheOnlyPermissions() throws {
        let brief = try readRepoText(briefPath)
        XCTAssertTrue(
            brief.contains(contractLine),
            "\(briefPath)'s Constraints section must contain the exact "
            + "contract line:\n\(contractLine)")
    }

    func testBriefPermissionsMatchShippedManifest() throws {
        let info = try loadPlist(manifestPath)
        let usageKeys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        let line = try permissionLine()

        // Every declared key must be mapped, and its family must be named.
        for key in usageKeys.sorted() {
            guard let family = familyByKey[key] else {
                XCTFail(
                    "\(manifestPath) declares \(key), which the family map "
                    + "does not cover; add its permission family to "
                    + "familyByKey and name it in \(briefPath)'s contract line")
                continue
            }
            XCTAssertTrue(
                line.contains(family),
                "\(manifestPath) declares \(family) (\(key)) but "
                + "\(briefPath)'s permission line does not name it: "
                + "'\(line)'")
        }

        // Every family the line names must be declared — no extra permission.
        for family in knownFamilies where line.contains(family) {
            let declared = usageKeys.contains { key in
                familyByKey[key] == family
            }
            XCTAssertTrue(
                declared,
                "\(briefPath)'s permission line names \(family) but "
                + "\(manifestPath) declares no \(family) UsageDescription "
                + "key; found \(usageKeys.sorted())")
        }
    }
}
