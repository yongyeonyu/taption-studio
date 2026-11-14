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
        // The encoder core shared with BOKKI Encoder and BOKKI Editor: a sibling checkout reached through the
        // symlink beside this package, the way FinalierProjectFormatKit is.
        .package(path: "../BokkiEncoderKit")
    ],
    targets: [
        .target(
            name: "TaptionVideoOutputKit",
            dependencies: [
                "TaptionSubtitlePolicy",
                .product(name: "BokkiEncoderCore", package: "BokkiEncoderKit")
            ]
        ),
        .testTarget(
            name: "TaptionVideoOutputKitTests",
            dependencies: ["TaptionVideoOutputKit"]
        )
    ]
)
