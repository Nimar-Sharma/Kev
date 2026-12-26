// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kev",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "Kev"),
        .testTarget(name: "KevTests", dependencies: ["Kev"])
    ]
)
