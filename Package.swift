// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ClackBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "ClackBar", targets: ["ClackBar"])
    ],
    targets: [
        .target(
            name: "ClackBarCore",
            path: "Sources/ClackBar",
            resources: [
                .copy("Resources/SoundPacks")
            ]
        ),
        .executableTarget(
            name: "ClackBar",
            dependencies: ["ClackBarCore"],
            path: "Sources/AppEntry"
        ),
        .testTarget(
            name: "ClackBarTests",
            dependencies: ["ClackBarCore"],
            path: "Tests/ClackBarTests"
        )
    ]
)
