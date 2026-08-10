// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionCutAnalysisRuntimeV1_1",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionCutAnalysisKit", targets: ["TaptionCutAnalysisKit"])
    ],
    targets: [
        .binaryTarget(
            name: "TaptionCutAnalysisKit",
            path: "TaptionCutAnalysisKit.xcframework"
        )
    ]
)
