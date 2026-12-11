// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AirDiceCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    products: [.library(name: "AirDiceCore", targets: ["AirDiceCore"])],
    targets: [
        .target(name: "AirDiceCore", path: "Core"),
        .testTarget(name: "AirDiceCoreTests", dependencies: ["AirDiceCore"], path: "Tests")
    ]
)
