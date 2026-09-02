// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TaptionVADRuntime",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TaptionVADRuntime", targets: ["TaptionVADRuntime"])
    ],
    targets: [
        .target(
            name: "CTaptionVADRuntime",
            path: "Sources/CTaptionVADRuntime",
            exclude: [
                "libfvad/AUTHORS",
                "libfvad/LICENSE",
                "libfvad/PATENTS",
                "libfvad/SOURCE.md",
            ],
            publicHeadersPath: "include",
            cSettings: [
                .headerSearchPath("libfvad/include"),
                .headerSearchPath("libfvad/src"),
                .headerSearchPath("libfvad/src/signal_processing"),
                .headerSearchPath("libfvad/src/vad"),
            ]
        ),
        .target(
            name: "TaptionVADRuntime",
            dependencies: ["CTaptionVADRuntime"]
        ),
        .testTarget(
            name: "TaptionVADRuntimeTests",
            dependencies: ["TaptionVADRuntime"]
        ),
    ],
    cLanguageStandard: .gnu17
)
