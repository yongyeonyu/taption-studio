// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionBottomMenuKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionBottomMenuKit", targets: ["TaptionBottomMenuKit"])
    ],
    targets: [
        .target(name: "TaptionBottomMenuKit"),
        .testTarget(
            name: "TaptionBottomMenuKitTests",
            dependencies: ["TaptionBottomMenuKit"]
        )
    ]
)
