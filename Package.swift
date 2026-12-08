// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GridSnap",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "GridSnap", targets: ["GridSnap"]),
    ],
    targets: [
        // Pure logic (grid math, presets, settings model). No AppKit, fully unit-tested.
        .target(name: "GridSnapCore"),
        // The menu-bar app.
        .executableTarget(name: "GridSnap", dependencies: ["GridSnapCore"]),
        .testTarget(name: "GridSnapCoreTests", dependencies: ["GridSnapCore"]),
    ]
)
