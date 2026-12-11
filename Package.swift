// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DrumPadCore",
    platforms: [
        // The DrumPadApp target is iPadOS 17+ (it also builds for macOS via
        // SwiftUI); DrumPadCore itself stays pure logic so it also builds and
        // tests at this floor on other toolchains.
        .macOS(.v13),
        .iOS(.v17)
    ],
    products: [
        .library(name: "DrumPadCore", targets: ["DrumPadCore"]),
        .executable(name: "DrumPadApp", targets: ["DrumPadApp"])
    ],
    targets: [
        // The strict-concurrency lint is pinned for both production targets
        // only (see PackageSettingsTests in DrumPadAppTests); test targets
        // stay unflagged so `swift test` output is unchanged. One target per
        // line: PackageSettingsTests inspects whole declarations line-wise.
        .target(name: "DrumPadCore", swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]),
        .executableTarget(name: "DrumPadApp", dependencies: ["DrumPadCore"], swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]),
        .testTarget(name: "DrumPadCoreTests", dependencies: ["DrumPadCore"]),
        .testTarget(name: "DrumPadAppTests", dependencies: ["DrumPadApp"])
    ]
)
