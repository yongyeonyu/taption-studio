import CoreGraphics
import Testing

@testable import Taption

/// Owner directive 2026-07-25: boundary arrows show at every zoom level and
/// hide per segment only when the left/right arrows would overlap.
struct SubtitleSegmentArrowVisibilityPolicyTests {
    private var arrowWidth: CGFloat { SubtitleBoundaryArrowMetrics.visibleWidth }
    private var interiorInset: CGFloat { BoundaryHandleInteractionTuning.arrowInteriorInset }

    @Test func thresholdDerivesFromRealArrowRenderGeometry() {
        // Each arrow occupies inset + arrowWidth from its boundary; the pair
        // needs both spans plus the named clearance.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == (interiorInset + arrowWidth) * 2 + SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        )
        // With the shipped metrics (24pt arrow, 6pt inset, 4pt gap) that is 64pt.
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
                arrowWidth: 24,
                arrowInteriorInset: 6,
                minimumGap: 4
            ) == 64
        )
    }

    @Test func wideSegmentShowsArrows() {
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 200,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
    }

    @Test func overlappingWidthHidesArrows() {
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 40,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: 0,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
    }

    @Test func exactThresholdShowsAndJustBelowHides() {
        let threshold = SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: threshold,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            )
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: threshold - 0.5,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) == false
        )
    }

    @Test func facingEdgesKeepExactlyTheMinimumGapAtThreshold() {
        // Render-geometry parity: the start arrow's trailing edge sits at
        // inset + arrowWidth from the left boundary, the end arrow's leading
        // edge at width - inset - arrowWidth. At the threshold width the
        // clearance between them is exactly the named minimum gap.
        let threshold = SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
            arrowWidth: arrowWidth,
            arrowInteriorInset: interiorInset
        )
        let startArrowTrailingEdge = interiorInset + arrowWidth
        let endArrowLeadingEdge = threshold - interiorInset - arrowWidth
        #expect(
            endArrowLeadingEdge - startArrowTrailingEdge
                == SubtitleSegmentArrowVisibilityPolicy.minimumInterArrowGap
        )
    }

    @Test func zeroGapHidesOnlyOncePixelContactBegins() {
        let contactWidth = (interiorInset + arrowWidth) * 2
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: contactWidth,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                minimumGap: 0
            )
        )
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.showsArrows(
                segmentWidth: contactWidth - 0.5,
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset,
                minimumGap: 0
            ) == false
        )
    }

    @Test func hideThresholdSupersedesStackedArrowLayout() {
        // The legacy narrow-segment fallback stacked the arrows vertically
        // below arrowWidth * 1.9 + 2 * stackShiftX. The overlap-hide
        // threshold must sit at or above that width so arrows disappear
        // before the stacked layout could ever engage.
        let stackThreshold = arrowWidth * 1.9 + BoundaryHandleInteractionTuning.arrowStackShiftX * 2
        #expect(
            SubtitleSegmentArrowVisibilityPolicy.minimumSegmentWidthForArrows(
                arrowWidth: arrowWidth,
                arrowInteriorInset: interiorInset
            ) >= stackThreshold
        )
    }
}
