import Testing
@testable import Taption

struct SubtitleBoundaryHandleVisualPolicyTests {
    @Test func arrowMetricsUseSquareVisibleGeometry() {
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == 24)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight == 24)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == SubtitleBoundaryArrowMetrics.visibleHeight)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == SubtitleBoundaryArrowMetrics.legacyVisibleSize)
        #expect(BoundaryHandleInteractionTuning.touchTargetSize == 52)
        #expect(BoundaryHandleInteractionTuning.touchTargetSize > SubtitleBoundaryArrowMetrics.visibleWidth)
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
}
