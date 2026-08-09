// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionAvatarPolicy",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionAvatarPolicy", targets: ["TaptionAvatarPolicy"])
    ],
    targets: [
        .target(name: "TaptionAvatarPolicy"),
        .testTarget(
            name: "TaptionAvatarPolicyTests",
            dependencies: ["TaptionAvatarPolicy"]
        )
    ]
)
