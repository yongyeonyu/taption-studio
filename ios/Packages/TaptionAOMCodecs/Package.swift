// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TaptionAOMCodecs",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "TaptionAOMCodecs", targets: ["TaptionAOMCodecs"])
    ],
    targets: [
        .binaryTarget(
            name: "TaptionAOMCodecs",
            path: "TaptionAOMCodecs.xcframework"
        )
    ]
)
