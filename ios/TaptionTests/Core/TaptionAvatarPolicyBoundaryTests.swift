import Foundation
import Testing
@testable import Taption

/// Mechanical boundary checks for the UI-free avatar policy package. Image
/// decoding, persistence, subtitle integration and presentation stay in Taption.
struct TaptionAvatarPolicyBoundaryTests {
    private static let forbiddenImportTokens = [
        "import UIKit",
        "import SwiftUI",
        "import AppKit",
        "import CoreGraphics",
        "import ImageIO",
        "import AVFoundation",
        "import Taption",
        "@testable import Taption",
        "canImport(UIKit)",
        "canImport(SwiftUI)",
        "canImport(AppKit)"
    ]

    @Test func avatarPolicyPackageStaysImageRuntimeAndUIFree() throws {
        let packageSourceRoot = Self.packageRootURL
            .appendingPathComponent("Sources/TaptionAvatarPolicy")
        let sourceFiles = try Self.swiftFiles(under: packageSourceRoot)
        #expect(!sourceFiles.isEmpty, "TaptionAvatarPolicy source is missing or empty")

        var violations: [String] = []
        for file in sourceFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in Self.forbiddenImportTokens where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(
            violations.isEmpty,
            "TaptionAvatarPolicy must remain UI/image-runtime free: \(violations.joined(separator: ", "))"
        )
    }

    @Test func appUsesOneAvatarPolicyAdapterAndOneImageDecoderSeam() throws {
        let performance = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Core/Common/Models/SpeakerAvatarPerformance.swift"
            ),
            encoding: .utf8
        )
        let store = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Core/Common/Utilities/SpeakerAvatarPackStore.swift"
            ),
            encoding: .utf8
        )

        #expect(performance.contains("import TaptionAvatarPolicy"))
        #expect(
            performance.contains(
                "TaptionAvatarPolicy.SpeakerAvatarPackCapabilities"
            )
        )
        #expect(
            performance.contains(
                "TaptionAvatarPolicy.SpeakerAvatarCharacterReference"
            )
        )
        #expect(
            performance.contains(
                "TaptionAvatarPolicy.SpeakerAvatarFrameToken.make"
            )
        )
        #expect(
            performance.contains(
                "TaptionAvatarPolicy.SpeakerAvatarTransitionToken.make"
            )
        )
        #expect(
            performance.contains(
                "TaptionAvatarPolicy.SpeakerAvatarStableHash.combine"
            )
        )

        #expect(store.contains("import TaptionAvatarPolicy"))
        #expect(store.contains("SpeakerAvatarSheetPolicy.occupiedTiles("))
        #expect(store.contains("CGImageSourceCreateWithData"))
        #expect(!Self.packageSourcesContain("CGImageSourceCreateWithData"))
    }

    @Test func manifestContractAndXcodeProjectExposeTheAvatarPolicyProduct() throws {
        let manifest = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let contract = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("API_CONTRACT.md"),
            encoding: .utf8
        )
        let project = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "taption.xcodeproj/project.pbxproj"
            ),
            encoding: .utf8
        )

        #expect(manifest.contains("name: \"TaptionAvatarPolicy\""))
        #expect(manifest.contains(".library(name: \"TaptionAvatarPolicy\""))
        #expect(!manifest.contains("dependencies: [\"Taption\"]"))
        #expect(contract.contains("01.00.00"))
        #expect(contract.contains("1800 x 1800"))
        #expect(contract.contains("CoreGraphics"))
        #expect(project.contains("relativePath = Packages/TaptionAvatarPolicy;"))
        #expect(project.contains("productName = TaptionAvatarPolicy;"))
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionAvatarPolicy")
    }

    private static func packageSourcesContain(_ token: String) -> Bool {
        let root = packageRootURL.appendingPathComponent("Sources/TaptionAvatarPolicy")
        guard let files = try? swiftFiles(under: root) else { return false }
        return files.contains { file in
            (try? String(contentsOf: file, encoding: .utf8).contains(token)) == true
        }
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }

        return enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift",
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            else {
                return nil
            }
            return url
        }.sorted { $0.path < $1.path }
    }
}
