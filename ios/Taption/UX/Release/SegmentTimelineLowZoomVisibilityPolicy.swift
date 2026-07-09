import Foundation

/// Decides when a subtitle segment's static fill should switch to a high-contrast
/// "aggregated" color so subtitle regions stay visible at low zoom.
///
/// At low zoom (whole/most of the timeline visible, i.e. boundary arrows hidden)
/// the per-block boundary strokes and arrow handles are suppressed, and the dark-
/// mode inactive subtitle fill (~1.5% white) is invisible — segments blur into the
/// background and the user can't tell subtitles exist there. When the arrows and
/// strokes are gone, subtitle blocks (not gaps, not merge-previews) draw an
/// opaque-enough fill on their own so they read as bars; adjacent bars visually
/// clump into the "aggregated" look the owner asked for.
///
/// Pure device-free core; the exact fill color lives in the palette
/// (`lowZoomAggregatedSubtitleFill`) and is on-device tuning.
nonisolated enum SegmentTimelineLowZoomVisibilityPolicy {
    /// Whether a block should draw the high-contrast aggregated subtitle fill.
    /// True only when boundary arrows are hidden (low zoom), the block is a real
    /// subtitle (not a gap), and it is not a merge-preview block (which owns its
    /// own accent fill).
    nonisolated static func usesAggregatedSubtitleFill(
        showsBoundaryArrows: Bool,
        isGap: Bool,
        isMergePreview: Bool
    ) -> Bool {
        guard !showsBoundaryArrows else { return false }
        guard !isGap else { return false }
        guard !isMergePreview else { return false }
        return true
    }
}
