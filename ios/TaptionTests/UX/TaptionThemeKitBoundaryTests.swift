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
        #expect(!playheadSource.contains("import TaptionThemeKit"))
        #expect(playheadSource.contains("EditorChromePalette.runtimeMirror.playheadRestingAccent"))
        #expect(!playheadSource.contains("EditorThemePaletteCatalog.bundled"))
        #expect(!playheadSource.contains("currentTheme.rawValue"))
    }

    @Test func xcodeLinksThePackageInsteadOfCopyingThemeJSONPerTarget() throws {
        let project = try Self.source("taption.xcodeproj/project.pbxproj")

        #expect(project.contains("relativePath = Packages/TaptionThemeKit;"))
        #expect(project.contains("productName = TaptionThemeKit;"))
        #expect(!project.contains("editor-theme-palettes.json in Resources"))
        #expect(!project.contains("design-assets/Themes/editor-theme-palettes.json"))
        #expect(!project.contains("taption-design-tokens.json in Resources"))
    }

    @Test func nonColorDesignTokensStayUIFreeAndAppMetricsAreAdapters() throws {
        let packageSource = try Self.source(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/TaptionDesignTokenCatalog.swift"
        )
        let settingsPackageSource = try Self.source(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/TaptionSettingsComponentTokens.swift"
        )
        let metricsSource = try Self.source(
            "Taption/UI/Common/TaptionControlMetrics.swift"
        )
        let buttonSource = try Self.source(
            "Taption/UI/Common/TaptionButtonFamilyMetrics.swift"
        )

        #expect(packageSource.contains("public struct TaptionDesignTokenCatalog"))
        #expect(packageSource.contains("Bundle.module"))
        #expect(!packageSource.contains("import SwiftUI"))
        #expect(!packageSource.contains("import UIKit"))
        #expect(!packageSource.contains("import AppKit"))
        #expect(settingsPackageSource.contains("public struct TaptionSettingsComponentTokens"))
        #expect(!settingsPackageSource.contains("import SwiftUI"))
        #expect(!settingsPackageSource.contains("import UIKit"))
        #expect(metricsSource.contains("TaptionDesignTokenCatalog.bundled"))
        #expect(metricsSource.contains("TaptionDesignTokens.semantic"))
        #expect(metricsSource.contains("TaptionDesignTokens.components.settings"))
        #expect(buttonSource.contains("TaptionDesignTokens.components.button(packagedRole)"))
    }

    @Test func themeJSONHasOneCanonicalPackageLocation() {
        let packaged = Self.iosRoot.appendingPathComponent(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
        )
        let formerAppResource = Self.iosRoot.appendingPathComponent(
            "design-assets/Themes/editor-theme-palettes.json"
        )
        let designTokens = Self.iosRoot.appendingPathComponent(
            "Packages/TaptionThemeKit/Sources/TaptionThemeKit/Resources/taption-design-tokens.json"
        )

        #expect(FileManager.default.fileExists(atPath: packaged.path))
        #expect(FileManager.default.fileExists(atPath: designTokens.path))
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
