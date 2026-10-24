import Foundation
import FinalierProjectFormatKit
import Testing
@testable import Taption

struct FinalierProjectFormatKitBoundaryTests {
    @Test func packageRemainsPlatformAndAppIndependent() throws {
        let files = try Self.swiftFiles(
            under: Self.packageRootURL.appendingPathComponent(
                "Sources/FinalierProjectFormatKit"
            )
        )
        #expect(!files.isEmpty)

        let forbiddenImports = [
            "import SwiftUI", "import UIKit", "import AppKit",
            "import AVFoundation", "import Taption",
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

    /// The package I/O target is app-model-free: file access is allowed there (it
    /// is the one place that owns it) but no UI, media, Photos or app types.
    @Test func packageIOTargetStaysAppAndUIIndependent() throws {
        let files = try Self.swiftFiles(
            under: Self.packageRootURL.appendingPathComponent("Sources/FinalierPackageIO")
        )
        #expect(!files.isEmpty)
        let forbidden = [
            "import SwiftUI", "import UIKit", "import AppKit", "import AVFoundation",
            "import Photos", "import Taption\n", "ContentViewModel", "UndoManager",
        ]
        var violations: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for token in forbidden where source.contains(token) {
                violations.append("\(file.lastPathComponent): \(token)")
            }
        }
        #expect(violations.isEmpty, "Package I/O boundary violations: \(violations)")
    }

    @Test func appCompatibilitySeamUsesPackageDTOs() throws {
        let documents = try Self.appSource("Core/Common/Project/FinalierProjectDocuments.swift")
        let store = try Self.appSource("Core/Common/Project/FinalierProjectStore.swift")
        let local = try Self.appSource("Core/Common/Project/LocalAISSProjectStore.swift")

        #expect(documents.contains("import FinalierProjectFormatKit"))
        #expect(documents.contains("TaptionFinalierDocument("))
        #expect(!documents.contains("struct TaptionFinalierDocument"))
        #expect(store.contains("import FinalierPackageIO"))
        #expect(!store.contains("struct FinalierGenerationInput"))
        #expect(local.contains("FinalierProjectStore."))
        #expect(!local.contains("TaptionProjectAssetManifest"))
    }

    @Test func xcodeAndDependencyCatalogExposeTheShippingProducts() throws {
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
        let rows = entries.filter { $0["name"] as? String == "FinalierProjectFormatKit" }

        #expect(manifest.contains("name: \"FinalierProjectFormatKit\""))
        #expect(manifest.contains(".library(name: \"FinalierProjectFormatKit\""))
        // Read declarations, not prose. The manifest explains this rule in a
        // comment, and a raw substring search would match that explanation
        // instead of a dependency -- which is how this assertion first failed.
        #expect(!Self.strippingLineComments(manifest).contains(".package("))
        #expect(project.contains("relativePath = Packages/FinalierProjectFormatKit;"))
        #expect(project.contains("productName = FinalierProjectFormatKit;"))
        #expect(manifest.contains(".library(name: \"FinalierPackageIO\""))
        #expect(project.contains("productName = FinalierPackageIO;"))
        #expect(rows.count == 1)
        #expect(
            rows.first?["version"] as? String
                == FinalierProjectFormatKitVersion.current
        )
        #expect(rows.first?["scope"] as? String == "shipping")
    }

    /// Drops `//` line comments so an assertion reads declarations. A `//` inside
    /// a string literal would truncate the rest of the line, which can only make
    /// a "must not contain" check less likely to fire, never more.
    private static func strippingLineComments(_ source: String) -> String {
        source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line -> Substring in
                guard let comment = line.range(of: "//") else { return line }
                return line[..<comment.lowerBound]
            }
            .joined(separator: "\n")
    }

    private static var iosRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static var packageRootURL: URL {
        iosRootURL.appendingPathComponent("Packages/FinalierProjectFormatKit")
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
