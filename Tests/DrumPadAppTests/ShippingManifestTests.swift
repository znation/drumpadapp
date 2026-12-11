// ShippingManifestTests.swift — Reads the checked-in shipping manifests
// (`DrumPad/Info.plist`, `DrumPad/PrivacyInfo.xcprivacy`) at test time and
// pins the App Store promises the brief makes, so a drifted manifest fails
// `swift test` instead of surfacing at App Store review (see docs/invariants.md).

import Foundation
import XCTest

/// A required-reason API marker and the privacy-manifest category it belongs
/// to. Fixed table: the markers are the API names Apple's required-reason
/// lists use, matched as substrings of source text. Comment matches are
/// acceptable by design — the guard errs toward over-declaration, which is
/// harmless for the App Store privacy report.
private let requiredReasonMarkers: [(marker: String, category: String)] = [
    ("UserDefaults", "NSPrivacyAccessedAPICategoryUserDefaults"),
    ("systemUptime", "NSPrivacyAccessedAPICategorySystemBootTime"),
    ("creationDateKey", "NSPrivacyAccessedAPICategoryFileTimestamp"),
    ("modificationDateKey", "NSPrivacyAccessedAPICategoryFileTimestamp"),
    ("contentModificationDateKey", "NSPrivacyAccessedAPICategoryFileTimestamp"),
    ("volumeAvailableCapacityKey", "NSPrivacyAccessedAPICategoryDiskSpace"),
    ("volumeAvailableCapacityForImportantUsageKey",
     "NSPrivacyAccessedAPICategoryDiskSpace"),
    ("volumeAvailableCapacityForOpportunisticUsageKey",
     "NSPrivacyAccessedAPICategoryDiskSpace"),
    ("volumeTotalCapacityKey", "NSPrivacyAccessedAPICategoryDiskSpace"),
]

/// One source file's use of a required-reason API whose category
/// `DrumPad/PrivacyInfo.xcprivacy` does not declare.
private struct RequiredReasonViolation {
    let path: String
    let marker: String
    let category: String
}

/// Pure scan: for every file, each marker it contains whose category is not
/// in `declaredCategories` is a violation. No file I/O, so the scan logic is
/// unit-testable without editing sources.
private func requiredReasonViolations(
    files: [(path: String, text: String)],
    declaredCategories: Set<String>,
    markers: [(marker: String, category: String)] = requiredReasonMarkers
) -> [RequiredReasonViolation] {
    var violations: [RequiredReasonViolation] = []
    for file in files {
        for entry in markers where !declaredCategories.contains(entry.category) {
            if file.text.contains(entry.marker) {
                violations.append(RequiredReasonViolation(
                    path: file.path, marker: entry.marker, category: entry.category))
            }
        }
    }
    return violations
}

/// Pins the shipping manifests against the brief's headline constraints:
/// "Data Not Collected", the permission surface (microphone + Bluetooth MIDI,
/// per the user's 2026-12-11 answer in QUESTIONS.md), and all-orientations.
/// Pure Foundation plist parsing — no UIKit or iOS-only API, so it runs on
/// the macOS test host.
final class ShippingManifestTests: XCTestCase {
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

    // MARK: - Required-reason source-usage guard

    /// The manifest's declared required-reason API categories, as a set.
    private func declaredRequiredReasonCategories() throws -> Set<String> {
        let privacy = try loadPlist("DrumPad/PrivacyInfo.xcprivacy")
        let entries = privacy["NSPrivacyAccessedAPITypes"] as? [[String: Any]] ?? []
        return Set(entries.compactMap { $0["NSPrivacyAccessedAPIType"] as? String })
    }

    /// Every `.swift` file under `relativeDir` as (path, text) pairs.
    private func swiftFilesUnder(_ relativeDir: String) throws -> [(path: String, text: String)] {
        let dir = repoRoot.appendingPathComponent(relativeDir)
        guard let enumerator = FileManager.default.enumerator(
            at: dir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            XCTFail("Source-usage guard: cannot enumerate \(relativeDir)")
            return []
        }
        var files: [(path: String, text: String)] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files.append((url.path, try String(contentsOf: url, encoding: .utf8)))
        }
        return files
    }

    /// The docs promise becomes an enforced gate: a source file that uses a
    /// required-reason API whose category the manifest does not declare fails
    /// `swift test` here, naming the file, the marker, and the category to
    /// add — instead of surfacing at App Store review. The scan covers
    /// `Sources/DrumPadApp` and `Sources/DrumPadCore`; test-target code does
    /// not ship, so `Tests/` is out of scope.
    func testRequiredReasonSourceUsageIsDeclaredInManifest() throws {
        var files: [(path: String, text: String)] = []
        for dir in ["Sources/DrumPadApp", "Sources/DrumPadCore"] {
            files += try swiftFilesUnder(dir)
        }
        XCTAssertFalse(files.isEmpty,
            "Source-usage guard: expected .swift files under Sources/")
        let declared = try declaredRequiredReasonCategories()
        let violations = requiredReasonViolations(files: files, declaredCategories: declared)
        let detail = violations
            .map { "\($0.path) uses \($0.marker) — add \($0.category)" }
            .joined(separator: "\n")
        XCTAssertTrue(violations.isEmpty,
            "Required-reason API usage not declared in DrumPad/PrivacyInfo.xcprivacy: "
            + "declare this category (and its Apple reason) in the manifest, "
            + "or remove the usage:\n\(detail)")
    }

    /// Helper detection: a file-timestamp marker against the current
    /// manifest's declared set is a violation naming the category and the
    /// file; a declared-category use in the same file stays quiet.
    func testUndeclaredFileTimestampMarkerReportsViolation() {
        let violations = requiredReasonViolations(
            files: [("Sources/DrumPadCore/Synthetic.swift",
                     "let defaults = UserDefaults(suiteName: \"drumpad\")\n"
                     + "let date = try url.resourceValues(forKeys: [.contentModificationDateKey])")],
            declaredCategories: ["NSPrivacyAccessedAPICategoryUserDefaults",
                                 "NSPrivacyAccessedAPICategorySystemBootTime"])
        XCTAssertEqual(violations.count, 1)
        XCTAssertEqual(violations.first?.category,
            "NSPrivacyAccessedAPICategoryFileTimestamp")
        XCTAssertEqual(violations.first?.marker, "contentModificationDateKey")
        XCTAssertEqual(violations.first?.path, "Sources/DrumPadCore/Synthetic.swift")
    }

    /// Helper gating: a UserDefaults use against a declared set missing that
    /// category is a violation naming `NSPrivacyAccessedAPICategoryUserDefaults`.
    func testUndeclaredUserDefaultsMarkerReportsViolation() {
        let violations = requiredReasonViolations(
            files: [("Sources/DrumPadApp/Synthetic.swift",
                     "let defaults = UserDefaults(suiteName: \"drumpad\")")],
            declaredCategories: ["NSPrivacyAccessedAPICategorySystemBootTime"])
        XCTAssertEqual(violations.map(\.category),
            ["NSPrivacyAccessedAPICategoryUserDefaults"])
        XCTAssertEqual(violations.first?.path, "Sources/DrumPadApp/Synthetic.swift")
    }
}
