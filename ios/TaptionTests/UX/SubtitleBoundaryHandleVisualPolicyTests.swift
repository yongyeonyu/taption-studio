import Foundation
import TaptionThemeKit
import Testing
@testable import Taption

struct SubtitleBoundaryHandleVisualPolicyTests {
    @Test func everyBoundaryStateReadsItsOwnCatalogItem() {
        for theme in EditorAccentTheme.allCases {
            let definition = EditorThemePaletteCatalog.bundled.theme(id: theme.rawValue)
            let onLight = theme.prefersLightAppearance
            let colors = theme.boundaryHandleColors

            #expect(colors.arrowIdle == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryArrowIdle, onLight: onLight))
            ))
            #expect(colors.diamondIdle == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryDiamondIdle, onLight: onLight))
            ))
            #expect(colors.arrowSelected == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryArrowSelected, onLight: onLight))
            ))
            #expect(colors.diamondSelected == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryDiamondSelected, onLight: onLight))
            ))
            #expect(colors.mergePreview == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryMergePreview, onLight: onLight))
            ))
            #expect(colors.moving == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryMoving, onLight: onLight))
            ))
            #expect(colors.error == Self.handle(
                definition.rgb(Self.key(EditorThemeColorID.boundaryError, onLight: onLight))
            ))
        }
    }

    @Test func customBoundaryColorsUseTheValidatedPaletteAndMissingPayloadFallsBack() throws {
        let seed = try EditorThemeCustomPalette.factorySeed()
        var customColors = seed.colors
        customColors[Self.key(EditorThemeColorID.boundaryArrowSelected, onLight: false)] = "#123456"
        let custom = try EditorThemeCustomPalette(
            baseThemeID: seed.baseThemeID,
            appearanceFamily: seed.appearanceFamily,
            splitArrangement: seed.splitArrangement,
            colors: customColors
        )

        let resolved = EditorAccentTheme.custom.boundaryHandleColors(customPalette: custom)
        let expected = Self.handle(try EditorThemeRGB(hex: "#123456"))

        #expect(resolved.arrowSelected == expected)
        #expect(
            EditorAccentTheme.custom.boundaryHandleColors(customPalette: nil)
                == EditorAccentTheme.blue.boundaryHandleColors
        )
    }

    @Test func arrowMetricsUseSquareVisibleGeometry() {
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == 24)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight == 24)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == SubtitleBoundaryArrowMetrics.visibleHeight)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == SubtitleBoundaryArrowMetrics.legacyVisibleSize)
        #expect(BoundaryHandleInteractionTuning.touchTargetSize == 52)
        #expect(BoundaryHandleInteractionTuning.touchTargetSize > SubtitleBoundaryArrowMetrics.visibleWidth)
        #expect(BoundaryHandleInteractionTuning.arrowInteriorInset == 3)
    }

    @Test func arrowMetricsUseHalfWidthHeadAndHalfHeightBody() {
        #expect(
            SubtitleBoundaryArrowMetrics.rectangularBodyWidthRatio
                == SubtitleBoundaryArrowMetrics.legacyRectangularBodyWidthRatio
                    * SubtitleBoundaryArrowMetrics.rectangularBodyWidthScale
        )
        #expect(SubtitleBoundaryArrowMetrics.headToNeckWidthRatio == 0.5)
        #expect(SubtitleBoundaryArrowMetrics.rectangularBodyWidthRatio == 0.5)
        #expect(SubtitleBoundaryArrowMetrics.bodyHeightRatio == 0.5)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight / (SubtitleBoundaryArrowMetrics.visibleHeight * SubtitleBoundaryArrowMetrics.bodyHeightRatio) == 2)
    }

    @Test func obsidianGoldDefaultUsesTheThemeBoundaryRoles() {
        let selectedArrow = SubtitleBoundaryHandleVisualState.resolve(kind: .arrow, isSelected: true)
        let selectedDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: true)
        let colors = EditorAccentTheme.blue.boundaryHandleColors

        #expect(selectedArrow.fill == colors.arrowSelected)
        #expect(selectedDiamond.fill == colors.diamondSelected)
        #expect(selectedArrow.fill != selectedDiamond.fill)
        #expect(selectedArrow.isHighlighted)
        #expect(selectedDiamond.isHighlighted)
        #expect(selectedArrow.accessibilityValue == "selected")
        #expect(selectedDiamond.accessibilityValue == "selected")
    }

    @Test func nonSelectedDiamondUsesGrayFill() {
        let idleDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: false)

        #expect(idleDiamond.fill == EditorAccentTheme.blue.boundaryHandleColors.diamondIdle)
        #expect(idleDiamond.fill != EditorAccentTheme.blue.boundaryHandleColors.diamondSelected)
        #expect(!idleDiamond.isHighlighted)
        #expect(idleDiamond.accessibilityValue == "normal")
    }

    @Test func mergePreviewGrowsOnlyDiamondHandle() {
        let arrow = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: false,
            isMergePreviewActive: true
        )
        let diamond = SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: false,
            isMergePreviewActive: true
        )

        #expect(arrow.fill == EditorAccentTheme.blue.boundaryHandleColors.mergePreview)
        #expect(diamond.fill == EditorAccentTheme.blue.boundaryHandleColors.mergePreview)
        #expect(arrow.isHighlighted)
        #expect(diamond.isHighlighted)
        #expect(arrow.scale == 1.0)
        #expect(diamond.scale > 1.25)
        #expect(diamond.accessibilityValue == "merge preview")
    }

    @Test func movingArrowUsesTheObsidianGoldMovingRole() {
        let movingArrow = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: false,
            isMovingMode: true
        )

        #expect(movingArrow.fill == EditorAccentTheme.blue.boundaryHandleColors.moving)
        #expect(movingArrow.isHighlighted)
        #expect(movingArrow.accessibilityValue == "moving")
    }

    @Test func swiftUIAndRetainedArrowsShareSegmentHighlightState() throws {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let handle = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineDiamondHandleView.swift"
            ),
            encoding: .utf8
        )
        let frameTrack = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/SubtitleFrameTrackView.swift"
            ),
            encoding: .utf8
        )
        let retained = try String(
            contentsOf: iosRoot.appendingPathComponent(
                "Taption/UI/Release/TimelineTrackHostView.swift"
            ),
            encoding: .utf8
        )

        #expect(handle.contains("isSelectedSegment\n                || isHovered"))
        #expect(frameTrack.contains("isSelectedSegment: isBoundaryArrowActive"))
        #expect(frameTrack.contains("boundaryArrowIdleFill"))
        #expect(retained.contains("? config.arrowFillColor"))
        #expect(retained.contains(": config.arrowIdleFillColor"))
    }

    private static func key(_ id: String, onLight: Bool) -> String {
        "\(id).\(onLight ? "onLight" : "onDark")"
    }

    private static func handle(_ rgb: EditorThemeRGB) -> SubtitleBoundaryHandleRGB {
        SubtitleBoundaryHandleRGB(
            red: Double(rgb.red) / 255,
            green: Double(rgb.green) / 255,
            blue: Double(rgb.blue) / 255
        )
    }
}
