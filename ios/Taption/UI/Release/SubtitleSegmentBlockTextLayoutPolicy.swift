import CoreGraphics
import Foundation

/// Single owner of "where the text inside a subtitle block sits".
///
/// ## The divergence this exists to close
///
/// Owner directive 2026-07-29: `위쪽 정렬이 기본으로 모두 통일. 줌인/아웃에서
/// UI는 1종으로 통일.` Before this policy the subtitle lane had **two different
/// text presentations**, and `SubtitleLaneBasePresentationOwnerPolicy` swaps
/// between them exactly at the pinch boundary:
///
/// | | settled SwiftUI page | retained vector scene (pinch) |
/// |---|---|---|
/// | vertical | top at `topInset` (6) | vertically centered in the block |
/// | horizontal | leading at `edgeInset` | `alignmentMode = .center` |
/// | inset | `SubtitleSegmentTextSafeAreaPolicy.edgeInset` | `showsArrows ? arrowInset + arrowWidth + 6 : 8` |
/// | lines | wrapped, up to `maximumVisibleLineCount` | one line, `isWrapped = false` |
/// | narrow blocks | no text below 44 pt | text always drawn |
///
/// So the instant a pinch started, every subtitle's text jumped from
/// top-leading multi-line to vertically-and-horizontally centered single line,
/// and the horizontal inset additionally *stepped* at the arrow-visibility zoom
/// threshold. That is the moving text the owner reported, and the two-table
/// split is the "여러 종" the owner asked to be collapsed into one.
///
/// ## The contract
///
/// Every surface that draws text inside a subtitle block reads its vertical
/// origin, line advance, horizontal inset, text width, line budget and
/// legibility gate from here. Top-leading alignment is not a per-surface
/// option; there is no centered variant and no zoom-dependent variant.
///
/// Gap ("+") blocks are deliberately excluded: their glyph is a centered
/// affordance in *both* surfaces already, so they are the one shape that is
/// unified without this policy.
enum SubtitleSegmentBlockTextLayoutPolicy {
    /// Owner directive: top alignment is the default everywhere. Kept as a
    /// named constant so a surface cannot silently opt out.
    static let isTopAligned = true
    /// Owner directive: leading (left) alignment everywhere. The retained
    /// vector scene used `.center`; that variant no longer exists.
    static let isLeadingAligned = true

    /// Distance from the block's top edge to the top of the first line.
    static var topInset: CGFloat { SegmentTimelineStaticTextGeometry.topInset }

    /// Line-to-line advance shared by every surface.
    static func lineAdvance(fontSize: CGFloat) -> CGFloat {
        SegmentTimelineStaticTextGeometry.lineAdvance(fontSize: fontSize)
    }

    /// Top edge of line `index`, measured from the block's top edge.
    static func lineTopY(index: Int, fontSize: CGFloat) -> CGFloat {
        SegmentTimelineStaticTextGeometry.lineTopY(
            index: index,
            fontSize: fontSize
        )
    }

    /// Horizontal safe-area inset. One formula for every zoom: it is a pure
    /// function of the block width and the boundary-arrow metrics, never of
    /// whether the arrows happen to be visible at this zoom.
    static func edgeInset(
        segmentWidth: CGFloat,
        arrowInset: CGFloat,
        arrowWidth: CGFloat
    ) -> CGFloat {
        SubtitleSegmentTextSafeAreaPolicy.edgeInset(
            segmentWidth: segmentWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
    }

    /// Width available to glyphs once both insets are removed.
    static func textWidth(
        segmentWidth: CGFloat,
        edgeInset: CGFloat
    ) -> CGFloat {
        max(1, segmentWidth - edgeInset * 2)
    }

    /// Legibility gate. Below this width the settled page draws no text at all,
    /// so no other surface may draw text either.
    static func rendersText(segmentWidth: CGFloat) -> Bool {
        TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
            blockDisplayWidth: Double(segmentWidth),
            isTextEditing: false,
            usesAggressivePhoneSegmentSimplification: false
        )
    }

    /// Block height the line budget is derived from. Mirrors
    /// `EditorTextScaleMetrics.timelineSegmentBlockHeight`, expressed in terms
    /// of the font size so a surface that only holds a font size (the retained
    /// vector node) resolves the identical budget the settled layout pass uses.
    static func blockHeight(fontSize: CGFloat) -> CGFloat {
        max(58, ceil(fontSize * 2 + 40))
    }

    /// Maximum number of lines a block can show.
    static func maximumVisibleLineCount(fontSize: CGFloat) -> Int {
        TimelineSubtitleSegmentTextPresentationPolicy.maximumVisibleLineCount(
            blockHeight: blockHeight(fontSize: fontSize),
            fontSize: fontSize
        )
    }

    /// The exact display lines the settled page would show for this block.
    ///
    /// IMPORTANT!! This runs CoreText line breaking. It is a *settled-cadence*
    /// call: surfaces may resolve it when their text layout generation changes
    /// (document change, gesture begin, gesture commit) and must never call it
    /// per input frame.
    static func displayLines(
        text: String,
        segmentWidth: CGFloat,
        arrowInset: CGFloat,
        arrowWidth: CGFloat,
        fontSize: CGFloat
    ) -> [String] {
        guard rendersText(segmentWidth: segmentWidth) else { return [] }
        let inset = edgeInset(
            segmentWidth: segmentWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
        return SubtitleEditorLineWrappingPolicy.displayLines(
            for: text,
            width: textWidth(segmentWidth: segmentWidth, edgeInset: inset),
            fontSize: fontSize,
            maxLines: maximumVisibleLineCount(fontSize: fontSize)
        )
    }

    /// Frame of line `index` inside a block of `segmentWidth` x anything.
    /// Both surfaces place their line fragment origin here, so a settled block
    /// and the same block mid-pinch put identical glyphs at identical points.
    static func lineFrame(
        index: Int,
        segmentWidth: CGFloat,
        fontSize: CGFloat,
        arrowInset: CGFloat,
        arrowWidth: CGFloat
    ) -> CGRect {
        let inset = edgeInset(
            segmentWidth: segmentWidth,
            arrowInset: arrowInset,
            arrowWidth: arrowWidth
        )
        return CGRect(
            x: inset,
            y: lineTopY(index: index, fontSize: fontSize),
            width: textWidth(segmentWidth: segmentWidth, edgeInset: inset),
            height: lineAdvance(fontSize: fontSize)
        )
    }
}
