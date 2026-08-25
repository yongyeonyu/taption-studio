// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionVideoOutputKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionVideoOutputKit", targets: ["TaptionVideoOutputKit"])
    ],
    dependencies: [
        .package(path: "../TaptionSubtitlePolicy")
    ],
    targets: [
        .target(
            name: "TaptionVideoOutputKit",
            dependencies: ["TaptionSubtitlePolicy"]
        ),
        .testTarget(
            name: "TaptionVideoOutputKitTests",
            dependencies: ["TaptionVideoOutputKit"]
        )
    ]
)
