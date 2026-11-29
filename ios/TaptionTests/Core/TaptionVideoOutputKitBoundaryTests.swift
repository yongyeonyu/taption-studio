import Foundation
import Testing
@testable import Taption

struct TaptionVideoOutputKitBoundaryTests {
    @Test func packageStaysAppPresentationAndDeliveryFree() throws {
        let sourceFiles = try Self.swiftFiles(
            under: Self.packageRootURL.appendingPathComponent("Sources/TaptionVideoOutputKit")
        )
        #expect(!sourceFiles.isEmpty)
        let forbiddenImports: Set<String> = [
            "import Taption",
            "@testable import Taption",
            "import SwiftUI",
            "import UIKit",
            "import AppKit",
            "import Photos"
        ]
        let forbiddenSymbols = [
            "ContentViewModel",
            "EditorInterfaceSettings",
            "VideoFileMetadata",
            "securityScoped"
        ]
        var violations: [String] = []
        for file in sourceFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            let importLines = Set(source.split(separator: "\n").map {
                $0.trimmingCharacters(in: .whitespaces)
            })
            for token in forbiddenImports where importLines.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
            for token in forbiddenSymbols where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(violations.isEmpty, "Output package boundary violations: \(violations)")
    }

    @Test func dependencyDirectionAndXcodeLinkageAreExplicit() throws {
        let manifest = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let project = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent("taption.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )

        #expect(manifest.contains("name: \"TaptionVideoOutputKit\""))
        #expect(manifest.contains(".package(path: \"../TaptionSubtitlePolicy\")"))
        #expect(manifest.contains("\"TaptionSubtitlePolicy\","))
        #expect(manifest.contains(".product(name: \"BokkiEncoderCore\", package: \"bokki-encoder-kit\")"))
        #expect(!manifest.contains("TaptionCoreEngine"))
        #expect(project.contains("relativePath = Packages/TaptionVideoOutputKit;"))
        #expect(project.contains("productName = TaptionVideoOutputKit;"))
    }

    @Test func appRenderersConsumePackageRuntimeAndPolicies() throws {
        let subtitleRenderer = try Self.appSource("Core/Release/Export/SubtitleVideoExportRenderer.swift")
        let burnedRenderer = try Self.appSource("Core/Release/Export/BurnedSubtitleVideoExportRenderer.swift")
        let overlayAdapter = try Self.appSource("Core/Release/Export/ExportOverlayComposition.swift")

        #expect(subtitleRenderer.contains("import TaptionVideoOutputKit"))
        #expect(subtitleRenderer.contains("HardwareVideoEncoder"))
        #expect(burnedRenderer.contains("import TaptionVideoOutputKit"))
        #expect(burnedRenderer.contains("HardwareVideoEncoder"))
        #expect(burnedRenderer.contains("HardwareVideoCompositor"))
        #expect(overlayAdapter.contains("TaptionVideoOutputKit.ExportOverlayCompositionPlan"))
        #expect(!burnedRenderer.contains("VTCompressionSessionCreate"))
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionVideoOutputKit")
    }

    private static func appSource(_ path: String) throws -> String {
        try String(
            contentsOf: iosRootURL.appendingPathComponent("Taption/\(path)"),
            encoding: .utf8
        )
    }

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey]
        ) else { return [] }
        return enumerator.compactMap { element in
            guard let url = element as? URL,
                  url.pathExtension == "swift",
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
            else { return nil }
            return url
        }.sorted { $0.path < $1.path }
    }
}
