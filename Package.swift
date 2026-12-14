// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LycheeCpp",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "LycheeCpp", swiftSettings: [.defaultIsolation(MainActor.self)]),
        .testTarget(name: "LycheeCppTests", dependencies: ["LycheeCpp"])
    ]
)
