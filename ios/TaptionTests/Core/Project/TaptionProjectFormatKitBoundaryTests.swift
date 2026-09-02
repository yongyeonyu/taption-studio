import Foundation
import TaptionProjectFormatKit
import Testing
@testable import Taption

struct TaptionProjectFormatKitBoundaryTests {
    @Test func packageRemainsFoundationOnlyAndAppIndependent() throws {
        let files = try Self.swiftFiles(
            under: Self.packageRootURL.appendingPathComponent(
                "Sources/TaptionProjectFormatKit"
            )
        )
        #expect(!files.isEmpty)

        let forbiddenImports = [
            "import SwiftUI", "import UIKit", "import AppKit",
            "import AVFoundation", "import CryptoKit", "import Taption",
        ]
        let forbiddenSymbols = [
            "ContentViewModel", "FileManager", "securityScoped",
            "UndoManager", "Photos",
        ]
        var violations: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in forbiddenImports where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
            for token in forbiddenSymbols where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(violations.isEmpty, "Project-format boundary violations: \(violations)")
    }

    @Test func appCompatibilitySeamUsesPackageDTOs() throws {
        let aliases = try Self.appSource(
            "Core/Common/Project/TaptionProjectFormatAliases.swift"
        )
        let writer = try Self.appSource(
            "Core/Common/Project/TaptionFCPXMLProjectWriter.swift"
        )
        let store = try Self.appSource(
            "Core/Common/Project/LocalAISSProjectStore.swift"
        )

        #expect(aliases.contains("import TaptionProjectFormatKit"))
        #expect(
            aliases.contains(
                "typealias TaptionFCPXMLProjectManifest = TaptionProjectAssetManifest"
            )
        )
        #expect(
            aliases.contains(
                "typealias TaptionProjectBrowserMetadata = TaptionProjectBrowserMetadataRecord"
            )
        )
        #expect(!writer.contains("struct TaptionFCPXMLProjectManifest"))
        #expect(!store.contains("struct TaptionProjectBrowserMetadata"))
        #expect(writer.contains("import TaptionProjectFormatKit"))
        #expect(store.contains("import TaptionProjectFormatKit"))
        #expect(writer.contains("manifest.matches(projectFilename:"))
        #expect(store.contains("manifest.renamingProject("))
    }

    @Test func xcodeAndDependencyCatalogExposeOneShippingProduct() throws {
        let manifest = try String(
            contentsOf: Self.packageRootURL.appendingPathComponent("Package.swift"),
            encoding: .utf8
        )
        let project = try String(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "taption.xcodeproj/project.pbxproj"
            ),
            encoding: .utf8
        )
        let catalogData = try Data(
            contentsOf: Self.iosRootURL.appendingPathComponent(
                "Taption/Resources/DependencyVersions.json"
            )
        )
        let catalog = try #require(
            JSONSerialization.jsonObject(with: catalogData) as? [String: Any]
        )
        let entries = try #require(catalog["entries"] as? [[String: Any]])
        let rows = entries.filter { $0["name"] as? String == "TaptionProjectFormatKit" }

        #expect(manifest.contains("name: \"TaptionProjectFormatKit\""))
        #expect(manifest.contains(".library(name: \"TaptionProjectFormatKit\""))
        #expect(!manifest.contains(".package("))
        #expect(project.contains("relativePath = Packages/TaptionProjectFormatKit;"))
        #expect(project.contains("productName = TaptionProjectFormatKit;"))
        #expect(rows.count == 1)
        #expect(
            rows.first?["version"] as? String
                == TaptionProjectFormatKitVersion.current
        )
        #expect(rows.first?["scope"] as? String == "shipping")
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/TaptionProjectFormatKit")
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
                  (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile)
                    == true
            else { return nil }
            return url
        }.sorted { $0.path < $1.path }
    }
}
