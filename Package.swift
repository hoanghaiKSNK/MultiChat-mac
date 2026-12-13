// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "HopTinNhan",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "HopTinNhan", path: "Sources/HopTinNhan"),
        .testTarget(name: "HopTinNhanTests", dependencies: ["HopTinNhan"], path: "Tests/HopTinNhanTests"),
    ]
)
