// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Standin",
    platforms: [.macOS(.v13)],
    dependencies: [.package(path: "../StandinMotor")],
    targets: [.executableTarget(name: "Standin", dependencies: [
        .product(name: "StandinMotor", package: "StandinMotor"), .product(name: "StandinDosya", package: "StandinMotor")])],
    swiftLanguageModes: [.v5]
)
