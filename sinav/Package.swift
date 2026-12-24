// swift-tools-version: 6.2
import PackageDescription
import Foundation
// MOTOR: sınanacak StandinMotor paketinin klasörü (klasör adı paket kimliği olur).
let motor = ProcessInfo.processInfo.environment["MOTOR"] ?? "../StandinMotor"
let kimlik = URL(fileURLWithPath: motor).lastPathComponent
let package = Package(name: "Sinav", platforms: [.macOS(.v13)],
    dependencies: [.package(path: motor)],
    targets: [.executableTarget(name: "Sinav", dependencies: [.product(name: "StandinMotor", package: kimlik)])],
    swiftLanguageModes: [.v5])
