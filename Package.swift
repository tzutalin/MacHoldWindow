// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "HoldWindow",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "HoldWindowCore"),
        .executableTarget(name: "HoldWindow", dependencies: ["HoldWindowCore"]),
        .testTarget(name: "HoldWindowCoreTests", dependencies: ["HoldWindowCore"]),
    ]
)
