// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionCutAnalysisKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionCutAnalysisKit", targets: ["TaptionCutAnalysisKit"]),
        .executable(name: "TaptionCutLab", targets: ["TaptionCutLab"])
    ],
    targets: [
        .target(
            name: "TaptionCutAnalysisKit",
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "TaptionCutLab",
            dependencies: ["TaptionCutAnalysisKit"]
        ),
        .testTarget(
            name: "TaptionCutAnalysisKitTests",
            dependencies: ["TaptionCutAnalysisKit"]
        )
    ]
)
