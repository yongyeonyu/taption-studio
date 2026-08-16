import Foundation
import Testing
@testable import Taption

struct TaptionThemeKitBoundaryTests {
    @Test func packageCoreAndAppAdapterOwnSeparateResponsibilities() throws {
        let packageSource = try Self.source(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/EditorThemePaletteCatalog.swift"
        )
        let adapterSource = try Self.source(
            "Taption/UX/Common/EditorThemePaletteCatalog.swift"
        )

        #expect(packageSource.contains("public struct EditorThemePaletteCatalog"))
        #expect(packageSource.contains("Bundle.module"))
        #expect(!packageSource.contains("import SwiftUI"))
        #expect(!packageSource.contains("import UIKit"))
        #expect(adapterSource.contains("import TaptionThemeKit"))
        #expect(adapterSource.contains("extension Color"))
        #expect(adapterSource.contains("typealias EditorThemePaletteCatalog"))

        let playheadSource = try Self.source(
            "Taption/UI/Release/PlayheadVisualColor.swift"
        )
        #expect(playheadSource.contains("import TaptionThemeKit"))
        #expect(playheadSource.contains("EditorThemePaletteCatalog.bundled.itemColor"))
    }

    @Test func xcodeLinksThePackageInsteadOfCopyingThemeJSONPerTarget() throws {
        let project = try Self.source("taption.xcodeproj/project.pbxproj")

        #expect(project.contains("relativePath = Packages/TaptionThemeKit;"))
        #expect(project.contains("productName = TaptionThemeKit;"))
        #expect(!project.contains("editor-theme-palettes.json in Resources"))
        #expect(!project.contains("design-assets/Themes/editor-theme-palettes.json"))
    }

    @Test func themeJSONHasOneCanonicalPackageLocation() {
        let packaged = Self.iosRoot.appendingPathComponent(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
        )
        let formerAppResource = Self.iosRoot.appendingPathComponent(
            "design-assets/Themes/editor-theme-palettes.json"
        )

        #expect(FileManager.default.fileExists(atPath: packaged.path))
        #expect(!FileManager.default.fileExists(atPath: formerAppResource.path))
    }

    private static func source(_ relativePath: String) throws -> String {
        try String(
            contentsOf: iosRoot.appendingPathComponent(relativePath),
            encoding: .utf8
        )
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
