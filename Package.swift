// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "LycheeCpp",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.21.0")
    ],
    targets: [
        .executableTarget(
            name: "LycheeCpp",
            dependencies: [.product(name: "SwiftTerm", package: "SwiftTerm")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "LycheeCppTests", dependencies: ["LycheeCpp"])
    ]
)
