import Foundation
import Testing
@testable import Taption

struct SegmentTimelineLowZoomVisibilityPolicyTests {
    private typealias Policy = SegmentTimelineLowZoomVisibilityPolicy

    @Test func lowZoomSubtitleUsesAggregatedFill() {
        #expect(Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func highZoomKeepsNormalFill() {
        // Arrows shown (zoomed in) → strokes/arrows carry visibility, no boost.
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: true,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func gapNeverAggregates() {
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            isGap: true,
            isMergePreview: false
        ))
    }

    @Test func mergePreviewKeepsItsOwnFill() {
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            isGap: false,
            isMergePreview: true
        ))
    }
}
