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
        // The strict-concurrency lint is pinned on all four targets:
        // production targets via PackageSettingsTests, test targets via
        // StrictConcurrencyManifestTests (both in DrumPadAppTests), so
        // test-side drift (nonisolated calls into @MainActor code, optional
        // interpolation, global mutable state) fails loudly instead of
        // hiding behind a plain build. One target per line:
        // PackageSettingsTests inspects whole declarations line-wise.
        .target(name: "DrumPadCore", swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]),
        .executableTarget(name: "DrumPadApp", dependencies: ["DrumPadCore"], swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]),
        .testTarget(name: "DrumPadCoreTests", dependencies: ["DrumPadCore"], swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])]),
        .testTarget(name: "DrumPadAppTests", dependencies: ["DrumPadApp"], swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])])
    ]
)
