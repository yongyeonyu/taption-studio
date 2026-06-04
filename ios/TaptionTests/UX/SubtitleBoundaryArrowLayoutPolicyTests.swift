import Testing

@testable import Taption

struct SubtitleBoundaryArrowLayoutPolicyTests {
    @Test func wideSegmentKeepsArrowsUnstackedAndUsesInteriorInsetCap() {
        let layout = SubtitleBoundaryArrowLayoutPolicy.resolve(width: 80, arrowWidth: 18)

        #expect(layout.inset == 6)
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
            arrowWidth: 18,
            diamondSize: 16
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
            arrowWidth: 18,
            diamondSize: 16
        )

        #expect(layout.width == 2)
        #expect(layout.visualX == 40)
        #expect(layout.visualWidth == 2)
    }
}
