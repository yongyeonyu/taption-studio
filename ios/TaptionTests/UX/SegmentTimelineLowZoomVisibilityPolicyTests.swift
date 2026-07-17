import Foundation
import Testing
@testable import Taption

struct SegmentTimelineLowZoomVisibilityPolicyTests {
    private typealias Policy = SegmentTimelineLowZoomVisibilityPolicy

    @Test func lowZoomSubtitleUsesAggregatedFill() {
        #expect(Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func highZoomKeepsNormalFill() {
        // Arrows shown AND editing chrome materialized (zoomed in) →
        // strokes/arrows carry visibility, no boost.
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: true,
            allowsTimelineEditing: true,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func arrowBandWithoutEditingStillAggregates() {
        // Owner (device): a video project at an ordinary zoom sits in the
        // 8–60s band — the arrow gate (absolute ≤60s visible) is open but the
        // editing gate (detail window, default 8s) is not, so no strokes,
        // arrows, or static text materialize. Gating the fill on arrows alone
        // left every block near-transparent there while subtitle-only
        // projects (short timeline collapses the editing threshold to
        // fit-scale) rendered fine. Without per-block chrome the boost must
        // stay on.
        #expect(Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: true,
            allowsTimelineEditing: false,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func editingWithoutArrowsAggregates() {
        // Editing on but arrows past their absolute 60s window: boundary
        // strokes are arrow-coupled at that zoom, so the boost stays on for
        // real subtitles.
        #expect(Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            allowsTimelineEditing: true,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func gapNeverAggregates() {
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            isGap: true,
            isMergePreview: false
        ))
    }

    @Test func mergePreviewKeepsItsOwnFill() {
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            isGap: false,
            isMergePreview: true
        ))
    }
}
