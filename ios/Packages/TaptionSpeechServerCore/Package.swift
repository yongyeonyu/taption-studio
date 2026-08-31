// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionSpeechServerCore",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "TaptionSpeechServerCore", targets: ["TaptionSpeechServerCore"]),
        .executable(name: "TaptionSpeechServerCLI", targets: ["TaptionSpeechServerCLI"])
    ],
    dependencies: [
        .package(path: "../TaptionCoreEngine")
    ],
    targets: [
        .target(
            name: "TaptionSpeechServerCore",
            dependencies: [
                .product(name: "TaptionCoreEngine", package: "TaptionCoreEngine")
            ]
        ),
        .executableTarget(
            name: "TaptionSpeechServerCLI",
            dependencies: ["TaptionSpeechServerCore"]
        ),
        .testTarget(
            name: "TaptionSpeechServerCoreTests",
            dependencies: ["TaptionSpeechServerCore"]
        )
    ]
)
