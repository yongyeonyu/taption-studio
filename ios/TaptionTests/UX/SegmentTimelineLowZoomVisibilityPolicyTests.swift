import Foundation
import Testing
@testable import Taption

/// Owner directive 2026-07-26: the low-zoom aggregated background fill is
/// removed — subtitle blocks keep the plain inactive fill at every zoom.
struct SegmentTimelineLowZoomVisibilityPolicyTests {
    private typealias Policy = SegmentTimelineLowZoomVisibilityPolicy

    @Test func lowZoomSubtitleNoLongerPaintsAggregatedBackground() {
        // The old low-zoom trigger (no arrows, no editing chrome) must not
        // paint the background anymore.
        #expect(!Policy.usesAggregatedSubtitleFill(
            showsBoundaryArrows: false,
            allowsTimelineEditing: false,
            isGap: false,
            isMergePreview: false
        ))
    }

    @Test func aggregatedBackgroundStaysOffForEveryInputCombination() {
        // Exhaustive: no combination of the legacy gates may re-enable the
        // background without a deliberate policy change.
        for showsBoundaryArrows in [false, true] {
            for allowsTimelineEditing in [false, true] {
                for isGap in [false, true] {
                    for isMergePreview in [false, true] {
                        #expect(!Policy.usesAggregatedSubtitleFill(
                            showsBoundaryArrows: showsBoundaryArrows,
                            allowsTimelineEditing: allowsTimelineEditing,
                            isGap: isGap,
                            isMergePreview: isMergePreview
                        ))
                    }
                }
            }
        }
    }
}
