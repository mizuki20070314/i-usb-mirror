// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MirrorCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(name: "MirrorCore", targets: ["MirrorCore"])
    ],
    targets: [
        .target(
            name: "MirrorCore",
            path: "Sources/MirrorCore"
        ),
        .testTarget(
            name: "MirrorCoreTests",
            dependencies: ["MirrorCore"],
            path: "Tests/MirrorCoreTests"
        )
    ]
)
