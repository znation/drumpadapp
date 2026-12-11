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
        let generatedRoot = try runGenerator(script: "make_app_icon.swift")
        let generated = generatedRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/AppIcon.appiconset")
        let checkedIn = repoRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/AppIcon.appiconset")
        try assertAssetSetMatches(
            generatedDir: generated,
            checkedInDir: checkedIn,
            regenerate: "swift Tools/make_app_icon.swift")
    }

    // MARK: - Launch screen

    func testLaunchScreenMatchesGeneratorOutput() throws {
        let generatedRoot = try runGenerator(script: "make_launch_screen.swift")
        let generated = generatedRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/LaunchScreen.imageset")
        let checkedIn = repoRoot.appendingPathComponent(
            "DrumPad/Assets.xcassets/LaunchScreen.imageset")
        try assertAssetSetMatches(
            generatedDir: generated,
            checkedInDir: checkedIn,
            regenerate: "swift Tools/make_launch_screen.swift")
    }

    // MARK: - Running a generator from a temp copy

    /// Copies `Tools/<script>` into `<temp>/Tools/<script>` and runs
    /// `/usr/bin/env swift <copy>`. The script anchors its output to its own
    /// `#filePath`'s grandparent, so output lands under `<temp>/DrumPad/...`
    /// and the repo is never written. stdout/stderr redirect to files (the
    /// deadlock-avoidance pattern from GridSessionStateTrapProbe) rather than
    /// Pipes. Returns the temp directory.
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

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["swift", copy.path]
        let out = tempRoot.appendingPathComponent(script + ".stdout")
        let err = tempRoot.appendingPathComponent(script + ".stderr")
        FileManager.default.createFile(atPath: out.path, contents: nil)
        FileManager.default.createFile(atPath: err.path, contents: nil)
        process.standardOutput = try FileHandle(forWritingTo: out)
        process.standardError = try FileHandle(forWritingTo: err)
        try process.run()

        // Bounded wait so a hung generator fails instead of stalling the suite.
        let deadline = Date().addingTimeInterval(300)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        if process.isRunning {
            process.terminate()
        }
        process.waitUntilExit()
        let stdoutText = (try? String(contentsOf: out, encoding: .utf8)) ?? "<unreadable>"
        let stderrText = (try? String(contentsOf: err, encoding: .utf8)) ?? "<unreadable>"
        XCTAssertEqual(
            process.terminationStatus, 0,
            "\(script) exited with status \(process.terminationStatus);\n"
                + "stdout: \(stdoutText)\n"
                + "stderr: \(stderrText)")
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
