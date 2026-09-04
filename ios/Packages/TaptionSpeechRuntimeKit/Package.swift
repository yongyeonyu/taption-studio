// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionSpeechRuntimeKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionSpeechRuntimeKit", targets: ["TaptionSpeechRuntimeKit"])
    ],
    dependencies: [
        .package(
            url: "https://github.com/argmaxinc/argmax-oss-swift.git",
            exact: "1.0.0"
        ),
        .package(
            url: "https://github.com/ml-explore/mlx-swift-lm.git",
            exact: "3.31.4"
        ),
        .package(
            url: "https://github.com/huggingface/swift-transformers.git",
            exact: "1.3.0"
        )
    ],
    targets: [
        .target(
            name: "TaptionSpeechRuntimeKit",
            dependencies: [
                .product(name: "WhisperKit", package: "argmax-oss-swift"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "Tokenizers", package: "swift-transformers")
            ]
        ),
        .testTarget(
            name: "TaptionSpeechRuntimeKitTests",
            dependencies: ["TaptionSpeechRuntimeKit"]
        )
    ]
)
