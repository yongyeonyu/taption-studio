import CoreGraphics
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

    @Test func selectedArrowUsesFluorescentPurpleAndSelectedDiamondUsesFluorescentRed() {
        let selectedArrow = SubtitleBoundaryHandleVisualState.resolve(kind: .arrow, isSelected: true)
        let selectedDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: true)

        #expect(selectedArrow.fill == .fluorescentPurple)
        #expect(selectedDiamond.fill == .fluorescentRed)
        #expect(selectedArrow.isHighlighted)
        #expect(selectedDiamond.isHighlighted)
        #expect(selectedArrow.accessibilityValue == "selected")
        #expect(selectedDiamond.accessibilityValue == "selected")
    }

    @Test func nonSelectedDiamondUsesGrayFill() {
        let idleDiamond = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: false)

        #expect(idleDiamond.fill == .diamondIdle)
        #expect(idleDiamond.fill != .fluorescentRed)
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

    @Test func movingArrowUsesFluorescentYellow() {
        let movingArrow = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: false,
            isMovingMode: true
        )

        #expect(movingArrow.fill == .fluorescentYellow)
        #expect(movingArrow.isHighlighted)
        #expect(movingArrow.accessibilityValue == "moving")
    }

    @MainActor
    @Test func boundaryArrowPrimitiveUsesSevenPointFillAndStrokePolygons() throws {
        let visualState = SubtitleBoundaryHandleVisualState.resolve(kind: .arrow, isSelected: false)
        let primitives = SubtitleBoundaryHandlePrimitiveFactory.boundaryArrow(
            edge: .start,
            center: CGPoint(x: 40, y: 20),
            size: CGSize(width: 24, height: 24),
            visualState: visualState
        )

        #expect(primitives.rects.isEmpty)
        #expect(primitives.polygons.count == 2)
        let stroke = try #require(primitives.polygons.first { $0.role == .boundaryArrowStroke })
        let fill = try #require(primitives.polygons.first { $0.role == .boundaryArrowFill })
        #expect(stroke.points.count == 7)
        #expect(fill.points.count == 7)
        #expect(stroke.points[0] == CGPoint(x: 28, y: 20))
        #expect(fill.points[0] == CGPoint(x: 29, y: 20))
    }

    @MainActor
    @Test func movingArrowPrimitiveCarriesHighlightedYellowFillAndStrokeInset() throws {
        let visualState = SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: false,
            isMovingMode: true
        )
        let primitives = SubtitleBoundaryHandlePrimitiveFactory.boundaryArrow(
            edge: .end,
            center: CGPoint(x: 80, y: 24),
            size: CGSize(width: 24, height: 24),
            visualState: visualState
        )

        let stroke = try #require(primitives.polygons.first { $0.role == .boundaryArrowStroke })
        let fill = try #require(primitives.polygons.first { $0.role == .boundaryArrowFill })
        #expect(stroke.points[0] == CGPoint(x: 92, y: 24))
        expectApproximately(fill.points[0].x, 90.6)
        expectApproximately(fill.points[0].y, 24)
        expectRenderColorApproximately(
            fill.fill,
            TimelineRenderColor(red: 1, green: 1, blue: 0, alpha: 1)
        )
    }

    @MainActor
    @Test func diamondPrimitiveBuildsStrokeFillMarkAndGuideRects() throws {
        let visualState = SubtitleBoundaryHandleVisualState.resolve(kind: .diamond, isSelected: true)
        let diamond = SubtitleBoundaryHandlePrimitiveFactory.diamond(
            center: CGPoint(x: 50, y: 30),
            visualState: visualState
        )
        let guide = SubtitleBoundaryHandlePrimitiveFactory.diamondGuide(
            x: 50,
            minY: 0,
            height: 14
        )

        let stroke = try #require(diamond.polygons.first { $0.role == .diamondStroke })
        let fill = try #require(diamond.polygons.first { $0.role == .diamondFill })
        let mark = try #require(diamond.rects.first { $0.role == .diamondMark })
        #expect(stroke.points == [
            CGPoint(x: 50, y: 21),
            CGPoint(x: 59, y: 30),
            CGPoint(x: 50, y: 39),
            CGPoint(x: 41, y: 30)
        ])
        #expect(fill.points.count == 4)
        #expect(mark.rect == CGRect(x: 46, y: 29.5, width: 8, height: 1))
        #expect(guide.rects.count == 3)
        #expect(guide.rects.allSatisfy { $0.role == .diamondGuide })
    }

    @MainActor
    @Test func mergePreviewDiamondPrimitiveCarriesExpandedGreenFill() throws {
        let visualState = SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: false,
            isMergePreviewActive: true
        )
        let diamond = SubtitleBoundaryHandlePrimitiveFactory.diamond(
            center: CGPoint(x: 50, y: 30),
            visualState: visualState
        )

        let stroke = try #require(diamond.polygons.first { $0.role == .diamondStroke })
        let fill = try #require(diamond.polygons.first { $0.role == .diamondFill })
        #expect(stroke.points[0].y < 21)
        #expect(stroke.points[2].y > 39)
        expectRenderColorApproximately(
            fill.fill,
            TimelineRenderColor(red: 68.0 / 255.0, green: 1, blue: 136.0 / 255.0, alpha: 1)
        )
    }

    @MainActor
    @Test func snapFeedbackPrimitiveFactoryBuildsDashedOverlayRects() throws {
        let primitives = SubtitleBoundarySnapFeedbackPrimitiveFactory.guidePrimitives(
            xPosition: 40,
            topY: 10,
            bottomY: 30,
            role: .insertionCursor
        )

        #expect(primitives.count == 6)
        #expect(primitives.allSatisfy { $0.role == .insertionCursor })
        #expect(primitives[0].rect == CGRect(x: 37.5, y: 10, width: 5, height: 6))
        #expect(primitives[1].rect == CGRect(x: 38.5, y: 10, width: 3, height: 6))
        #expect(primitives[2].rect == CGRect(x: 37.5, y: 19, width: 5, height: 6))
        #expect(primitives[3].rect == CGRect(x: 38.5, y: 19, width: 3, height: 6))
        #expect(primitives[4].rect == CGRect(x: 37.5, y: 28, width: 5, height: 2))
        #expect(primitives[5].rect == CGRect(x: 38.5, y: 28, width: 3, height: 2))
        expectRenderColorApproximately(
            primitives[0].fill,
            TimelineRenderColor(red: 1.0, green: 0.04, blue: 0.08, alpha: 0.32)
        )
        expectRenderColorApproximately(
            primitives[1].fill,
            TimelineRenderColor(red: 1.0, green: 0.04, blue: 0.08, alpha: 1)
        )
        #expect(TimelineRenderPrimitiveRole.insertionCursor.drawsAboveSegments)
        #expect(TimelineRenderPrimitiveRole.snapFeedbackGuide.drawsAboveSegments)
    }

    private func expectRenderColorApproximately(
        _ actual: TimelineRenderColor,
        _ expected: TimelineRenderColor,
        tolerance: CGFloat = 0.0001
    ) {
        #expect(abs(actual.red - expected.red) <= tolerance)
        #expect(abs(actual.green - expected.green) <= tolerance)
        #expect(abs(actual.blue - expected.blue) <= tolerance)
        #expect(abs(actual.alpha - expected.alpha) <= tolerance)
    }

    private func expectApproximately(
        _ actual: CGFloat,
        _ expected: CGFloat,
        tolerance: CGFloat = 0.0001
    ) {
        #expect(abs(actual - expected) <= tolerance)
    }
}
