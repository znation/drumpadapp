// LicenseBaggageTests.swift — Pins the brief's zero-baggage shipping
// guarantees so drift fails `swift test` instead of resting on a one-time
// manual pass: no third-party package dependency may land in `Package.swift`
// ("No third-party audio SDKs, no backend, no analytics, no accounts"), and no
// recorded-audio file may appear under the shipping directories ("Prefer
// procedurally synthesized or CC0 sounds; no licensing baggage"). An accepted
// dependency or sound must first be recorded in docs/licenses.md (§4 for
// packages, §1 for audio); these tests fail until that record exists and the
// guarantees are consciously amended. Both comparisons are pure helpers fed
// synthetic input, so the violation paths are unit-tested without editing repo
// files. The import allowlist is pinned separately by
// `SourceImportManifestTests`; this file adds no import checks.

import Foundation
import XCTest

/// Text pins over the repo root (via `RepoRootTestSupport.swift`): the SPM
/// manifest stays dependency-free, and the shipping directories stay free of
/// audio-extension files.
final class LicenseBaggageTests: XCTestCase {
    /// The audio-extension set docs/licenses.md §1's verification command
    /// greps for: kit sounds are synthesized at runtime, never stored.
    static let audioExtensions: Set<String> =
        ["wav", "aif", "aiff", "mp3", "m4a", "flac", "ogg", "aac"]

    /// The directories whose contents ship or generate shipped artifacts
    /// (`Sources/`, the Xcode app directory `DrumPad/`, `Tools/`). A repo-wide
    /// walk would traverse `.build/` and `.git/`.
    static let shippingDirectories = ["Sources", "DrumPad", "Tools"]

    /// Every line of an SPM manifest text declaring an external dependency:
    /// a `.package(` product line, or a package literal's `url:` followed by a
    /// quoted path. Local target dependencies take no URL, so a manifest
    /// without these is the contract.
    static func externalDependencyLines(in manifest: String) -> [String] {
        manifest.split(whereSeparator: \.isNewline).filter { line in
            if line.contains(".package(") { return true }
            return line.range(of: #"url:\s*""#, options: .regularExpression) != nil
        }.map(String.init)
    }

    /// The `entries` (repo-root-relative file paths) whose extension is in
    /// `audioExtensions`, matched case-insensitively. Empty is the contract.
    static func audioAssetPaths(
        entries: [String], audioExtensions: Set<String>
    ) -> [String] {
        entries.filter { entry in
            audioExtensions.contains((entry as NSString).pathExtension.lowercased())
        }
    }

    /// The real tree: `Package.swift` may declare no external package — no
    /// `.package(...)` line, no remote-path URL literal.
    func testPackageDeclaresNoExternalDependencies() throws {
        let manifest = try readRepoText("Package.swift")
        let offenders = Self.externalDependencyLines(in: manifest)
        XCTAssertTrue(
            offenders.isEmpty,
            "Package.swift declares an external package dependency — the brief "
                + "ships with \"No third-party audio SDKs, no backend, no "
                + "analytics, no accounts\". Either drop it or record the "
                + "accepted dependency in docs/licenses.md §4:\n"
                + offenders.joined(separator: "\n"))
    }

    /// The real tree: no audio-extension file under `Sources/`, `DrumPad/`, or
    /// `Tools/` — kit sounds are synthesized at runtime, never stored.
    func testNoAudioAssetsInShippingDirectories() throws {
        var entries: [String] = []
        for dir in Self.shippingDirectories {
            let url = repoRoot.appendingPathComponent(dir)
            guard let enumerator = FileManager.default.enumerator(
                at: url, includingPropertiesForKeys: nil) else {
                XCTFail("Shipping directory \(dir)/ not found under \(repoRoot.path)")
                return
            }
            for case let fileURL as URL in enumerator {
                entries.append(
                    fileURL.path.replacingOccurrences(
                        of: repoRoot.path + "/", with: ""))
            }
        }
        let offenders = Self.audioAssetPaths(
            entries: entries, audioExtensions: Self.audioExtensions)
        XCTAssertTrue(
            offenders.isEmpty,
            "Audio file found under a shipping directory — kit sounds are "
                + "procedurally synthesized, never stored (docs/licenses.md "
                + "§1, \"no licensing baggage\"). Either delete the file or "
                + "record its license there first:\n"
                + offenders.joined(separator: "\n"))
    }

    /// Helper, synthetic input: every external-dependency form is reported by
    /// its line — `.package(url:)`, `.package(path:)`, and a `url:` literal
    /// without the `.package(` prefix. (A helper that only matched
    /// `.package(` would miss the `url:`-only form and fail here.)
    func testExternalDependencyLinesAreReported() {
        let manifest = """
            // swift-tools-version:5.9
            let package = Package(
                name: "DrumPadCore",
                dependencies: [
                    .package(url: "https://example.com/synthkit.git", from: "1.0.0"),
                    .package(path: "../LocalKit"),
                ],
                targets: [.target(name: "DrumPadCore")]
            )
            // a stray url: "https://example.com" comment literal
            """
        let offenders = Self.externalDependencyLines(in: manifest)
        XCTAssertEqual(offenders.count, 3, "got \(offenders)")
        XCTAssertTrue(offenders[0].contains("example.com/synthkit"))
        XCTAssertTrue(offenders[1].contains("../LocalKit"))
        XCTAssertTrue(offenders[2].contains("example.com"))
    }

    /// Helper, synthetic input: a manifest without any package declaration
    /// (the shape `Package.swift` has today — local target dependencies only,
    /// no URLs) reports nothing.
    func testCleanPackageManifestReportsNoDependencies() {
        let manifest = """
            let package = Package(
                name: "DrumPadCore",
                targets: [
                    .target(name: "DrumPadCore"),
                    .executableTarget(name: "DrumPadApp", dependencies: ["DrumPadCore"])
                ]
            )
            """
        XCTAssertEqual(Self.externalDependencyLines(in: manifest), [])
    }

    /// Helper, synthetic input: an audio-extension file is reported by its
    /// repo-root-relative path, case-insensitively; non-audio entries stay
    /// quiet. (An extension match that forgot `lowercased()` would miss
    /// `take.WAV` and fail here.)
    func testAudioAssetPathsAreReported() {
        let entries = [
            "Sources/DrumPadCore/take.wav",
            "Sources/DrumPadCore/loop.M4A",
            "DrumPad/Icon.PNG",
            "Tools/make_kits.py",
        ]
        let offenders = Self.audioAssetPaths(
            entries: entries, audioExtensions: Self.audioExtensions)
        XCTAssertEqual(offenders,
            ["Sources/DrumPadCore/take.wav", "Sources/DrumPadCore/loop.M4A"])
    }

    /// Helper, synthetic input: a listing with no audio-extension files
    /// reports nothing.
    func testCleanListingReportsNoAudioAssets() {
        let entries = ["Sources/DrumPadCore/Audio.swift", "DrumPad/Info.plist"]
        XCTAssertEqual(
            Self.audioAssetPaths(entries: entries, audioExtensions: Self.audioExtensions),
            [])
    }
}
