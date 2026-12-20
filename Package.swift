// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Lastre",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Lastre",
            dependencies: ["LastreCore"],
            resources: [.process("Resources")]
        ),
        .target(name: "LastreCore"),
        .testTarget(name: "LastreCoreTests", dependencies: ["LastreCore"]),
    ]
)
