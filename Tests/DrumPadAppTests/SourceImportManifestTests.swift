// SourceImportManifestTests.swift — Pins the import surface of Sources/
// against a fixed allowlist, so a third-party (or merely unapproved) module
// sneaking into the build fails `swift test` instead of surfacing as
// undocumented licensing baggage (docs/licenses.md §3 "Apple system
// frameworks only"). The comparison logic lives in a pure static helper fed
// synthetic content, so the diffing itself is tested without touching
// Sources/; a separate test runs the same helper over the real tree.

import Foundation
import XCTest

/// Pins the set of modules imported anywhere under `Sources/` to the
/// allowlist quoted in docs/licenses.md §3 — Apple system frameworks plus
/// the in-repo `DrumPadCore` target. Pure Foundation: walks the repo from
/// `#filePath` like `ShippingManifestTests`, so it runs on the macOS host.
final class SourceImportManifestTests: XCTestCase {
    /// Repo root, found by walking up from this test file:
    /// `<root>/Tests/DrumPadAppTests/SourceImportManifestTests.swift`.
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/DrumPadAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    /// The complete module allowlist: exactly the set docs/licenses.md §3
    /// quotes, including `os` (Apple's unified-logging framework, used by
    /// AppState/AudioBringUp/MIDIDiagnostics) and the in-repo `DrumPadCore`.
    static let allowedModules: Set<String> = [
        "AVFoundation", "CoreBluetooth", "CoreHaptics", "CoreMIDI",
        "DrumPadCore", "Foundation", "os", "SwiftUI", "UIKit",
    ]

    /// Module names imported in `files` (file name → content). Handles plain
    /// `import Module` lines and the `import class/struct/enum/func/var/let/
    /// protocol/typealias Module` forms; anything else is ignored.
    static func importedModules(files: [String: String]) -> Set<String> {
        let qualifiers: Set<String> = [
            "class", "struct", "enum", "func", "var", "let", "protocol", "typealias",
        ]
        var modules = Set<String>()
        for content in files.values {
            for line in content.split(whereSeparator: \.isNewline) {
                var words = line.split(whereSeparator: \.isWhitespace).map(String.init)
                guard words.first == "import" else { continue }
                words.removeFirst()
                if let first = words.first, qualifiers.contains(first) {
                    words.removeFirst()
                }
                if let module = words.first {
                    modules.insert(module)
                }
            }
        }
        return modules
    }

    /// Diffs an imported-module set against an allowlist: `unexpected` names
    /// modules imported but not allowed; `missing` names allowlisted modules
    /// nothing imports. Set comparison — order is irrelevant.
    static func diffImports(
        imported: Set<String>, allowlist: Set<String>
    ) -> (unexpected: Set<String>, missing: Set<String>) {
        (
            unexpected: imported.subtracting(allowlist),
            missing: allowlist.subtracting(imported)
        )
    }

    /// The real tree: every `.swift` file under `Sources/` (both targets —
    /// DrumPadApp and DrumPadCore) must import only allowlisted modules, and
    /// every allowlisted module must still be imported somewhere.
    func testSourcesImportSetEqualsAllowlist() throws {
        let sourcesURL = repoRoot.appendingPathComponent("Sources")
        guard
            let enumerator = FileManager.default.enumerator(
                at: sourcesURL, includingPropertiesForKeys: nil)
        else {
            XCTFail("Sources/ not found under \(sourcesURL.path)")
            return
        }
        var files: [String: String] = [:]
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files[url.lastPathComponent] = (try? String(contentsOf: url)) ?? ""
        }
        XCTAssertFalse(files.isEmpty, "No .swift files found under Sources/")

        let imported = Self.importedModules(files: files)
        let diff = Self.diffImports(imported: imported, allowlist: Self.allowedModules)
        XCTAssertEqual(
            diff.unexpected, [],
            "Import allowlist: Sources/ imports modules outside the allowlist — "
                + "either drop them or update the allowlist and docs/licenses.md §3: "
                + "\(diff.unexpected.sorted())")
        XCTAssertEqual(
            diff.missing, [],
            "Import allowlist: these allowlisted modules are no longer imported "
                + "anywhere under Sources/ — update the allowlist and "
                + "docs/licenses.md §3: \(diff.missing.sorted())")
    }

    /// The comparison helper, pinned on synthetic input: a module outside the
    /// allowlist is reported unexpected, by name. (A sorted-strings-vs-unsorted-
    /// allowlist bug — or any ordering bug — would fail here: the helper takes
    /// Sets, and the assertion names the offending module.)
    func testUnexpectedImportIsReportedByName() {
        let files = [
            "A.swift": "import Foundation\nimport ThirdPartyKit\n",
            "B.swift": "import AVFoundation\n",
        ]
        let imported = Self.importedModules(files: files)
        XCTAssertEqual(imported, ["Foundation", "ThirdPartyKit", "AVFoundation"])
        let allowlist: Set<String> = ["Foundation", "AVFoundation"]
        let diff = Self.diffImports(imported: imported, allowlist: allowlist)
        XCTAssertEqual(
            diff.unexpected, ["ThirdPartyKit"],
            "A module imported but not allowlisted must be reported unexpected by "
                + "name; got \(diff.unexpected.sorted())")
        XCTAssertEqual(diff.missing, [], "Nothing allowlisted was dropped here")
    }

    /// The comparison helper, pinned on synthetic input: an allowlisted module
    /// that nothing imports anymore is reported missing. This is the failure a
    /// scan of only `Sources/DrumPadApp` (missing `DrumPadCore`-side imports)
    /// would produce — the real-tree test fails the same way.
    func testDroppedAllowlistedModuleIsReportedMissing() {
        let files = ["A.swift": "import Foundation\n"]
        let imported = Self.importedModules(files: files)
        let allowlist: Set<String> = ["Foundation", "AVFoundation", "CoreMIDI"]
        let diff = Self.diffImports(imported: imported, allowlist: allowlist)
        XCTAssertEqual(
            diff.missing, ["AVFoundation", "CoreMIDI"],
            "Allowlisted modules with no import must be reported missing by name; "
                + "got \(diff.missing.sorted())")
        XCTAssertEqual(diff.unexpected, [], "Nothing outside the allowlist here")
    }
}
