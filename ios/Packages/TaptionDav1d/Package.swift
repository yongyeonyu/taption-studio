// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TaptionDav1d",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "TaptionDav1d", targets: ["TaptionDav1d"])
    ],
    targets: [
        .binaryTarget(
            name: "TaptionDav1d",
            path: "TaptionDav1d.xcframework"
        )
    ]
)
