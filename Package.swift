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
        .target(name: "DrumPadCore"),
        .executableTarget(name: "DrumPadApp", dependencies: ["DrumPadCore"]),
        .testTarget(name: "DrumPadCoreTests", dependencies: ["DrumPadCore"]),
        .testTarget(name: "DrumPadAppTests", dependencies: ["DrumPadApp"])
    ]
)
