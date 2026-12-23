// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "VigieB",
    platforms: [.macOS(.v26)],
    targets: [.executableTarget(name: "VigieB")],
    swiftLanguageModes: [.v5]
)
