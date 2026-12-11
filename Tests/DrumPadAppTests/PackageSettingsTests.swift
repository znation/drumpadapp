// PackageSettingsTests.swift — Reads the checked-in `Package.swift` at test
// time and pins the strict-concurrency lint: both production targets build
// with `-strict-concurrency=complete` (the declared `swift build` check
// fails on any new concurrency warning today, and would on an error in the
// Swift 6 language mode), and no test target carries the flag, so `swift
// test` output stays unchanged (see docs/invariants.md).

import Foundation
import XCTest

/// Pins the `-strict-concurrency=complete` flag placement in `Package.swift`:
/// present on the `DrumPadCore` and `DrumPadApp` targets, absent from both
/// test targets. Pure text check over the manifest — the target declarations
/// each fit on one line in the manifest's current formatting, so a line that
/// names a target is the whole declaration to inspect.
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

    func testTestTargetsStayUnflagged() throws {
        let lines = targetLines(try loadManifest())
        let testLines = lines.filter { $0.hasPrefix(".testTarget(") }
        XCTAssertEqual(testLines.count, 2, "both test targets must be declared in Package.swift")
        for line in testLines {
            XCTAssertFalse(
                line.contains("-strict-concurrency"),
                "test targets must not carry -strict-concurrency=complete: \(line)"
            )
        }
    }

    func testFlagCountMatchesProductionTargetCount() throws {
        let manifest = try loadManifest()
        // Exactly two occurrences: one per production target. A flag leaked
        // onto a test target (or duplicated on a production target) fails
        // here even if the per-line checks above were restructured.
        let occurrences = manifest.components(separatedBy: "-strict-concurrency=complete").count - 1
        XCTAssertEqual(occurrences, 2, "Package.swift must pin the flag exactly twice (DrumPadCore + DrumPadApp)")
    }
}
