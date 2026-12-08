// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MandelbrotExplorer",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MandelbrotCore",
            targets: ["MandelbrotCore"]
        ),
        .executable(
            name: "MandelbrotApp",
            targets: ["MandelbrotApp"]
        ),
    ],
    targets: [
        .target(
            name: "MandelbrotCore"
        ),
        .executableTarget(
            name: "MandelbrotApp",
            dependencies: ["MandelbrotCore"]
        ),
        .testTarget(
            name: "MandelbrotCoreTests",
            dependencies: ["MandelbrotCore"]
        ),
    ]
)
