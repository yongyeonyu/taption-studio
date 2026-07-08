import CoreGraphics
import Foundation

/// Text focus-LOD for the subtitle track (#6 render lever).
///
/// At low zoom the whole timeline is visible and most segments render narrower
/// than a legible glyph, yet each still pays text layout/raster cost. This
/// policy renders text only where it is both legible AND in the user's focus —
/// the segments around the current playhead frame plus the explicitly
/// selected/active/editing segment — and drops the rest to fill-only. It is the
/// owner's "just load the current frame's subtitle" idea made precise for an
/// overview that must still show every segment's fill.
///
/// Pure device-free core; the render wiring and on-device tuning of the window
/// span and width thresholds are the render-core owner lane.
nonisolated enum SegmentTimelineTextFocusLODPolicy {
    nonisolated struct Block: Equatable, Sendable {
        let id: UUID
        let lowerFrame: Int
        let upperFrame: Int
        let width: CGFloat
    }

    /// Focus-LOD only engages once the visible block count crosses the density
    /// threshold; below it every legible block keeps its text (normal behavior).
    static func isActive(visibleBlockCount: Int, activationBlockCount: Int) -> Bool {
        guard activationBlockCount > 0 else { return false }
        return visibleBlockCount >= activationBlockCount
    }

    /// Whether a block's frame range `[lowerFrame, upperFrame)` intersects the
    /// focus window `[currentFrame - halfSpanFrames, currentFrame + halfSpanFrames]`.
    static func isWithinFocusWindow(
        lowerFrame: Int,
        upperFrame: Int,
        currentFrame: Int,
        halfSpanFrames: Int
    ) -> Bool {
        let half = max(0, halfSpanFrames)
        let windowLower = currentFrame - half
        let windowUpper = currentFrame + half
        return lowerFrame <= windowUpper && upperFrame > windowLower
    }

    /// Whether one block should render text. Illegible (sub-`minTextWidth`)
    /// blocks never render text; when focus-LOD is inactive every legible block
    /// does; when active only focused or in-window legible blocks do.
    static func rendersText(
        isFocusLODActive: Bool,
        blockWidth: CGFloat,
        minTextWidth: CGFloat,
        isFocused: Bool,
        withinFocusWindow: Bool
    ) -> Bool {
        let textWidthThreshold = minTextWidth.isFinite ? max(0, minTextWidth) : 0
        guard blockWidth.isFinite, blockWidth >= textWidthThreshold else { return false }
        guard isFocusLODActive else { return true }
        return isFocused || withinFocusWindow
    }

    /// The set of block ids that should render text: legible blocks that are
    /// focused (selected/active/editing) or within the focus window. When
    /// focus-LOD is inactive (low density) every legible block qualifies.
    static func textRenderingIDs(
        blocks: [Block],
        currentFrame: Int,
        focusHalfSpanFrames: Int,
        minTextWidth: CGFloat,
        focusedIDs: Set<UUID>,
        activationBlockCount: Int
    ) -> Set<UUID> {
        let active = isActive(visibleBlockCount: blocks.count, activationBlockCount: activationBlockCount)
        var ids: Set<UUID> = []
        ids.reserveCapacity(blocks.count)
        for block in blocks {
            let withinWindow = isWithinFocusWindow(
                lowerFrame: block.lowerFrame,
                upperFrame: block.upperFrame,
                currentFrame: currentFrame,
                halfSpanFrames: focusHalfSpanFrames
            )
            if rendersText(
                isFocusLODActive: active,
                blockWidth: block.width,
                minTextWidth: minTextWidth,
                isFocused: focusedIDs.contains(block.id),
                withinFocusWindow: withinWindow
            ) {
                ids.insert(block.id)
            }
        }
        return ids
    }
}
