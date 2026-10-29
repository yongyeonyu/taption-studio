import Foundation
import Testing
@testable import Taption

/// DEX-177 — a retained page must not keep the offset of a layout it is no
/// longer drawn under.
///
/// The clip rail lives inside a retained `UIViewController` host whose SwiftUI
/// root is replaced only when the materialization identity changes. That
/// identity carries frames, selection and document version — never geometry —
/// so a playhead that moves under unchanged content re-materializes nothing and
/// the layer keeps the previous offset, while
/// `nleClipInteractionScrubExclusionRects` already computes its pass-through
/// holes from the new one. Measured: hiding the clip at the head moves the
/// playhead 59 -> 0 and the offset `590 - 59/236 * 1180 = 295` -> `590`.
///
/// These tests pin the rule that decides when the page has to be re-placed.
/// They do NOT pin the whole of DEX-177: in the run that produced them the
/// pixels were already in the right place and the strip's own published layout
/// was already correct, so what made the hidden-clip chip unreachable was its
/// stale *accessibility* frame, which is still open. See the action item.
struct TimelineRetainedRestingOffsetRefreshPolicyTests {
    @Test func aMovedPlayheadRePlacesAPageWhoseContentDidNotChange() {
        // The measured DEX-177 pair: frame 59 -> 0 at a 1180 pt lane moves the
        // fixed-centre offset 295 -> 590 with no content change at all.
        #expect(
            TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: 295,
                isLiveTranslationActive: false,
                isPinchPresentationActive: false
            ),
            "A page left at the previous playhead's offset must be re-placed"
        )
    }

    @Test func aPageAlreadyWhereTheLayoutSaysIsLeftAlone() {
        #expect(
            !TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: 590,
                isLiveTranslationActive: false,
                isPinchPresentationActive: false
            ),
            "An unchanged offset must not write a transform on every body pass"
        )
    }

    @Test func aSubPixelDifferenceIsNotAPlacement() {
        let halfTolerance =
            TimelineRetainedRestingOffsetRefreshPolicy.tolerance / 2
        #expect(
            !TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: 590 - halfTolerance,
                isLiveTranslationActive: false,
                isPinchPresentationActive: false
            ),
            "The policy must stay inside the tolerance `apply` itself skips"
        )
    }

    @Test func aLiveTransformOwnsThePageAndIsNeverSettled() {
        // Build 634: a physical drag's live CALayer offset was overwritten by
        // the release-persisted SwiftUI viewport. A settle here would be that
        // defect again, so a live page always answers "no".
        #expect(
            !TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: 295,
                isLiveTranslationActive: true,
                isPinchPresentationActive: false
            ),
            "A live drag, scrub or playback tick owns the translation"
        )
    }

    @Test func anActivePinchOwnsThePageAndIsNeverSettled() {
        // Pinch is transform-only by contract: the committed page must not be
        // installed underneath a running gesture.
        #expect(
            !TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: 295,
                isLiveTranslationActive: false,
                isPinchPresentationActive: true
            ),
            "A pinch must stay a pure CALayer transform"
        )
    }

    @Test func aPageThatWasNeverPlacedIsPlaced() {
        // `.nan` is the controller's "no placement yet" value; `apply` accepts
        // it for the same reason, and the first update has to place the page.
        #expect(
            TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: 590,
                appliedContentOffsetX: .nan,
                isLiveTranslationActive: false,
                isPinchPresentationActive: false
            ),
            "A page with no applied offset yet must be placed"
        )
    }

    @Test func aNonFiniteLayoutOffsetNeverPlacesAPage() {
        // A layout that has not been resolved yet must not move the page to a
        // garbage translation; the next resolved pass will place it.
        #expect(
            !TimelineRetainedRestingOffsetRefreshPolicy.shouldRefresh(
                restingContentOffsetX: .nan,
                appliedContentOffsetX: 295,
                isLiveTranslationActive: false,
                isPinchPresentationActive: false
            ),
            "An unresolved layout offset is not a placement request"
        )
    }
}

/// DEX-177 — where a resting page's placement lives decides whether its
/// accessibility frames follow its pixels. See
/// `TimelineRetainedSettledPlacementPolicy` for the simulator measurement.
struct TimelineRetainedSettledPlacementPolicyTests {
    @Test func aRestingUnstretchedPageIsPlacedByItsViewportBounds() {
        #expect(
            TimelineRetainedSettledPlacementPolicy.placesByViewportBounds(
                route: .settledUIView,
                scaleX: 1
            ),
            "A hosting-view transform leaves the page's accessibility frames behind"
        )
    }

    @Test func liveTicksKeepTheLayerTransform() {
        #expect(
            !TimelineRetainedSettledPlacementPolicy.placesByViewportBounds(
                route: .liveCALayer,
                scaleX: 1
            ),
            "Per-vsync movement must stay a layer-only write"
        )
    }

    @Test func aStretchedRestingPageKeepsTheLayerTransform() {
        // Pinch and stale-zoom placements anchor a scale on the layer; moving
        // only the translation elsewhere would split one affine across views.
        #expect(
            !TimelineRetainedSettledPlacementPolicy.placesByViewportBounds(
                route: .settledUIView,
                scaleX: 1.5
            ),
            "A scaled page keeps its whole affine on the layer"
        )
    }
}
