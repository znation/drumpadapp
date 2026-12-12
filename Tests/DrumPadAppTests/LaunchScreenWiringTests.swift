// LaunchScreenWiringTests.swift — Pins the launch-screen wiring claims of
// `docs/ios-app.md`'s "What is where" bullets to the shipped manifest and
// asset catalog: the doc's bullet "the launch screen: the icon's pad grid
// on the same dark background, wired through `UILaunchScreen` in
// `Info.plist` (`UIImageName`/`UIColorName`, no launch storyboard)" makes
// three shipping-critical claims — `DrumPad/Info.plist` carries a
// `UILaunchScreen` dictionary naming the `LaunchScreen` image and
// `LaunchBackground` color, both names resolve against
// `DrumPad/Assets.xcassets`, and no launch storyboard exists in the tree
// (iOS would prefer one over `UILaunchScreen` if added). Without this wiring
// every launch shows iOS's default plain-white screen instead of the dark
// pad-grid; an Xcode-side or plist edit that drops or renames any piece
// builds green on the macOS check while shipping the white flash. The
// contract names are hardcoded on both sides (plist expectations and the
// doc bullet), the convention of `M0LogFormatAgreementTests` — a rename on
// either side turns the test red. This pin is about the launch wiring,
// outside the invariants corpus's subsystem scope, so no invariants file
// changes with it (the repo's pin-test convention); same repo-root precedent
// as `StoreScreenshotsGroundingTests` via `RepoRootTestSupport`. The
// generated pixels stay unpinned here (already covered by
// `AssetFreshnessTests`/`AssetGeneratorMirrorTests`), as does the
// `CFBundleIconName`-absent claim and the doc's regeneration/manual-check
// wording (instructions, not code claims).

import XCTest
import Foundation

final class LaunchScreenWiringTests: XCTestCase {

    /// Test A — `DrumPad/Info.plist` carries a `UILaunchScreen` dictionary
    /// whose `UIImageName` is "LaunchScreen" and `UIColorName` is
    /// "LaunchBackground", exactly as the doc bullet claims. A dropped
    /// dictionary or renamed value fails, naming the key and expected value.
    func testInfoPlistLaunchScreenWiring() throws {
        let plist = try loadPlist("DrumPad/Info.plist")
        guard let launchScreen = plist["UILaunchScreen"] as? [String: Any] else {
            XCTFail("""
                DrumPad/Info.plist has no UILaunchScreen dictionary — the \
                launch wiring docs/ios-app.md claims is gone, so every \
                launch shows iOS's default white screen instead of the dark \
                pad-grid; restore the dictionary.
                """)
            return
        }
        let expectedImageName = "LaunchScreen"
        XCTAssertEqual(
            launchScreen["UIImageName"] as? String, expectedImageName,
            """
            UILaunchScreen's UIImageName must be "\(expectedImageName)" \
            (the asset name docs/ios-app.md cites and the pin checks); a \
            rename ships the white flash because the name no longer \
            resolves.
            """)
        let expectedColorName = "LaunchBackground"
        XCTAssertEqual(
            launchScreen["UIColorName"] as? String, expectedColorName,
            """
            UILaunchScreen's UIColorName must be "\(expectedColorName)" \
            (the color asset name docs/ios-app.md cites and the pin \
            checks); a rename ships the wrong launch background.
            """)
    }

    /// Test B — both names resolve in the asset catalog: the imageset and
    /// colorset directories the plist names exist under
    /// `DrumPad/Assets.xcassets`. A renamed or removed asset directory fails,
    /// naming the missing path.
    func testLaunchScreenAssetNamesResolve() {
        assertRepoFileExists(
            "DrumPad/Assets.xcassets/LaunchScreen.imageset",
            """
            DrumPad/Assets.xcassets/LaunchScreen.imageset is missing — \
            Info.plist's UILaunchScreen UIImageName "LaunchScreen" and \
            docs/ios-app.md's bullet no longer resolve against the asset \
            catalog; the launch image will not be found at build time.
            """)
        assertRepoFileExists(
            "DrumPad/Assets.xcassets/LaunchBackground.colorset",
            """
            DrumPad/Assets.xcassets/LaunchBackground.colorset is missing — \
            Info.plist's UILaunchScreen UIColorName "LaunchBackground" and \
            docs/ios-app.md's bullet no longer resolve against the asset \
            catalog; the launch background will not be found at build time.
            """)
    }

    /// Test C — no `*.storyboard` file exists in the repo tree: the doc
    /// claims "no launch storyboard", and iOS would prefer a storyboard over
    /// `UILaunchScreen` if one were added, silently changing the launch
    /// screen. Any storyboard path found fails the test, naming each path.
    func testNoLaunchStoryboardInTree() throws {
        let enumerator = FileManager.default.enumerator(
            at: repoRoot,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]) // also skips `.git`
        var storyboards: [String] = []
        if let enumerator {
            for case let url as URL in enumerator {
                let path = url.path
                if path.hasSuffix("/.build") {
                    enumerator.skipDescendants()
                    continue
                }
                if path.hasSuffix(".storyboard") {
                    storyboards.append(
                        url.path.replacingOccurrences(
                            of: repoRoot.path + "/", with: ""))
                }
            }
        }
        XCTAssertTrue(
            storyboards.isEmpty,
            """
            Found storyboard file(s) \(storyboards) — docs/ios-app.md \
            claims no launch storyboard, and iOS would prefer one over \
            Info.plist's UILaunchScreen if added; remove it or update the \
            doc and the pin.
            """)
    }
}
