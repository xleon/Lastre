// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "Lastre",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.27.0"),
    ],
    targets: [
        .executableTarget(
            name: "Lastre",
            dependencies: [
                "LastreCore",
                "LastreFeatures",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ],
            resources: [.process("Resources")]
        ),
        .target(
            name: "LastreFeatures",
            dependencies: [
                "LastreCore",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ]
        ),
        .target(name: "LastreCore"),
        .testTarget(name: "LastreCoreTests", dependencies: ["LastreCore"]),
        .testTarget(
            name: "LastreFeaturesTests",
            dependencies: [
                "LastreFeatures",
                .product(name: "ComposableArchitecture", package: "swift-composable-architecture"),
            ]
        ),
    ]
)
