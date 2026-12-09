// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Doon",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "DoonCore", targets: ["DoonCore"]),
    ],
    targets: [
        .target(name: "DoonCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "DoonCoreTests", dependencies: ["DoonCore"]),
    ],
    swiftLanguageModes: [.v5]
)
