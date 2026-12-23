// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Vigie",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "VigieCore"),
        .executableTarget(name: "Vigie", dependencies: ["VigieCore"]),
        .testTarget(name: "VigieCoreTests", dependencies: ["VigieCore"]),
    ]
)
