// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GrandOSCCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "GrandOSCCore", targets: ["GrandOSCCore"]),
        .library(name: "LuTTCore", targets: ["LuTTCore"]),
    ],
    targets: [
        .target(name: "GrandOSCCore"),
        .target(name: "LuTTCore"),
        .testTarget(name: "GrandOSCCoreTests", dependencies: ["GrandOSCCore"]),
        .testTarget(name: "LuTTCoreTests", dependencies: ["LuTTCore"]),
    ]
)
