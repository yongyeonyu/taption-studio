import Foundation

/// Owner directive (2026-07-26): "세모 줌 보다 축소되면 자막세그먼트에 배경이
/// 칠해지는데 배경삭제" — below the triangle (editing) zoom the segments were
/// painted with the high-contrast "aggregated" background fill; that
/// background is now removed at every zoom.
///
/// History: the aggregated fill was a 2026-07-16 owner-requested visibility
/// aid (a style choice, not a performance placeholder). The dark-mode
/// inactive subtitle fill (~1.5% white) was invisible once per-block chrome
/// (strokes, arrows, static text) stood down at low zoom, so blocks drew an
/// opaque fill of their own. The 2026-07-26 directive reverses that: subtitle
/// blocks keep the plain inactive fill everywhere. The per-block boundary
/// stroke below the editing gate, static text overview, selection highlight
/// and merge-preview fills are untouched.
///
/// The function (and its inputs) survive so both render paths — the
/// rasterized surface factory and the per-block canvas fallback — keep asking
/// the same question at the same call sites and cannot diverge again if this
/// is ever re-tuned.
nonisolated enum SegmentTimelineLowZoomVisibilityPolicy {
    /// Whether a block should draw the high-contrast aggregated subtitle
    /// fill. Always false since the 2026-07-26 owner directive removed the
    /// low-zoom background.
    nonisolated static func usesAggregatedSubtitleFill(
        showsBoundaryArrows _: Bool,
        allowsTimelineEditing _: Bool,
        isGap _: Bool,
        isMergePreview _: Bool
    ) -> Bool {
        false
    }
}
