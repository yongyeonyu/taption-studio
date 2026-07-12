// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionSubtitlePolicy",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionSubtitlePolicy", targets: ["TaptionSubtitlePolicy"])
    ],
    targets: [
        .target(name: "TaptionSubtitlePolicy"),
        .testTarget(
            name: "TaptionSubtitlePolicyTests",
            dependencies: ["TaptionSubtitlePolicy"]
        )
    ]
)
