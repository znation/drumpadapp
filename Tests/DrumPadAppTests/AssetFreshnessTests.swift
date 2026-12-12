// AssetFreshnessTests.swift — the checked-in app-icon and launch-screen
// assets are a contract, pinned by regenerating them and comparing: each
// `Tools/` generator script is copied into a fresh temp directory (its output
// anchors to its own `#filePath`, so the copy writes under the temp dir and
// never touches the repo), run, and every file it wrote is compared against
// the checked-in file at the same repo-relative path. `Contents.json`
// compares byte-for-byte; PNGs compare by decoded pixels (robust to
// PNG-encoder metadata drift across macOS versions, still catches any
// rendering drift). A drift in the generators' rendering code — margins,
// gutter, corner radius, background color, the icon `entries` list,
// launch-screen layout — fails here even though the mirrored *constants*
// pinned by `AssetGeneratorMirrorTests` are untouched.

import CoreGraphics
import Foundation
import ImageIO
import XCTest

final class AssetFreshnessTests: XCTestCase {

    // MARK: - App icon

    func testIconAssetsMatchGeneratorOutput() throws {
        try assertAssetSetFresh(script: "make_app_icon.swift",
                                assetSet: "AppIcon.appiconset")
    }

    // MARK: - Launch screen

    func testLaunchScreenMatchesGeneratorOutput() throws {
        try assertAssetSetFresh(script: "make_launch_screen.swift",
                                assetSet: "LaunchScreen.imageset")
    }

    // MARK: - The freshness contract

    /// Regenerates `Tools/<script>` from the temp copy and pins every asset
    /// file it wrote against the checked-in set at
    /// `DrumPad/Assets.xcassets/<assetSet>`. The two freshness tests differ
    /// only in which generator and which set they pin, so the shared
    /// path-building and regenerate hint live here once.
    private func assertAssetSetFresh(script: String, assetSet: String) throws {
        let generatedRoot = try runGenerator(script: script)
        let generated = generatedRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/\(assetSet)")
        let checkedIn = repoRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/\(assetSet)")
        try assertAssetSetMatches(
            generatedDir: generated,
            checkedInDir: checkedIn,
            regenerate: "swift Tools/\(script)")
    }

    // MARK: - Running a generator from a temp copy

    /// Copies `Tools/<script>` into `<temp>/Tools/<script>` and runs it
    /// through the shared ScriptRunnerTestSupport runner. The script anchors
    /// its output to its own `#filePath`'s grandparent, so output lands
    /// under `<temp>/DrumPad/...` and the repo is never written.
    /// Returns the temp directory.
    private func runGenerator(script: String) throws -> URL {
        let tempRoot = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("AssetFreshness-\(UUID().uuidString)",
                                    isDirectory: true)
        let tempTools = tempRoot.appendingPathComponent("Tools", isDirectory: true)
        try FileManager.default.createDirectory(
            at: tempTools, withIntermediateDirectories: true)
        let copy = tempTools.appendingPathComponent(script)
        try FileManager.default.copyItem(
            at: repoRoot.appendingPathComponent("Tools").appendingPathComponent(script),
            to: copy)
        let result = try runSwiftScript(copy.path, workDir: tempRoot)
        XCTAssertEqual(
            result.exitCode, 0,
            "\(script) exited with status \(result.exitCode);\n"
                + "stdout: \(result.stdout)\n"
                + "stderr: \(result.stderr)")
        return tempRoot
    }

    // MARK: - Comparing generated vs checked-in

    /// The generated and checked-in asset directories must contain exactly the
    /// same file names (no missing, no extra), and every file must match:
    /// `Contents.json` byte-for-byte, PNGs by decoded pixels.
    private func assertAssetSetMatches(
        generatedDir: URL, checkedInDir: URL, regenerate: String
    ) throws {
        let fm = FileManager.default
        let generatedNames = try Set(
            fm.contentsOfDirectory(atPath: generatedDir.path))
        let checkedInNames = try Set(
            fm.contentsOfDirectory(atPath: checkedInDir.path))
        XCTAssertEqual(
            generatedNames, checkedInNames,
            "generator wrote a different file set than the checked-in assets; "
                + "re-run \(regenerate) and commit the regenerated files")

        for name in generatedNames.sorted() {
            let generated = generatedDir.appendingPathComponent(name)
            let checkedIn = checkedInDir.appendingPathComponent(name)
            if name.hasSuffix(".json") {
                XCTAssertEqual(
                    try Data(contentsOf: generated), try Data(contentsOf: checkedIn),
                    "\(name) differs from the checked-in file; re-run \(regenerate) "
                        + "and commit the regenerated files")
            } else if name.hasSuffix(".png") {
                let generatedPixels = try tryPNGPixels(generated, name: name)
                let checkedInPixels = try tryPNGPixels(checkedIn, name: name)
                XCTAssertEqual(
                    generatedPixels.size, checkedInPixels.size,
                    "\(name) pixel dimensions differ from the checked-in file; "
                        + "re-run \(regenerate) and commit the regenerated files")
                XCTAssertEqual(
                    generatedPixels.bytes.count, checkedInPixels.bytes.count,
                    "\(name) pixel buffer sizes differ; re-run \(regenerate) "
                        + "and commit the regenerated files")
                XCTAssertTrue(
                    generatedPixels.bytes == checkedInPixels.bytes,
                    "\(name) pixels differ from the checked-in file (same "
                        + "dimensions, drifted rendering); re-run \(regenerate) "
                        + "and commit the regenerated files")
            } else {
                XCTFail("unexpected asset file \(name)")
            }
        }
    }

    private struct Pixels {
        let size: CGSize
        let bytes: [UInt8]
    }

    /// Decodes a PNG and draws it into an identical-size RGBA8 buffer, so two
    /// files compare by pixels rather than by encoder output.
    private func tryPNGPixels(_ url: URL, name: String) throws -> Pixels {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw NSError(domain: "AssetFreshnessTests", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "\(name) is not a readable PNG"
            ])
        }
        let width = image.width
        let height = image.height
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let count = width * height * 4
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        buffer.initialize(repeating: 0, count: count)
        var context: CGContext? = CGContext(
            data: buffer, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard context != nil else {
            buffer.deallocate()
            throw NSError(domain: "AssetFreshnessTests", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "failed creating RGBA context for \(name)"
            ])
        }
        context?.interpolationQuality = .none
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        // The context owns the buffer until it is released; drop the only
        // reference before reading the pixels back.
        context = nil
        let bytes = Array(UnsafeBufferPointer(start: buffer, count: count))
        buffer.deallocate()
        return Pixels(size: CGSize(width: width, height: height), bytes: bytes)
    }
}
