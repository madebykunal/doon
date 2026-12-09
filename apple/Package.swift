// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Doon",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "DoonCore", targets: ["DoonCore"]),
        .executable(name: "Doon", targets: ["DoonMac"]),
    ],
    targets: [
        .target(name: "DoonCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "DoonMac", dependencies: ["DoonCore"]),
        .testTarget(name: "DoonCoreTests", dependencies: ["DoonCore"]),
    ]
)
