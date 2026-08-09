import Foundation
import Testing
@testable import TaptionThemeKit

struct TaptionThemeKitTests {
    private static let themeIDs = [
        "blue", "orange", "green", "yellow", "violet-noir",
        "arctic-blue", "rose-paper", "sage-studio", "warm-sand",
        "lavender-fog", "aurora-contrast", "fluorescent-split",
        "neon-split", "mono-contrast", "cobalt-split",
        "watercolor-split", "amber-shield-light", "amber-shield-dark",
        "blueprint-dark", "pastel-mono-light", "pastel-sky-split"
    ]

    @Test func bundledCatalogOwnsEveryStableThemeAndItemID() {
        let catalog = EditorThemePaletteCatalog.bundled

        #expect(catalog.schemaVersion == 2)
        #expect(catalog.colorGroupOrder == EditorThemeColorGroupID.ordered)
        #expect(catalog.themes.map(\.id) == Self.themeIDs)
        #expect(catalog.themes.count == 21)
        #expect(EditorThemeColorID.requiredThemeIDs.count == 104)

        for theme in catalog.themes {
            #expect(Set(theme.colorGroups.keys) == EditorThemeColorGroupID.required)
            #expect(Set(theme.colors.keys) == EditorThemeColorID.requiredThemeIDs)
            #expect(theme.colors.count == 104)
        }
    }

    @Test func publicRGBResolverKeepsSurfacePolarityAndExactChannels() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        let blueprint = catalog.theme(id: "blueprint-dark")
        let app = blueprint.rgb(EditorThemeColorID.surfaceApp)
        let expectedApp = try EditorThemeRGB(hex: "#0D1826")

        #expect(app == expectedApp)
        #expect(!catalog.globalCanvasUsesLightSurface(themeID: "blueprint-dark"))
        #expect(catalog.itemRGB(
            themeID: "blueprint-dark",
            colorID: EditorThemeColorID.timelineWaveform,
            onLightSurface: false
        ) == blueprint.pairedRGB(
            EditorThemeColorID.timelineWaveform,
            onLightSurface: false
        ))
    }

    @Test func changingOneJSONLeafChangesOnlyThatItem() throws {
        let root = try Self.mutableResourceRoot()
        let themes = try #require(root["themes"] as? NSMutableArray)
        let blue = try #require(themes.firstObject as? NSMutableDictionary)
        let groups = try #require(blue["colorGroups"] as? NSMutableDictionary)
        let timeline = try #require(groups["timeline"] as? NSMutableDictionary)
        let fitDuration = try #require(timeline["fitDuration"] as? NSMutableDictionary)
        fitDuration["onDark"] = "#D946EF"

        let mutated = try EditorThemePaletteCatalog.decode(
            JSONSerialization.data(withJSONObject: root)
        )
        let before = EditorThemePaletteCatalog.bundled.theme(id: "blue")
        let after = mutated.theme(id: "blue")
        let changedKeys = Set(before.colors.keys.filter {
            before.colors[$0] != after.colors[$0]
        })

        #expect(changedKeys == Set(["timeline.fitDuration.onDark"]))
    }

    @Test func validationRejectsAThemeWithAMissingItem() throws {
        let root = try Self.mutableResourceRoot()
        let themes = try #require(root["themes"] as? NSMutableArray)
        let blue = try #require(themes.firstObject as? NSMutableDictionary)
        let groups = try #require(blue["colorGroups"] as? NSMutableDictionary)
        let timeline = try #require(groups["timeline"] as? NSMutableDictionary)
        timeline.removeObject(forKey: "fitDuration")

        #expect(throws: EditorThemePaletteCatalogError.self) {
            try EditorThemePaletteCatalog.decode(
                JSONSerialization.data(withJSONObject: root)
            )
        }
    }

    @Test func packageCoreStaysIndependentOfAppleUIFrameworks() throws {
        let source = try String(
            contentsOf: Self.packageRoot
                .appendingPathComponent("Sources/TaptionThemeKit/EditorThemePaletteCatalog.swift"),
            encoding: .utf8
        )

        #expect(!source.contains("import SwiftUI"))
        #expect(!source.contains("import UIKit"))
        #expect(!source.contains("import AppKit"))
        #expect(!source.contains("Color("))
    }

    private static func mutableResourceRoot() throws -> NSMutableDictionary {
        let data = try Data(contentsOf: packageRoot.appendingPathComponent(
            "Sources/TaptionThemeKit/Resources/editor-theme-palettes.json"
        ))
        return try #require(
            try JSONSerialization.jsonObject(
                with: data,
                options: [.mutableContainers]
            ) as? NSMutableDictionary
        )
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
