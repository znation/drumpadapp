// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "DrumPadCore",
    platforms: [
        // The app target (a later milestone) is iPadOS 17+; this pure-logic
        // package declares the lowest supported floor so it also builds and
        // tests on Linux CI and macOS toolchains.
        .macOS(.v13)
    ],
    products: [
        .library(name: "DrumPadCore", targets: ["DrumPadCore"])
    ],
    targets: [
        .target(name: "DrumPadCore"),
        .testTarget(name: "DrumPadCoreTests", dependencies: ["DrumPadCore"])
    ]
)
