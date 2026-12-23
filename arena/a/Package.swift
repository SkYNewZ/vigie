// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Vigie-A",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "VigieCore"),
        .executableTarget(name: "Vigie-A", dependencies: ["VigieCore"]),
        .testTarget(name: "VigieCoreTests", dependencies: ["VigieCore"]),
    ]
)
