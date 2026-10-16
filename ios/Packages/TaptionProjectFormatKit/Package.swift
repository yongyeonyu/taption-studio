// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionProjectFormatKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionProjectFormatKit", targets: ["TaptionProjectFormatKit"]),
        .library(name: "TaptionFinalierPackageIO", targets: ["TaptionFinalierPackageIO"])
    ],
    targets: [
        .target(name: "TaptionProjectFormatKit"),
        .target(
            name: "TaptionFinalierPackageIO",
            dependencies: ["TaptionProjectFormatKit"]
        ),
        .testTarget(
            name: "TaptionProjectFormatKitTests",
            dependencies: ["TaptionProjectFormatKit"]
        ),
        .testTarget(
            name: "TaptionFinalierPackageIOTests",
            dependencies: ["TaptionFinalierPackageIO", "TaptionProjectFormatKit"]
        )
    ]
)
