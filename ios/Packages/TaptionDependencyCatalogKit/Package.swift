// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionDependencyCatalogKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionDependencyCatalogKit", targets: ["TaptionDependencyCatalogKit"])
    ],
    targets: [
        .target(name: "TaptionDependencyCatalogKit"),
        .testTarget(
            name: "TaptionDependencyCatalogKitTests",
            dependencies: ["TaptionDependencyCatalogKit"]
        )
    ]
)
