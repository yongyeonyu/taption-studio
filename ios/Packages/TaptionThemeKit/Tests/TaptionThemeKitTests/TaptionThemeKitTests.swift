import Foundation
import Testing
@testable import TaptionThemeKit

struct TaptionThemeKitTests {
    @Test func packageContractVersionIsStable() {
        #expect(TaptionThemeKitVersion.current == "01.00.00")
    }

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
        "blueprint-dark", "electric-lime-dark", "neon-pulse-dark",
        "pastel-mono-light", "hanji-warm-light", "forest-canopy-light",
        "moonlit-sea-split", "pastel-sky-split", "desert-sun-split",
        "velvet-signal-dark", "copper-nocturne-dark", "evergreen-cinema-dark",
        "porcelain-arcade-light", "mint-ledger-light", "apricot-gallery-light",
        "midnight-mosaic-split", "eclipse-garden-split", "graphite-lagoon-split"
    ]

    @Test func bundledCatalogOwnsEveryStableThemeAndItemID() {
        let catalog = EditorThemePaletteCatalog.bundled

        #expect(catalog.schemaVersion == 2)
        #expect(catalog.colorGroupOrder == EditorThemeColorGroupID.ordered)
        #expect(catalog.themes.map(\.id) == Self.themeIDs)
        #expect(catalog.themes.count == 36)
        #expect(EditorThemeColorID.requiredThemeIDs.count == 116)

        for theme in catalog.themes {
            #expect(Set(theme.colorGroups.keys) == EditorThemeColorGroupID.required)
            #expect(Set(theme.colors.keys) == EditorThemeColorID.requiredThemeIDs)
            #expect(theme.colors.count == 116)
        }
    }

    @Test func recentProjectGroupIconIsBlueAndReadableOnAllThemeCards() throws {
        for theme in EditorThemePaletteCatalog.bundled.themes {
            let upperIsLight = theme.appearanceFamily == "light"
                || theme.splitArrangement == "lightUpperDarkLower"
            let ink = Self.quantized(theme.pairedRGB(
                EditorThemeColorID.stateProjectGroupIcon,
                onLightSurface: upperIsLight
            ))
            let individual = Self.quantized(theme.pairedRGB(
                EditorThemeColorID.accentA,
                onLightSurface: upperIsLight
            ))
            let hue = try #require(EditorThemeColorMath.hueDegrees(ink))
            #expect(EditorThemeColorMath.hueDistanceDegrees(hue, 212.5) <= 20)
            #expect(EditorThemeColorMath.chroma(ink) >= 0.25)
            #expect(EditorThemeColorMath.channelDistance(ink, individual) >= 40)

            let panel = Self.quantized(theme.rgb(EditorThemeColorID.surfacePanel))
            let selection = EditorThemeColorMath.QuantizedColor(
                red: individual.red, green: individual.green, blue: individual.blue,
                alpha: upperIsLight ? 140 : 180
            )
            let selectedCard = EditorThemeColorMath.composite(selection, over: panel)
            let badgeFill = EditorThemeColorMath.QuantizedColor(
                red: ink.red, green: ink.green, blue: ink.blue, alpha: 100
            )
            let surfaces = [
                theme.rgb(EditorThemeColorID.surfaceElevated),
                theme.rgb(EditorThemeColorID.surfaceRecessed),
                theme.rgb(EditorThemeColorID.surfacePanel)
            ].map(Self.quantized) + [selectedCard]
            for surface in surfaces {
                let tinted = EditorThemeColorMath.composite(badgeFill, over: surface)
                #expect(
                    EditorThemeColorMath.contrastRatio(of: ink, on: tinted) >= 4.5,
                    "\(theme.id) group icon is unreadable on a recent-project card"
                )
            }
        }
    }

    @Test func queueFilenameStatusColorsStayReadableAcrossControlSurfaces() throws {
        let roles: [(id: String, hue: Double, tolerance: Double)] = [
            (EditorThemeColorID.stateQueueFilenameCompleted, 120, 55),
            (EditorThemeColorID.stateQueueFilenameFailed, 0, 30),
            (EditorThemeColorID.stateQueueFilenameNoSpeech, 48, 25)
        ]

        for theme in EditorThemePaletteCatalog.bundled.themes {
            let isSplit = theme.appearanceFamily == "split"
            let onLightSurface = isSplit
                ? theme.splitArrangement == "darkUpperLightLower"
                : theme.appearanceFamily == "light"
            let backgroundID = isSplit
                ? EditorThemeColorID.surfaceTouchWidget
                : EditorThemeColorID.surfaceToolbar
            let background = Self.quantized(theme.rgb(backgroundID))

            for role in roles {
                let ink = Self.quantized(theme.pairedRGB(
                    role.id,
                    onLightSurface: onLightSurface
                ))
                let contrast = EditorThemeColorMath.contrastRatio(of: ink, on: background)
                #expect(contrast >= 4.5, "\(theme.id).\(role.id) contrast \(contrast)")
                let hue = try #require(EditorThemeColorMath.hueDegrees(ink))
                #expect(
                    EditorThemeColorMath.hueDistanceDegrees(hue, role.hue) <= role.tolerance,
                    "\(theme.id).\(role.id) is outside its status color family"
                )
            }
        }
    }

    @Test func globalCanvasSegmentsAreThemeSpecificDistinctAndReadable() {
        let catalog = EditorThemePaletteCatalog.bundled
        var colorsByRole = Dictionary(
            uniqueKeysWithValues: [
                EditorThemeColorID.globalCanvasClipSegment,
                EditorThemeColorID.globalCanvasSubtitleSegment,
                EditorThemeColorID.globalCanvasSilenceSegment
            ].map { ($0, Set<String>()) }
        )

        for theme in catalog.themes {
            let backgroundRGB = theme.rgb(EditorThemeColorID.globalCanvasBackground)
            let background = Self.quantized(backgroundRGB)
            let onLightSurface = backgroundRGB.relativeLuminance >= 0.5
            let suffix = onLightSurface ? "onLight" : "onDark"
            let roleIDs = [
                EditorThemeColorID.globalCanvasClipSegment,
                EditorThemeColorID.globalCanvasSubtitleSegment,
                EditorThemeColorID.globalCanvasSilenceSegment
            ]
            let colors = roleIDs.map {
                Self.quantized(theme.pairedRGB($0, onLightSurface: onLightSurface))
            }

            for (roleID, color) in zip(roleIDs, colors) {
                colorsByRole[roleID, default: []].insert(
                    theme.colors["\(roleID).\(suffix)"] ?? ""
                )
                #expect(
                    EditorThemeColorMath.contrastRatio(of: color, on: background) >= 3,
                    "\(theme.id).\(roleID) is not visible on the global canvas"
                )
            }

            for index in colors.indices {
                for otherIndex in colors.indices where otherIndex > index {
                    #expect(colors[index] != colors[otherIndex])
                    #expect(
                        EditorThemeColorMath.channelDistance(
                            colors[index],
                            colors[otherIndex]
                        ) >= 32,
                        "\(theme.id) collapses two global-canvas segment colors"
                    )
                }
            }
        }

        for (roleID, colors) in colorsByRole {
            #expect(
                colors.count == catalog.themes.count,
                "\(roleID) is reused across themes"
            )
        }
    }

    @Test func transportSearchModesStayDistinctReadableAndInTheirFamilies() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        for theme in catalog.themes {
            let backgroundRGB = theme.rgb(EditorThemeColorID.surfaceTouchWidget)
            let background = Self.quantized(backgroundRGB)
            let onLightSurface = backgroundRGB.relativeLuminance >= 0.5
            let normal = catalog.transportModeColor(
                themeID: theme.id,
                mode: .normal,
                onLightSurface: onLightSurface
            )
            let precise = catalog.transportModeColor(
                themeID: theme.id,
                mode: .precise,
                onLightSurface: onLightSurface
            )
            let fast = catalog.transportModeColor(
                themeID: theme.id,
                mode: .fast,
                onLightSurface: onLightSurface
            )
            let colors = [normal, precise, fast]
            #expect(Set(colors).count == 3, "\(theme.id) mode colors collapsed")
            for color in colors {
                #expect(
                    EditorThemeColorMath.contrastRatio(of: color, on: background) >= 3,
                    "\(theme.id) mode color is not visible"
                )
            }

            let normalHue = try #require(EditorThemeColorMath.hueDegrees(normal))
            let preciseHue = try #require(EditorThemeColorMath.hueDegrees(precise))
            let fastHue = try #require(EditorThemeColorMath.hueDegrees(fast))
            #expect(EditorThemeColorMath.hueDistanceDegrees(normalHue, 0) >= 32)
            #expect(EditorThemeColorMath.hueDistanceDegrees(normalHue, 48) >= 30)
            #expect(EditorThemeColorMath.hueDistanceDegrees(preciseHue, 48) <= 10)
            #expect(EditorThemeColorMath.hueDistanceDegrees(fastHue, 0) <= 7)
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

    @Test func luminousNatureAndSplitThemesKeepTheirAuthoredAnchors() throws {
        let catalog = EditorThemePaletteCatalog.bundled
        let anchors: [(String, String, String)] = [
            ("electric-lime-dark", EditorThemeColorID.surfaceApp, "#0B0E0A"),
            ("neon-pulse-dark", EditorThemeColorID.surfacePanel, "#17142A"),
            ("hanji-warm-light", EditorThemeColorID.surfaceApp, "#F7F0E3"),
            ("forest-canopy-light", EditorThemeColorID.surfacePanel, "#E4E8D8"),
            ("moonlit-sea-split", EditorThemeColorID.globalCanvasBackground, "#23323D"),
            ("desert-sun-split", EditorThemeColorID.surfaceTouchWidget, "#3B2A23")
        ]
        for (themeID, colorID, expectedHex) in anchors {
            #expect(catalog.theme(id: themeID).colors[colorID] == expectedHex)
        }

        let ids = catalog.themes.map(\.id)
        let moon = try #require(ids.firstIndex(of: "moonlit-sea-split"))
        let pastel = try #require(ids.firstIndex(of: "pastel-sky-split"))
        let desert = try #require(ids.firstIndex(of: "desert-sun-split"))
        #expect(moon + 1 == pastel)
        #expect(pastel + 1 == desert)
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

    @Test func popupSelectionPrefersTheReadableAuthoredComplement() throws {
        let yellow = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 0, alpha: 1_000)
        let surface = EditorThemeColorMath.QuantizedColor(red: 30, green: 30, blue: 30, alpha: 1_000)
        let colors = try ["#000000", "#8800DD", "#0000FF", "#DD4400"].map(EditorThemeRGB.init(hex:))
        let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
            buttonFill: yellow, popupSurface: surface, paletteColors: colors
        )
        #expect(result.hexString == "#0000FF")
        #expect(result.alpha == 1_000)
        // The old white ring is the discriminating, independently known bad pair.
        let white = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 255, alpha: 1_000)
        #expect(EditorThemeColorMath.contrastRatio(of: white, on: yellow) < 1.1)
        #expect(EditorThemeColorMath.contrastRatio(of: result, on: yellow) >= 8)
    }

    @Test func popupSelectionRejectsAPaleComplementAndKeepsDeterministicPaletteChoice() throws {
        let yellow = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 0, alpha: 1_000)
        let surface = EditorThemeColorMath.QuantizedColor(red: 30, green: 30, blue: 30, alpha: 1_000)
        for colors in [["#EEEEFF", "#0000FF", "#8800DD"], ["#8800DD", "#0000FF", "#EEEEFF"]] {
            let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
                buttonFill: yellow, popupSurface: surface,
                paletteColors: try colors.map(EditorThemeRGB.init(hex:))
            )
            #expect(result.hexString == "#0000FF")
        }
    }

    @Test func popupSelectionSynthesizesAReadableOppositeHueWhenThePaletteCannotSupplyOne() {
        let yellow = EditorThemeColorMath.QuantizedColor(red: 255, green: 255, blue: 0, alpha: 1_000)
        let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
            buttonFill: yellow, popupSurface: yellow, paletteColors: []
        )
        #expect(EditorThemeColorMath.hueDegrees(result) == 240)
        #expect(EditorThemeColorMath.contrastRatio(of: result, on: yellow) >= 3)
    }

    @Test func popupSelectionResolvesTransparentFillBeforeChoosingItsComplement() throws {
        let transparentBlue = EditorThemeColorMath.QuantizedColor(red: 0, green: 0, blue: 255, alpha: 0)
        let red = EditorThemeColorMath.QuantizedColor(red: 255, green: 0, blue: 0, alpha: 1_000)
        let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
            buttonFill: transparentBlue, popupSurface: red,
            paletteColors: try ["#FFFF00", "#00FFFF"].map(EditorThemeRGB.init(hex:))
        )
        #expect(result.hexString == "#00FFFF")
    }

    @Test func popupSelectionUsesLuminanceForNeutralButtons() {
        for (channel, expected) in [(255, "#000000"), (85, "#FFFFFF")] {
            let fill = EditorThemeColorMath.QuantizedColor(red: channel, green: channel, blue: channel, alpha: 1_000)
            let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
                buttonFill: fill, popupSurface: fill, paletteColors: []
            )
            #expect(result.hexString == expected)
            #expect(EditorThemeColorMath.contrastRatio(of: result, on: fill) >= 3)
        }
    }

    @Test func popupSelectionPreservesTheLowBlueColorRestriction() throws {
        let fill = EditorThemeColorMath.QuantizedColor(red: 255, green: 220, blue: 100, alpha: 1_000)
        let result = EditorThemeSemanticColors.popupButtonSelectionStroke(
            buttonFill: fill, popupSurface: fill,
            paletteColors: try ["#0000FF", "#EEEEFF"].map(EditorThemeRGB.init(hex:)),
            requiresLowBlue: true
        )
        #expect(result.blue < result.red)
        #expect(result.blue < result.green)
        #expect(Double(result.blue) <= Double(result.red) * 0.9)
        #expect(EditorThemeColorMath.contrastRatio(of: result, on: fill) >= 3)
    }

    @Test func themeColorMathOwnsQuantizationContrastAndHueArithmetic() {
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
        let lightMoveFill = EditorThemeSemanticColors
            .subtitleMoveModeControlFill(usesLightAppearance: true)
        let darkMoveFill = EditorThemeSemanticColors
            .subtitleMoveModeControlFill(usesLightAppearance: false)
        #expect(lightMoveFill.blue > lightMoveFill.red)
        #expect(darkMoveFill.blue > darkMoveFill.red)
        #expect(EditorThemeColorMath.contrastRatio(
            of: EditorThemeSemanticColors.subtitleMoveModeControlInk(
                usesLightAppearance: true
            ),
            on: lightMoveFill
        ) >= 4.5)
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

    private static func quantized(
        _ rgb: EditorThemeRGB
    ) -> EditorThemeColorMath.QuantizedColor {
        .init(
            red: Int(rgb.red),
            green: Int(rgb.green),
            blue: Int(rgb.blue),
            alpha: 1_000
        )
    }

    private static var packageRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
