// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Plume",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CMoteur", exclude: ["LibreOfficeKit"]),
        .executableTarget(name: "Plume", dependencies: ["CMoteur"]),
    ]
)
