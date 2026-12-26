// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Dwindle",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Dwindle"),
        .testTarget(name: "DwindleTests", dependencies: ["Dwindle"])
    ],
    swiftLanguageModes: [.v5]
)
