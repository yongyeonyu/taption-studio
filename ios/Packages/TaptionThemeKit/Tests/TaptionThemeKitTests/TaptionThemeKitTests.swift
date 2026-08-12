import Foundation
import Testing
@testable import TaptionThemeKit

struct TaptionThemeKitTests {
    @Test func boundaryHandlePolicyUsesCatalogRolesAndStableGeometry() {
        let colors = EditorThemePaletteCatalog.bundled.subtitleBoundaryHandleColors(
            themeID: "blue",
            onLightSurface: false
        )
        let moving = PackagedSubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: false,
            isMovingMode: true,
            colors: colors
        )
        #expect(moving.fill == colors.moving)
        #expect(moving.emphasis == .moving)
        #expect(PackagedSubtitleBoundaryArrowMetrics.visibleWidth == 24)
        #expect(PackagedSubtitleBoundaryArrowMetrics.headToNeckWidthRatio == 0.5)
    }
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
        for filename in [
            "EditorThemePaletteCatalog.swift",
            "EditorThemeColorMath.swift"
        ] {
            let source = try String(
                contentsOf: Self.packageRoot
                    .appendingPathComponent("Sources/TaptionThemeKit")
                    .appendingPathComponent(filename),
                encoding: .utf8
            )

            #expect(!source.contains("import SwiftUI"))
            #expect(!source.contains("import UIKit"))
            #expect(!source.contains("import AppKit"))
            #expect(!source.contains(" Color("))
        }
    }

    @Test func themeColorMathOwnsQuantizationContrastAndComplementArithmetic() {
        let black = EditorThemeColorMath.QuantizedColor(
            red: 0,
            green: 0,
            blue: 0,
            alpha: 1_000
        )
        let white = EditorThemeColorMath.QuantizedColor(
            red: 255,
            green: 255,
            blue: 255,
            alpha: 1_000
        )
        let red = EditorThemeColorMath.color(
            hue: 0,
            saturation: 1,
            value: 1
        )

        #expect(EditorThemeColorMath.quantize(0.5, scale: 255) == 128)
        #expect(EditorThemeColorMath.contrastRatio(of: white, on: black) == 21)
        #expect(red.hexString == "#FF0000")
        #expect(EditorThemeColorMath.hueDegrees(red) == 0)
        #expect(EditorThemeColorMath.hueDistanceDegrees(350, 10) == 20)
    }

    @Test func lowBlueContractLivesWithThemeColorMath() {
        #expect(EditorThemeColorMath.satisfiesLowBlueContract(
            red: 1,
            green: 0.8,
            blue: 0.5
        ))
        #expect(!EditorThemeColorMath.satisfiesLowBlueContract(
            red: 0.5,
            green: 0.8,
            blue: 0.6
        ))
    }

    @Test func semanticTimelineColorsLiveInThemeKitWithPinnedPolarityAndAlpha() {
        let lightSubtitle = EditorThemeSemanticColors
            .globalCanvasSubtitleAccent(usesLightAppearance: true)
        let lightSilence = EditorThemeSemanticColors
            .globalCanvasSilenceAccent(usesLightAppearance: true)
        let darkSubtitle = EditorThemeSemanticColors
            .globalCanvasSubtitleAccent(usesLightAppearance: false)
        let darkSilence = EditorThemeSemanticColors
            .globalCanvasSilenceAccent(usesLightAppearance: false)

        #expect(lightSubtitle.hexString == "#0040A1")
        #expect(lightSilence.hexString == "#B31A14")
        #expect(darkSubtitle.hexString == "#4FC7FF")
        #expect(darkSilence.hexString == "#FFD91A")
        #expect(EditorThemeColorMath.channelDistance(lightSubtitle, lightSilence) >= 140)
        #expect(EditorThemeColorMath.channelDistance(darkSubtitle, darkSilence) >= 170)
        #expect(EditorThemeSemanticColors
            .selectedSubtitleSegmentFill(usesLightAppearance: true).alpha == 240)
        #expect(EditorThemeSemanticColors
            .selectedGapStroke(usesLightAppearance: false).alpha == 980)
        #expect(EditorThemeSemanticColors
            .globalCanvasViewportAccent(usesLightAppearance: true).alpha == 920)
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
