// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GenuiKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "GenuiKit", targets: ["GenuiKit"]),
        .library(name: "GenuiWidget", targets: ["GenuiWidget"]),
    ],
    targets: [
        .target(name: "GenuiKit"),
        .target(name: "GenuiWidget"),
        .testTarget(
            name: "GenuiKitTests",
            dependencies: ["GenuiKit"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "GenuiWidgetTests",
            dependencies: ["GenuiWidget"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
