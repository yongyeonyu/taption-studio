import CoreGraphics
import Foundation

/// Owner directive (2026-07-25): subtitle-segment boundary arrows are no
/// longer zoom-gated ("visible from the triangle preset onward"); they render
/// at every zoom level and hide per segment exactly when the segment gets too
/// narrow for both arrows — i.e. when the left arrow's trailing edge would
/// reach the right arrow's leading edge (minus a small clearance).
///
/// Pure, device-free policy so the threshold stays unit-testable. Callers
/// pass the same values the renderer uses: the block's pixel width, the
/// arrow's actual render width (`SubtitleBoundaryArrowMetrics.visibleWidth`)
/// and the block's resolved interior inset (the
/// `SubtitleBoundaryArrowLayoutPolicy` inset derived from
/// `BoundaryHandleInteractionTuning.arrowInteriorInset`).
nonisolated enum SubtitleSegmentArrowVisibilityPolicy {
    /// Minimum clear distance between the two facing arrow edges before they
    /// count as "starting to overlap". Keeps a readable seam between the
    /// glyphs instead of hiding only at exact pixel contact.
    static let minimumInterArrowGap: CGFloat = 4

    /// Narrowest segment (in points) that may still show both arrows.
    /// Derived from the real render geometry, not a free-standing magic
    /// number: each arrow occupies `arrowInteriorInset + arrowWidth` measured
    /// from its boundary, so the facing edges collide when
    /// `width < 2 * (arrowInteriorInset + arrowWidth) + minimumGap`.
    static func minimumSegmentWidthForArrows(
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> CGFloat {
        (arrowInteriorInset + arrowWidth) * 2 + minimumGap
    }

    /// Whether a segment of `segmentWidth` points shows its left/right
    /// boundary arrows. Zoom level is deliberately not an input.
    static func showsArrows(
        segmentWidth: CGFloat,
        arrowWidth: CGFloat,
        arrowInteriorInset: CGFloat,
        minimumGap: CGFloat = minimumInterArrowGap
    ) -> Bool {
        segmentWidth >= minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: arrowInteriorInset,
            minimumGap: minimumGap
        )
    }
}
