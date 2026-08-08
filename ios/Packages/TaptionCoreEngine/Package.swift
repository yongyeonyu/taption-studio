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
            dependencies: ["TaptionWaveformRuntime"],
            path: "Sources/TaptionCoreEngine",
            exclude: [
                "Waveform/WaveformRasterSafeWindowPolicy.swift",
                "Waveform/WaveformRetainedPagePlan.swift"
            ]
        ),
        .binaryTarget(
            name: "TaptionWaveformRuntime",
            path: "Binaries/TaptionWaveformRuntime.xcframework"
        ),
        .testTarget(
            name: "TaptionCoreEngineTests",
            dependencies: ["TaptionCoreEngine"]
        )
    ]
)
