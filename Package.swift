// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "OpenCodeTracker",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "OpenCodeTracker", targets: ["OpenCodeTracker"])
    ],
    targets: [
        .executableTarget(name: "OpenCodeTracker")
    ]
)
