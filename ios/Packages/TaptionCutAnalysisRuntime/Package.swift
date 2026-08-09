// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionCutAnalysisRuntime",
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
