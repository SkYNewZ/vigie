// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VigieC",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "VigieCore"),
        .executableTarget(name: "VigieC", dependencies: ["VigieCore"]),
        .testTarget(name: "VigieCoreTests", dependencies: ["VigieCore"]),
    ]
)
