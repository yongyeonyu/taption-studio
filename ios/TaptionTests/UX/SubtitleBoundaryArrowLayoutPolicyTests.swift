import Testing

@testable import Taption

struct SubtitleBoundaryArrowLayoutPolicyTests {
    @Test func wideSegmentKeepsArrowsUnstackedAndUsesInteriorInsetCap() {
        let layout = SubtitleBoundaryArrowLayoutPolicy.resolve(width: 80, arrowWidth: 18)

        #expect(layout.inset == 3)
        #expect(layout.stackOffset == 0)
        #expect(layout.stackShift == 0)
    }

    @Test func narrowSegmentStacksArrowsAndClampsInsetToAvailableWidth() {
        let layout = SubtitleBoundaryArrowLayoutPolicy.resolve(width: 24, arrowWidth: 18)

        #expect(layout.inset == 3)
        #expect(layout.stackOffset == 12)
        #expect(layout.stackShift == 8)
    }

    @Test func blockChromeLayoutPolicyBuildsVisualAndArrowGeometryFromSegmentBounds() {
        let layout = SegmentTimelineBlockChromeLayoutPolicy.resolve(
            startX: 12,
            endX: 36,
            arrowWidth: 18
        )

        #expect(layout.width == 24)
        #expect(layout.visualX == 12)
        #expect(layout.visualWidth == 24)
        #expect(layout.arrowInset == 3)
        #expect(layout.arrowStackOffset == 12)
        #expect(layout.arrowStackShift == 8)
    }

    @Test func blockChromeLayoutPolicyClampsVeryShortSegmentsToMinimumWidth() {
        let layout = SegmentTimelineBlockChromeLayoutPolicy.resolve(
            startX: 40,
            endX: 40.5,
            arrowWidth: 18
        )

        #expect(layout.width == 2)
        #expect(layout.visualX == 40)
        #expect(layout.visualWidth == 2)
    }

    @Test func subtitleTextSafeAreaStartsAfterBoundaryArrows() {
        let segmentWidth: CGFloat = 160
        let arrowInset: CGFloat = 6
        let arrowWidth: CGFloat = 24
        let edgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
            segmentWidth: segmentWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
        let lineFrame = SubtitleSegmentBlockTextLayoutPolicy.lineFrame(
            index: 0,
            segmentWidth: segmentWidth,
            fontSize: 15,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )

        #expect(edgeInset == 42)
        #expect(edgeInset - arrowInset - arrowWidth == arrowWidth / 2)
        #expect(lineFrame.minX == edgeInset)
        #expect(segmentWidth - lineFrame.maxX == edgeInset)
    }

    @Test func subtitleTextSafeAreaClampsInsideNarrowSegments() {
        let edgeInset = SubtitleSegmentTextSafeAreaPolicy.edgeInset(
            segmentWidth: 24,
            arrowInset: 3,
            arrowWidth: 24
        )

        #expect(edgeInset == 11.5)
    }

    @Test func stackedArrowTouchLayoutExpandsToTopAndBottomSegmentHalves() {
        let top = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
            segmentCenterY: 100,
            segmentBlockHeight: 40,
            visualCenterY: 88,
            isStacked: true
        )
        let bottom = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
            segmentCenterY: 100,
            segmentBlockHeight: 40,
            visualCenterY: 112,
            isStacked: true
        )

        #expect(top.touchTargetCenterY == 90)
        #expect(bottom.touchTargetCenterY == 110)
        #expect(top.touchTargetHeight == SubtitleBoundaryArrowMetrics.visibleHeight)
        #expect(bottom.touchTargetHeight == SubtitleBoundaryArrowMetrics.visibleHeight)
        #expect(top.visualOffsetY == -2)
        #expect(bottom.visualOffsetY == 2)
    }

    @Test func unstackedArrowTouchLayoutKeepsLegacyCenterAndTouchTarget() {
        let layout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
            segmentCenterY: 100,
            segmentBlockHeight: 40,
            visualCenterY: 100,
            isStacked: false
        )

        #expect(layout.touchTargetCenterY == 100)
        #expect(layout.touchTargetHeight == 52)
        #expect(layout.visualOffsetY == 0)
    }
}
