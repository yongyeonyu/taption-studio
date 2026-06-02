import Testing
@testable import iPadSubtitleEditor

struct SubtitleBoundaryHandleVisualPolicyTests {
    @Test func arrowMetricsUseSquareVisibleGeometry() {
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == 28)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight == 28)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == SubtitleBoundaryArrowMetrics.visibleHeight)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth > SubtitleBoundaryArrowMetrics.legacyVisibleSize)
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

    @Test func selectedArrowUsesFluorescentPurpleAndSelectedDiamondUsesWhite() {
        let selectedArrow = SubtitleBoundaryHandleVisualState.resolve(kind: .arrow, isSelected: true)
        let selectedDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: true)

        #expect(selectedArrow.fill == .fluorescentPurple)
        #expect(selectedDiamond.fill == .diamondSelected)
        #expect(selectedArrow.isHighlighted)
        #expect(selectedDiamond.isHighlighted)
        #expect(selectedArrow.accessibilityValue == "selected")
        #expect(selectedDiamond.accessibilityValue == "selected")
    }

    @Test func nonSelectedDiamondUsesGrayFill() {
        let idleDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: false)

        #expect(idleDiamond.fill == .diamondIdle)
        #expect(idleDiamond.fill != .diamondSelected)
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

        #expect(arrow.fill == .fluorescentGreen)
        #expect(diamond.fill == .fluorescentGreen)
        #expect(arrow.isHighlighted)
        #expect(diamond.isHighlighted)
        #expect(arrow.scale == 1.0)
        #expect(diamond.scale > 1.25)
        #expect(diamond.accessibilityValue == "merge preview")
    }
}
