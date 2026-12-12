// XcodeProjectWiringTests.swift — Reads the checked-in Xcode project
// (`DrumPad.xcodeproj/project.pbxproj`) and its shared scheme at test time
// and pins the shipping-critical wiring the docs and the brief make: the app
// target consumes the pinned `DrumPad/Info.plist`, stays iPad-only, and keeps
// the iPadOS 17.0 deployment floor; the app sources stay a file-system-
// synchronized group; the shared scheme CI builds still names the app target.
// An Xcode-side edit that drifts any of these builds green on the macOS check
// but ships an app whose permissions, device support, source set, or built
// target silently changed — so the drift fails `swift test` here instead
// (see docs/invariants-app-layer.md). The signing and release choices stay
// the user's to change in *Signing & Capabilities* and are deliberately not
// asserted anywhere in this file.

import Foundation
import XCTest

/// Pins the checked-in Xcode project's wiring against the guarantees the
/// project makes about the iPadOS app: the Info.plist the app target ships is
/// the one `ShippingManifestTests` pins, the target is iPad-only, the
/// deployment floor is iPadOS 17.0, `Sources/DrumPadApp` joins the app target
/// through a file-system-synchronized group, and the shared scheme builds the
/// app target. Text pins, in the same style as `CIWorkflowTests`: the pbxproj
/// is a contract with Xcode, not a source file to parse.
final class XcodeProjectWiringTests: XCTestCase {
    /// The project file's text; a missing or unreadable file is drift too, so
    /// each test fails with a message naming the path rather than surfacing a
    /// raw read error.
    private func loadProjectText() throws -> String {
        guard let text = try? readRepoText("DrumPad.xcodeproj/project.pbxproj") else {
            XCTFail("Xcode project: DrumPad.xcodeproj/project.pbxproj must exist "
                + "and be readable UTF-8 text; it is missing or unreadable under "
                + "the repo root")
            return ""
        }
        return text
    }

    /// The shared scheme's text, loaded the same way — the scheme is the build
    /// target `CIWorkflowTests.testXcodeBuildRunsAfterTest` pins CI to run.
    private func loadSchemeText() throws -> String {
        guard let text = try? readRepoText(
            "DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme") else {
            XCTFail("Xcode project: DrumPad.xcodeproj/xcshareddata/xcschemes/"
                + "DrumPad.xcscheme must exist and be readable UTF-8 text; it is "
                + "missing or unreadable under the repo root")
            return ""
        }
        return text
    }

    /// The project file's lines, trimmed of indentation: pbxproj build
    /// settings are single `KEY = VALUE;` lines, and trimming makes the pins
    /// match regardless of how Xcode re-indents the file.
    private func trimmedLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    /// The app target ships the pinned `DrumPad/Info.plist`: the file whose
    /// permission keys `ShippingManifestTests.testPermissionUsageDescriptionKeysPinned`
    /// pins must be the one the target consumes — both the Debug and the
    /// Release configuration point at it, and Xcode's generated-Info.plist
    /// fallback stays off (a `YES` flip would silently replace the pinned
    /// manifest with Xcode's defaults).
    func testAppTargetConsumesThePinnedInfoPlist() throws {
        let lines = trimmedLines(try loadProjectText())
        XCTAssertEqual(
            lines.filter { $0.hasPrefix("INFOPLIST_FILE = ") },
            ["INFOPLIST_FILE = DrumPad/Info.plist;",
             "INFOPLIST_FILE = DrumPad/Info.plist;"],
            "DrumPad.xcodeproj/project.pbxproj: the app target must consume the "
            + "pinned DrumPad/Info.plist in both its Debug and Release "
            + "configurations (ShippingManifestTests pins that file's permission "
            + "keys); repointing INFOPLIST_FILE or adding a configuration drifts "
            + "the shipped Info.plist away from the pinned one")
        XCTAssertEqual(
            lines.filter { $0.hasPrefix("GENERATE_INFOPLIST_FILE = ") },
            ["GENERATE_INFOPLIST_FILE = NO;",
             "GENERATE_INFOPLIST_FILE = NO;"],
            "DrumPad.xcodeproj/project.pbxproj: GENERATE_INFOPLIST_FILE must "
            + "stay NO in both configurations — a YES flip lets Xcode generate "
            + "an Info.plist that replaces the pinned DrumPad/Info.plist the "
            + "app target consumes")
    }

    /// The target stays iPad-only: the brief's "No iPhone layout yet" and
    /// docs/ios-app.md's "iPad-only" — widening the device family would ship
    /// an untested iPhone layout.
    func testAppTargetIsIPadOnly() throws {
        let lines = trimmedLines(try loadProjectText())
        XCTAssertEqual(
            lines.filter { $0.hasPrefix("TARGETED_DEVICE_FAMILY = ") },
            ["TARGETED_DEVICE_FAMILY = 2;",
             "TARGETED_DEVICE_FAMILY = 2;"],
            "DrumPad.xcodeproj/project.pbxproj: the app target must stay "
            + "iPad-only (TARGETED_DEVICE_FAMILY = 2 in both configurations, "
            + "per the brief's iPad-first constraint and docs/ios-app.md); "
            + "widening it to iPhone (1 or 1,2) ships an untested iPhone layout")
    }

