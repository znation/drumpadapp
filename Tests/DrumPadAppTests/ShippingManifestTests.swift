// ShippingManifestTests.swift — Reads the checked-in shipping manifests
// (`DrumPad/Info.plist`, `DrumPad/PrivacyInfo.xcprivacy`) at test time and
// pins the App Store promises the brief makes, so a drifted manifest fails
// `swift test` instead of surfacing at App Store review (see docs/invariants.md).

import Foundation
import XCTest

/// Pins the shipping manifests against the brief's headline constraints:
/// "Data Not Collected", the permission surface (microphone + Bluetooth MIDI,
/// per the user's 2026-12-11 answer in QUESTIONS.md), and all-orientations.
/// Pure Foundation plist parsing — no UIKit or iOS-only API, so it runs on
/// the macOS test host.
final class ShippingManifestTests: XCTestCase {
    /// Repo root, found by walking up from this test file:
    /// `<root>/Tests/DrumPadAppTests/ShippingManifestTests.swift`.
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/DrumPadAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    /// Parses a checked-in plist at `relativePath` into a top-level dictionary.
    /// A file that fails to parse is drift too, so the failure message names
    /// the manifest rather than surfacing a raw parse error.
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

    /// The permission surface is tiny and named: exactly
    /// `NSMicrophoneUsageDescription` and `NSBluetoothAlwaysUsageDescription`
    /// may exist in `Info.plist` — microphone for recording replacement
    /// sounds, Bluetooth for BLE MIDI pad discovery — and each must carry a
    /// non-empty purpose string. Without the Bluetooth key iOS never prompts
    /// and CoreMIDI surfaces zero BLE endpoints (BUGS.md, 2026-12-11).
    func testPermissionUsageDescriptionKeysPinned() throws {
        let info = try loadPlist("DrumPad/Info.plist")
        let usageKeys = info.keys.filter { $0.hasSuffix("UsageDescription") }
        XCTAssertEqual(
            usageKeys.sorted(),
            ["NSBluetoothAlwaysUsageDescription", "NSMicrophoneUsageDescription"],
            "Permission surface: Info.plist must declare exactly "
                + "NSMicrophoneUsageDescription and NSBluetoothAlwaysUsageDescription "
                + "and no other *UsageDescription key; found \(usageKeys.sorted())")
        for key in ["NSMicrophoneUsageDescription", "NSBluetoothAlwaysUsageDescription"] {
            XCTAssertFalse(
                (info[key] as? String ?? "").isEmpty,
                "Permission surface: \(key) must carry a non-empty usage string")
        }
    }

    /// Export compliance is declared up front: the app uses no encryption
    /// at all (no networking, no crypto), so `ITSAppUsesNonExemptEncryption`
    /// must be present and `false` — App Store Connect then skips the
    /// per-submission encryption question instead of asking it every time.
    func testExportComplianceIsDeclaredNoEncryption() throws {
        let info = try loadPlist("DrumPad/Info.plist")
        guard info.keys.contains("ITSAppUsesNonExemptEncryption") else {
            XCTFail("Export compliance: Info.plist must declare "
                + "ITSAppUsesNonExemptEncryption so App Store Connect can skip "
                + "the per-submission encryption question; the key is absent")
            return
        }
        XCTAssertEqual(
            info["ITSAppUsesNonExemptEncryption"] as? Bool, false,
            "Export compliance: the app uses no encryption (no networking, no "
                + "crypto anywhere in Sources), so ITSAppUsesNonExemptEncryption "
                + "must be false")
    }

    /// All orientations: `UISupportedInterfaceOrientations~ipad` must contain
    /// the four entries — iPad apps are required to support all orientations
    /// (the runtime warns when they do not; App Store review will enforce).
    func testAllOrientations() throws {
        let info = try loadPlist("DrumPad/Info.plist")
        let orientations = Set(info["UISupportedInterfaceOrientations~ipad"] as? [String] ?? [])
        XCTAssertEqual(
            orientations,
            ["UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight",
             "UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown"],
            "All-orientations promise: UISupportedInterfaceOrientations~ipad must be "
                + "exactly the four entries; found \(orientations)")
    }

    /// "Data Not Collected": the privacy manifest declares no tracking
    /// domains, no collected data types, and the two required-reason APIs
    /// the app actually uses (UserDefaults persistence and boot-time
    /// deadlines) with their declared reasons.
    func testNoDataCollectedPrivacyPromises() throws {
        let privacy = try loadPlist("DrumPad/PrivacyInfo.xcprivacy")

        let tracking = privacy["NSPrivacyTrackingDomains"] as? [String]
        XCTAssertEqual(
            tracking, [],
            "Data Not Collected promise: NSPrivacyTrackingDomains must be an empty array; "
                + "found \(tracking ?? [])")
        let collected = privacy["NSPrivacyCollectedDataTypes"] as? [String]
        XCTAssertEqual(
            collected, [],
            "Data Not Collected promise: NSPrivacyCollectedDataTypes must be an empty array; "
                + "found \(collected ?? [])")

        let entries = privacy["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
        func reasons(for apiType: String) -> [String] {
            for entry in entries
            where entry["NSPrivacyAccessedAPIType"] as? String == apiType {
                return entry["NSPrivacyAccessedAPITypeReasons"] as? [String] ?? []
            }
            return []
        }
        XCTAssertTrue(
            reasons(for: "NSPrivacyAccessedAPICategoryUserDefaults").contains("CA92.1"),
            "Required-reason API: the privacy manifest must declare "
                + "NSPrivacyAccessedAPICategoryUserDefaults with reason CA92.1 "
                + "(UserDefaults persistence)")
        XCTAssertTrue(
            reasons(for: "NSPrivacyAccessedAPICategorySystemBootTime").contains("35F9.1"),
            "Required-reason API: the privacy manifest must declare "
                + "NSPrivacyAccessedAPICategorySystemBootTime with reason 35F9.1 "
                + "(boot-time deadlines)")
    }
}
