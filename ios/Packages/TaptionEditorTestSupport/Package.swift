// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TaptionEditorTestSupport",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "TaptionEditorTestSupport",
            targets: ["TaptionEditorTestSupport"]
        )
    ],
    targets: [
        .target(name: "TaptionEditorTestSupport"),
        .testTarget(
            name: "TaptionEditorTestSupportTests",
            dependencies: ["TaptionEditorTestSupport"]
        )
    ]
)
