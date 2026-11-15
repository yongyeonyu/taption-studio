// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionVideoOutputKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionVideoOutputKit", targets: ["TaptionVideoOutputKit"])
    ],
    dependencies: [
        .package(path: "../TaptionSubtitlePolicy"),
        // The encoder core shared with BOKKI Encoder and BOKKI Editor, pinned to one version in its own repository.
        .package(url: "https://github.com/yongyeonyu/bokki-encoder-kit.git", exact: "1.0.0")
    ],
    targets: [
        .target(
            name: "TaptionVideoOutputKit",
            dependencies: [
                "TaptionSubtitlePolicy",
                .product(name: "BokkiEncoderCore", package: "bokki-encoder-kit")
            ]
        ),
        .testTarget(
            name: "TaptionVideoOutputKitTests",
            dependencies: ["TaptionVideoOutputKit"]
        )
    ]
)
