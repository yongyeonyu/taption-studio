// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionProjectFormatKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionProjectFormatKit", targets: ["TaptionProjectFormatKit"])
    ],
    targets: [
        .target(name: "TaptionProjectFormatKit"),
        .testTarget(
            name: "TaptionProjectFormatKitTests",
            dependencies: ["TaptionProjectFormatKit"]
        )
    ]
)
