// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "aidu",
    platforms: [.macOS(.v15)],
    targets: [
        // The one question that goes through a framework Apple doesn't document, in Objective-C so
        // an exception from it can be caught.
        .target(name: "AssetInventory"),
        .target(name: "AiduCore", dependencies: ["AssetInventory"]),
        .executableTarget(name: "aidu", dependencies: ["AiduCore"]),
        .testTarget(name: "AiduCoreTests", dependencies: ["AiduCore"]),
    ]
)
