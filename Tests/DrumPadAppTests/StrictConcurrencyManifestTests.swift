// StrictConcurrencyManifestTests.swift — Pins the Swift-6 strict-concurrency
// build flag on both test targets in `Package.swift`, so test-side
// concurrency drift (nonisolated calls into @MainActor code, optional
// interpolation, global mutable state) keeps failing the build instead of
// hiding behind a plain build. Same `#filePath` repo-file pattern as
// `ShippingManifestTests`.

import Foundation
import XCTest

/// Reads `Package.swift` at test time and asserts each test target's
/// declaration carries `-strict-concurrency=complete`. A target whose
/// declaration loses the flag fails here with its declaration quoted.
final class StrictConcurrencyManifestTests: XCTestCase {
    /// Repo root, found by walking up from this test file:
    /// `<root>/Tests/DrumPadAppTests/StrictConcurrencyManifestTests.swift`.
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/DrumPadAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    private func packageSource() throws -> String {
        let url = repoRoot.appendingPathComponent("Package.swift")
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// The text of a `.testTarget(name: "<name>"` declaration, from its
    /// start up to the next target declaration (or the end of the targets
    /// block). `nil` when the target is not declared at all.
    private func testTargetDeclaration(_ name: String, in source: String) -> String? {
        guard let start = source.range(of: ".testTarget(name: \"\(name)\"") else {
            return nil
        }
        let rest = source[start.lowerBound...]
        let searchStart = rest.index(after: start.lowerBound)
        var end = rest.endIndex
        for marker in [".testTarget(name:", ".target(name:", ".executableTarget(name:"] {
            if let r = rest.range(of: marker, range: searchStart..<rest.endIndex),
               r.lowerBound < end {
                end = r.lowerBound
            }
        }
        return String(rest[..<end])
    }

    /// Both test targets must build with `-strict-concurrency=complete`;
    /// the prod targets are pinned by `PackageSettingsTests`, so this pin
    /// deliberately looks only at the two `.testTarget` declarations.
    func testBothTestTargetsPinStrictConcurrencyComplete() throws {
        let source = try packageSource()
        for name in ["DrumPadCoreTests", "DrumPadAppTests"] {
            guard let declaration = testTargetDeclaration(name, in: source) else {
                XCTFail("Package.swift must declare a test target named \(name)")
                continue
            }
            XCTAssertTrue(
                declaration.contains("-strict-concurrency=complete"),
                "Test target \(name) must build with -strict-concurrency=complete; "
                    + "its declaration is: \(declaration.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}
