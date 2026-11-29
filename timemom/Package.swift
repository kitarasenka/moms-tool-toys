// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "TimeMom",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "TimeMom", path: "Sources/TimeMom")
    ]
)
