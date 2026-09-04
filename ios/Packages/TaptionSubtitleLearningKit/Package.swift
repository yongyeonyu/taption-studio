// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionSubtitleLearningKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionSubtitleLearningKit", targets: ["TaptionSubtitleLearningKit"])
    ],
    dependencies: [
        .package(path: "../TaptionSubtitlePolicy")
    ],
    targets: [
        .target(
            name: "TaptionSubtitleLearningKit",
            dependencies: ["TaptionSubtitlePolicy"]
        ),
        .testTarget(
            name: "TaptionSubtitleLearningKitTests",
            dependencies: ["TaptionSubtitleLearningKit"],
            resources: [.copy("Fixtures/fit_parity_v1.json")]
        )
    ]
)
