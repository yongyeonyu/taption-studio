import Foundation

/// Decides when a subtitle segment's static fill should switch to a high-contrast
/// "aggregated" color so subtitle regions stay visible at low zoom.
///
/// Per-block strokes, arrow handles, and static text only materialize while
/// timeline editing is allowed; without them the dark-mode inactive subtitle
/// fill (~1.5% white) is invisible — segments blur into the background and the
/// user can't tell subtitles exist there. Whenever that per-block chrome is
/// absent, subtitle blocks (not gaps, not merge-previews) draw an opaque-enough
/// fill on their own so they read as bars; adjacent bars visually clump into
/// the "aggregated" look the owner asked for.
///
/// The two gates deliberately differ: arrows key off absolute visible seconds
/// (≤60s) while editing keys off the detail window (default 8s). In the
/// 8–60s band `showsBoundaryArrows` is true yet nothing per-block actually
/// renders — gating the fill on arrows alone left every block transparent
/// there (video projects with long timelines land in this band at ordinary
/// zooms; subtitle-only projects skip it because short timelines collapse the
/// editing threshold to fit-scale). So the fill boost stands down only when
/// BOTH the arrows are on-screen AND editing chrome materializes.
///
/// Pure device-free core; the exact fill color lives in the palette
/// (`lowZoomAggregatedSubtitleFill`) and is on-device tuning.
nonisolated enum SegmentTimelineLowZoomVisibilityPolicy {
    /// Whether a block should draw the high-contrast aggregated subtitle fill.
    /// True only when per-block chrome is absent (arrows hidden OR editing
    /// disabled), the block is a real subtitle (not a gap), and it is not a
    /// merge-preview block (which owns its own accent fill).
    nonisolated static func usesAggregatedSubtitleFill(
        showsBoundaryArrows: Bool,
        allowsTimelineEditing: Bool,
        isGap: Bool,
        isMergePreview: Bool
    ) -> Bool {
        guard !(showsBoundaryArrows && allowsTimelineEditing) else { return false }
        guard !isGap else { return false }
        guard !isMergePreview else { return false }
        return true
    }
}
