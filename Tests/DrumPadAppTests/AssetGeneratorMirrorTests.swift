// AssetGeneratorMirrorTests.swift — Pins the hand-copied `KitPalette`
// constants in the `Tools/` asset-generator scripts against the real core
// values, so drift fails `swift test` (see docs/invariants.md).

import XCTest
@testable import DrumPadCore

/// Pins the hand-mirrored `KitPalette` constants in the `Tools/` asset
/// generators (`make_app_icon.swift`, `make_launch_screen.swift`) against the
/// real core values. Those scripts are plain `swift` files and cannot import
/// `DrumPadCore`, so they copy `padCount`, `saturation`, `brightness`, and
/// the hue formula by hand; this test turns the copy into a checked contract
/// so drift fails `swift test` instead of shipping stale app icon / launch
/// screen colors. See docs/invariants.md, KitAssignment + KitPalette section.
final class AssetGeneratorMirrorTests: XCTestCase {
    /// Repo root, found by walking up from this test file:
    /// `<root>/Tests/DrumPadAppTests/AssetGeneratorMirrorTests.swift`.
    private var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Tests/DrumPadAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // repo root
    }

    private func readScript(_ name: String) throws -> String {
        let url = repoRoot.appendingPathComponent("Tools/" + name)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// Value of a top-level `let <name> = <value>` declaration, comment
    /// stripped. Returns nil when the declaration is missing or the value
    /// fails to parse as `Double` — a missing line is drift too.
    private func mirrorValue(_ name: String, in text: String) -> Double? {
        for rawLine in text.split(separator: "\n") {
            let code = rawLine.prefix(while: { $0 != "/" }) // drop `//` comments
            let line = code.trimmingCharacters(in: .whitespaces)
            let prefix = "let \(name) ="
            guard line.hasPrefix(prefix) else { continue }
            let value = line.dropFirst(prefix.count)
                .trimmingCharacters(in: .whitespaces)
            return Double(value)
        }
        return nil
    }

    private func assertMirror(script name: String) throws {
        let text = try readScript(name)

        guard let padCount = mirrorValue("padCount", in: text) else {
            XCTFail("\(name): missing or unparseable `let padCount` — update the "
                + "script to match KitSound.allCases.count (\(KitSound.allCases.count)); "
                + "see docs/ios-app.md")
            return
        }
        XCTAssertEqual(padCount, Double(KitSound.allCases.count),
                       "\(name): padCount \(Int(padCount)) != KitSound.allCases.count "
            + "\(KitSound.allCases.count) — update the script and re-run it; see docs/ios-app.md")

        guard let saturation = mirrorValue("saturation", in: text) else {
            XCTFail("\(name): missing or unparseable `let saturation` — update the "
                + "script to match KitPalette.saturation (\(KitPalette.saturation)); "
                + "see docs/ios-app.md")
            return
        }
        XCTAssertEqual(saturation, KitPalette.saturation, accuracy: 0.0001,
                       "\(name): saturation \(saturation) != KitPalette.saturation "
            + "\(KitPalette.saturation) — update the script and re-run it; see docs/ios-app.md")

        guard let brightness = mirrorValue("brightness", in: text) else {
            XCTFail("\(name): missing or unparseable `let brightness` — update the "
                + "script to match KitPalette.brightness (\(KitPalette.brightness)); "
                + "see docs/ios-app.md")
            return
        }
        XCTAssertEqual(brightness, KitPalette.brightness, accuracy: 0.0001,
                       "\(name): brightness \(brightness) != KitPalette.brightness "
            + "\(KitPalette.brightness) — update the script and re-run it; see docs/ios-app.md")

        // The hue formula is the other half of the mirror: a rewritten
        // division drifts just as surely as a changed constant.
        XCTAssertTrue(text.contains("Double(index) / Double(padCount)"),
                      "\(name): missing hue-formula line `Double(index) / Double(padCount)` "
                    + "— the mirror of KitPalette.hue(for:)'s index/count division; see docs/ios-app.md")
    }

    /// The generators anchor their output directory to the script's own
    /// location (`#filePath`), not the working directory — a relative
    /// `let outDir = "DrumPad/..."` would silently create a stray asset tree
    /// wherever the script ran from. Pin both halves: the anchor is present,
    /// and the bare relative literal is gone.
    private func assertAnchoredToRepoRoot(script name: String) throws {
        let text = try readScript(name)
        XCTAssertTrue(text.contains("URL(fileURLWithPath: #filePath)"),
                      "\(name): output directory must anchor to the script's repo "
                    + "root via `URL(fileURLWithPath: #filePath)` so the script runs "
                    + "from any working directory; see docs/ios-app.md")
        XCTAssertFalse(text.contains(#"let outDir = "DrumPad"#),
                      "\(name): `let outDir = \"DrumPad/...\"` is working-directory "
                    + "relative — anchor it to `repoRoot` via #filePath instead")
    }

    func testAppIconScriptAnchoredToRepoRoot() throws {
        try assertAnchoredToRepoRoot(script: "make_app_icon.swift")
    }

    func testLaunchScreenScriptAnchoredToRepoRoot() throws {
        try assertAnchoredToRepoRoot(script: "make_launch_screen.swift")
    }

    func testAppIconScriptMirrorsKitPalette() throws {
        try assertMirror(script: "make_app_icon.swift")
    }

    func testLaunchScreenScriptMirrorsKitPalette() throws {
        try assertMirror(script: "make_launch_screen.swift")
    }
}
