// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "GrimoireShell",
    platforms: [.macOS(.v27), .iOS(.v27)],
    products: [
        .library(name: "GrimoireShell", targets: ["GrimoireShell"])
    ],
    dependencies: [
        .package(path: "../GrimoireCore"),
        .package(path: "../GrimoireEditor"),
        .package(path: "../GrimoireIntelligence"),
    ],
    targets: [
        .target(
            name: "GrimoireShell",
            dependencies: ["GrimoireCore", "GrimoireEditor", "GrimoireIntelligence"]
        ),
        .testTarget(
            name: "GrimoireShellTests",
            dependencies: ["GrimoireShell"]
        ),
    ]
)
