// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HexIt",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "HexItCore",
            targets: ["HexItCore"]
        ),
        .executable(
            name: "HexIt",
            targets: ["HexIt"]
        )
    ],
    targets: [
        .target(
            name: "HexItCore",
            path: "Sources/HexItCore"
        ),
        .executableTarget(
            name: "HexIt",
            dependencies: ["HexItCore"],
            path: "Sources/HexIt",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "HexItCoreTests",
            dependencies: ["HexItCore"],
            path: "Tests/HexItCoreTests"
        )
    ]
)
