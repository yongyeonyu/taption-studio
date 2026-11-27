import CoreGraphics
import Foundation

/// Owner 2026-11-27 (`SOLGAP1127`): "첫 영상 불러 왔을 때 자막 세그먼트 전체로
/// '+'해서 추가할 수 있게 자막에디터와 세그먼트에 반영".
///
/// A freshly loaded video with no captions has exactly one row: a silence gap
/// spanning the whole timeline. Its "+" already adds one caption over that
/// whole span, but:
///
/// * the timeline drew the "+" (and its 44 pt hit target) at the CENTRE of the
///   gap, so on a long video it sat far off screen at the first frame;
/// * the editor drew it with the inactive (faint) presentation until the row
///   was selected, so it read as disabled.
///
/// For that sole gap only, the timeline "+" sits just after the gap's start
/// (right of the playhead at frame 0) and both editor surfaces draw it active.
/// Every other gap keeps its centred, selection-driven "+".
nonisolated enum SoleSilenceRowAddPolicy {
    /// Distance from the gap's start to the centre of the leading "+". Clears
    /// the playhead line and its handle at frame 0.
    static let leadingGlyphCenterOffset: CGFloat = 56

    static func isSoleSilenceRow(isGap: Bool, rowCount: Int) -> Bool {
        isGap && rowCount == 1
    }

    /// X of the "+" centre, relative to the gap block's start.
    static func glyphCenterOffset(
        blockWidth: CGFloat,
        isSoleSilenceRow: Bool
    ) -> CGFloat {
        let width = max(0, blockWidth)
        guard isSoleSilenceRow else { return width / 2 }
        return min(width / 2, leadingGlyphCenterOffset)
    }

    /// Whether the editor draws the "+" with the active presentation.
    static func drawsActiveAdd(
        isSelectedOrFocused: Bool,
        isSoleSilenceRow: Bool
    ) -> Bool {
        isSelectedOrFocused || isSoleSilenceRow
    }
}
