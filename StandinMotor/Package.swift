// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StandinMotor",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "StandinMotor", targets: ["StandinMotor"]),
        .library(name: "StandinDosya", targets: ["StandinDosya"]),
    ],
    targets: [
        .target(name: "StandinDosya"),
        .testTarget(name: "StandinDosyaTests", dependencies: ["StandinDosya"]),
        .target(name: "StandinMotor"),
        .testTarget(name: "StandinMotorTests", dependencies: ["StandinMotor"]),
    ],
    swiftLanguageModes: [.v5]
)
