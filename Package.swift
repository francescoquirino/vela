// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Vela",
    platforms: [.macOS(.v15)],
    targets: [
        .executableTarget(name: "Vela", path: "Sources/Vela")
    ],
    swiftLanguageModes: [.v5]
)
