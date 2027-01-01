// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GenuiKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "GenuiKit", targets: ["GenuiKit"]),
    ],
    targets: [
        .target(name: "GenuiKit"),
        .testTarget(
            name: "GenuiKitTests",
            dependencies: ["GenuiKit"],
            resources: [.copy("Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
