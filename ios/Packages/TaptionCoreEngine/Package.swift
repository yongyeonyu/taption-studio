// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionCoreEngine",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionCoreEngine", targets: ["TaptionCoreEngine"])
    ],
    targets: [
        .target(
            name: "TaptionCoreEngine",
            path: "Sources/TaptionCoreEngine"
        ),
        .testTarget(
            name: "TaptionCoreEngineTests",
            dependencies: ["TaptionCoreEngine"]
        )
    ]
)
