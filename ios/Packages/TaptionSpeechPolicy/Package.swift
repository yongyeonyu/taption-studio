// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionSpeechPolicy",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionSpeechPolicy", targets: ["TaptionSpeechPolicy"])
    ],
    targets: [
        .target(name: "TaptionSpeechPolicy"),
        .testTarget(
            name: "TaptionSpeechPolicyTests",
            dependencies: ["TaptionSpeechPolicy"]
        )
    ]
)
