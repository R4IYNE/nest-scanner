// swift-tools-version:5.9
import PackageDescription

// The app's logic with nothing of Apple's in it, so it is tested on any computer. The app itself is in App/.
let package = Package(
    name: "ScanCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "ScanCore", targets: ["ScanCore"])],
    targets: [
        .target(name: "ScanCore"),
        .executableTarget(name: "MadeUpScan", dependencies: ["ScanCore"]),
        .testTarget(name: "ScanCoreTests", dependencies: ["ScanCore"]),
    ]
)
