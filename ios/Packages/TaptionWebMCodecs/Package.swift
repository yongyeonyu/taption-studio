// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "TaptionWebMCodecs",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        .library(name: "TaptionWebMCodecs", targets: ["TaptionWebMCodecs"])
    ],
    targets: [
        .binaryTarget(
            name: "TaptionWebMCodecs",
            path: "TaptionWebMCodecs.xcframework"
        )
    ]
)
