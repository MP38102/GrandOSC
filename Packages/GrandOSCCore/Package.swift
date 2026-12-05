// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GrandOSCCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "GrandOSCCore", targets: ["GrandOSCCore"])],
    targets: [
        .target(name: "GrandOSCCore"),
        .testTarget(name: "GrandOSCCoreTests", dependencies: ["GrandOSCCore"]),
    ]
)
