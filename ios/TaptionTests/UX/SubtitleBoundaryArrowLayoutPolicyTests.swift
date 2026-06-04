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
}
