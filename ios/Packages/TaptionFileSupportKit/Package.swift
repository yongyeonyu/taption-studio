// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionFileSupportKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionFileSupportKit", targets: ["TaptionFileSupportKit"])
    ],
    targets: [
        .target(name: "TaptionFileSupportKit"),
        .testTarget(
            name: "TaptionFileSupportKitTests",
            dependencies: ["TaptionFileSupportKit"]
        )
    ]
)
