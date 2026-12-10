// AppVersionTests.swift — Tests for `AppVersion.summary(from:)`: which
// Info.plist version key wins (short version, build number, or the fixed
// fallback), driven through an injected stub Bundle.

import XCTest
@testable import DrumPadApp

/// A `Bundle` stub whose Info dictionary comes from a fixed dictionary, so
/// `AppVersion.summary(from:)` can be driven without the app bundle.
// `Bundle` is `@unchecked Sendable`; Swift 6 requires a subclass to restate
// the conformance it inherits.
final class InfoDictionaryBundle: Bundle, @unchecked Sendable {
    private let info: [String: Any]

    init(info: [String: Any]) {
        self.info = info
        super.init()
    }

    override func object(forInfoDictionaryKey key: String) -> Any? { info[key] }
}

final class AppVersionTests: XCTestCase {
    func testShortVersionWinsWhenPresent() {
        let bundle = InfoDictionaryBundle(info: ["CFBundleShortVersionString": "1.2",
                                                 "CFBundleVersion": "345"])
        XCTAssertEqual(AppVersion.summary(from: bundle), "1.2")
    }

    func testBuildVersionUsedWhenShortVersionMissing() {
        let bundle = InfoDictionaryBundle(info: ["CFBundleVersion": "345"])
        XCTAssertEqual(AppVersion.summary(from: bundle), "345")
    }

    func testEmptyShortVersionFallsBackToBuildVersion() {
        let bundle = InfoDictionaryBundle(info: ["CFBundleShortVersionString": "",
                                                 "CFBundleVersion": "345"])
        XCTAssertEqual(AppVersion.summary(from: bundle), "345")
    }

    func testFallbackWhenNoVersionKeys() {
        let bundle = InfoDictionaryBundle(info: ["CFBundleIdentifier": "com.example"])
        XCTAssertEqual(AppVersion.summary(from: bundle), "Version unavailable")
    }

    func testFallbackWhenBothKeysEmpty() {
        let bundle = InfoDictionaryBundle(info: ["CFBundleShortVersionString": "",
                                                 "CFBundleVersion": ""])
        XCTAssertEqual(AppVersion.summary(from: bundle), "Version unavailable")
    }
}
