// PackageSettingsTests.swift — Reads the checked-in `Package.swift` at test
// time and pins the strict-concurrency lint: the production targets build
// with `-strict-concurrency=complete` (the declared `swift build` check
// fails on any new concurrency warning today, and would on an error in the
// Swift 6 language mode), and the test targets carry the flag too, pinned
// here and by `StrictConcurrencyManifestTests` (see docs/invariants.md).

import Foundation
import XCTest

/// Pins the `-strict-concurrency=complete` flag placement in `Package.swift`:
/// present on both production targets. Pure text check over the manifest — the
/// target declarations each fit on one line in the manifest's current
/// formatting, so a line that names a target is the whole declaration to
/// inspect. (The test targets' flag is pinned by `StrictConcurrencyManifestTests`.)
final class PackageSettingsTests: XCTestCase {
    /// Repo root, found by walking up from this test file:
    /// `<root>/Tests/DrumPadAppTests/PackageSettingsTests.swift` — the same
    /// pattern as `ShippingManifestTests`.
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/DrumPadAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    /// Reads `Package.swift`; an unreadable manifest is drift too, and the
    /// thrown error from `try` names the file.
    private func loadManifest() throws -> String {
        let url = repoRoot.appendingPathComponent("Package.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The manifest's target-declaration lines, trimmed of indentation.
    private func targetLines(_ manifest: String) -> [String] {
        manifest
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix(".target(") || $0.hasPrefix(".executableTarget(") || $0.hasPrefix(".testTarget(") }
    }

    func testProductionTargetsCarryStrictConcurrencyFlag() throws {
        let lines = targetLines(try loadManifest())
        for prefix in [".target(name: \"DrumPadCore\"", ".executableTarget(name: \"DrumPadApp\""] {
            let matching = lines.filter { $0.hasPrefix(prefix) }
            XCTAssertEqual(matching.count, 1, "\(prefix) must appear exactly once in Package.swift")
            XCTAssertTrue(
                matching[0].contains("-strict-concurrency=complete"),
                "\(prefix) must carry swiftSettings: [.unsafeFlags([\"-strict-concurrency=complete\"])]"
            )
        }
    }

    func testFlagCountMatchesPinnedTargetCount() throws {
        let manifest = try loadManifest()
        // Exactly four occurrences: one per target (both production targets
        // and both test targets). A missing pin — or a duplicate — fails here
        // even if the per-line checks above were restructured.
        let occurrences = manifest.components(separatedBy: "-strict-concurrency=complete").count - 1
        XCTAssertEqual(occurrences, 4, "Package.swift must pin the flag exactly four times (DrumPadCore + DrumPadApp + both test targets)")
    }
}