    /// The deployment floor stays iPadOS 17.0: docs/ios-app.md states it, and
    /// the unguarded iOS-17 API calls in the app sources (`.accessibilityAction`
    /// in RootView.swift / GrownUpsSheet.swift) rely on it — a lowered floor
    /// builds but crashes or fails review on older devices.
    func testDeploymentFloorIsSeventeen() throws {
        let lines = trimmedLines(try loadProjectText())
        let floors = lines.filter { $0.hasPrefix("IPHONEOS_DEPLOYMENT_TARGET = ") }
        XCTAssertFalse(
            floors.isEmpty,
            "DrumPad.xcodeproj/project.pbxproj: the project must declare "
            + "IPHONEOS_DEPLOYMENT_TARGET — without it Xcode uses its default "
            + "floor, while the app sources use unguarded iOS-17 APIs "
            + "(.accessibilityAction in RootView.swift / GrownUpsSheet.swift)")
        for line in floors {
            XCTAssertEqual(
                line, "IPHONEOS_DEPLOYMENT_TARGET = 17.0;",
                "DrumPad.xcodeproj/project.pbxproj: every deployment floor must "
                + "read 17.0 (docs/ios-app.md's iPadOS 17+ floor, which the "
                + "unguarded iOS-17 APIs in the app sources rely on); a lowered "
                + "floor ships an app that breaks on older iPadOS")
        }
    }

    /// `Sources/DrumPadApp` stays a `PBXFileSystemSynchronizedRootGroup` that
    /// the `DrumPad` native target consumes: docs/ios-app.md promises new
    /// source files join the app target automatically, with no pbxproj edits —
    /// dropping the group (or the target's reference to it) would silently
    /// exclude new sources from the app.
    func testAppSourcesStayFileSystemSynchronized() throws {
        let text = try loadProjectText()
        let lines = trimmedLines(text)
        let groupLines = lines.filter {
            $0.contains("isa = PBXFileSystemSynchronizedRootGroup")
                && $0.contains("path = Sources/DrumPadApp;")
        }
        XCTAssertEqual(
            groupLines.count, 1,
            "DrumPad.xcodeproj/project.pbxproj: exactly one "
            + "PBXFileSystemSynchronizedRootGroup with path = Sources/DrumPadApp "
            + "must exist so new sources join the app target without pbxproj "
            + "edits (docs/ios-app.md); deleting or repointing it drops or "
            + "swaps the app's source set")
        guard groupLines.count == 1 else { return }
        // The group's object id is the token before its " /* name */" comment.
        let groupId = String(groupLines[0].prefix(while: { !$0.isWhitespace }))
        guard let openIndex = lines.firstIndex(of: "fileSystemSynchronizedGroups = (")
        else {
            XCTFail("DrumPad.xcodeproj/project.pbxproj: the DrumPad target must "
                + "declare a fileSystemSynchronizedGroups list referencing the "
                + "Sources/DrumPadApp synchronized group (\(groupId)); without "
                + "it the group's sources never join the app target")
            return
        }
        var references = false
        var index = openIndex + 1
        while index < lines.count, lines[index] != ");" {
            if lines[index].contains(groupId) { references = true }
            index += 1
        }
        XCTAssertTrue(
            references,
            "DrumPad.xcodeproj/project.pbxproj: the DrumPad target's "
            + "fileSystemSynchronizedGroups list must reference the "
            + "Sources/DrumPadApp group (\(groupId)); dropping the reference "
            + "excludes every synchronized source from the app")
    }

    /// The shared scheme builds the app target: CI's headless build step
    /// (`CIWorkflowTests.testXcodeBuildRunsAfterTest` pins the workflow to
    /// `xcodebuild -project DrumPad.xcodeproj -scheme DrumPad`) must still
    /// resolve to the `DrumPad` target producing `DrumPad.app`.
    func testSharedSchemeBuildsTheAppTarget() throws {
        let text = try loadSchemeText()
        XCTAssertTrue(
            text.contains("BlueprintName = \"DrumPad\""),
            "DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme: the "
            + "shared scheme must build the DrumPad target — CI's headless "
            + "xcodebuild step (pinned by CIWorkflowTests) runs this scheme")
        XCTAssertTrue(
            text.contains("BuildableName = \"DrumPad.app\""),
            "DrumPad.xcodeproj/xcshareddata/xcschemes/DrumPad.xcscheme: the "
            + "shared scheme's buildable must be DrumPad.app, the product the "
            + "CI build step expects")
    }
}
