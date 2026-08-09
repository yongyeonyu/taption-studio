// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionThemeKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionThemeKit", targets: ["TaptionThemeKit"])
    ],
    targets: [
        .target(
            name: "TaptionThemeKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "TaptionThemeKitTests",
            dependencies: ["TaptionThemeKit"]
        )
    ]
)
