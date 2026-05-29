import Testing
@testable import iPadSubtitleEditor

struct SubtitleBoundaryHandleVisualPolicyTests {
    @Test func arrowMetricsUseTheRequestedNarrowerTallerProfile() {
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth == 17)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight == 29)
        #expect(SubtitleBoundaryArrowMetrics.visibleWidth < SubtitleBoundaryArrowMetrics.legacyVisibleSize)
        #expect(SubtitleBoundaryArrowMetrics.visibleHeight > SubtitleBoundaryArrowMetrics.legacyVisibleSize)
    }

    @Test func arrowMetricsExpandTheRectangularBodyBeyondPureUniformScaling() {
        #expect(
            SubtitleBoundaryArrowMetrics.rectangularBodyWidthRatio
                == SubtitleBoundaryArrowMetrics.legacyRectangularBodyWidthRatio
                    * SubtitleBoundaryArrowMetrics.rectangularBodyWidthScale
        )
        #expect(SubtitleBoundaryArrowMetrics.headToNeckWidthRatio < 0.36)
    }

    @Test func selectedArrowAndDiamondUseFluorescentColors() {
        let selectedArrow = SubtitleBoundaryHandleVisualState.resolve(kind: .arrow, isSelected: true)
        let selectedDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: true)

        #expect(selectedArrow.fill == .fluorescentPurple)
        #expect(selectedDiamond.fill == .fluorescentGreen)
        #expect(selectedArrow.isHighlighted)
        #expect(selectedDiamond.isHighlighted)
        #expect(selectedArrow.accessibilityValue == "selected")
        #expect(selectedDiamond.accessibilityValue == "selected")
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
