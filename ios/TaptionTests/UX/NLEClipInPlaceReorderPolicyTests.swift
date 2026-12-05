import CoreGraphics
import Testing
@testable import Taption

/// `LAYDRG1205`: a held clip body reorders in place under the subtitle
/// segment contract.
struct NLEClipInPlaceReorderPolicyTests {
    private typealias Slot = NLEClipInPlaceReorderPolicy.Slot

    /// a: 0..<100, b: 100..<140, c: 140..<400
    private let slots = [
        Slot(clipID: "a", startFrame: 0, endFrame: 100),
        Slot(clipID: "b", startFrame: 100, endFrame: 140),
        Slot(clipID: "c", startFrame: 140, endFrame: 400)
    ]

    @Test func holdUsesTheSubtitleSegmentLongPressContract() {
        #expect(
            NLEClipInPlaceReorderPolicy.activationDuration
                == SubtitleSegmentLongPressMergeGesturePolicy.activationDuration
        )
        #expect(
            NLEClipInPlaceReorderPolicy.maximumTouchTravel
                == SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
    }

    @Test func noMovementKeepsTheEntrySlot() {
        for (index, slot) in slots.enumerated() {
            #expect(
                NLEClipInPlaceReorderPolicy.destinationIndex(
                    entrySlots: slots,
                    draggedClipID: slot.clipID,
                    frameDelta: 0
                ) == index
            )
        }
        #expect(
            NLEClipInPlaceReorderPolicy.destinationIndex(
                entrySlots: slots,
                draggedClipID: "b",
                frameDelta: .nan
            ) == 1
        )
    }

    @Test func unknownClipHasNoDestination() {
        #expect(
            NLEClipInPlaceReorderPolicy.destinationIndex(
                entrySlots: slots,
                draggedClipID: "missing",
                frameDelta: 10
            ) == nil
        )
    }

    @Test func movingLaterPassesANeighbourWhenTheTrailingEdgeCrossesItsCentre() {
        // b's entry centre is frame 120; a's trailing edge starts at 100.
        #expect(destination("a", 20) == 0)
        #expect(destination("a", 21) == 1)
        // c's entry centre is 270: a must travel past 170 frames to pass both.
        #expect(destination("a", 170) == 1)
        #expect(destination("a", 171) == 2)
        #expect(destination("a", 10_000) == 2)
    }

    @Test func movingEarlierPassesANeighbourWhenTheLeadingEdgeCrossesItsCentre() {
        // b's entry centre is 120; c's leading edge starts at 140.
        #expect(destination("c", -20) == 2)
        #expect(destination("c", -21) == 1)
        // a's entry centre is 50.
        #expect(destination("c", -90) == 1)
        #expect(destination("c", -91) == 0)
        #expect(destination("c", -10_000) == 0)
    }

    @Test func returningToTheEntryPositionRestoresTheEntrySlot() {
        #expect(destination("a", 171) == 2)
        #expect(destination("a", 0) == 0)
        #expect(destination("b", -51) == 0)
        #expect(destination("b", 0) == 1)
    }

    @Test func frameDeltaAddsWhatTheViewportScrolledUnderTheFinger() {
        // 1,000 pt of content for 500 frames: 2 pt per frame.
        #expect(
            NLEClipInPlaceReorderPolicy.frameDelta(
                translationX: 40,
                consumedContentOffsetDelta: 0,
                contentWidth: 1_000,
                totalFrames: 500
            ) == 20
        )
        // The viewport revealed 60 pt of later content (negative offset).
        #expect(
            NLEClipInPlaceReorderPolicy.frameDelta(
                translationX: 40,
                consumedContentOffsetDelta: -60,
                contentWidth: 1_000,
                totalFrames: 500
            ) == 50
        )
        #expect(
            NLEClipInPlaceReorderPolicy.frameDelta(
                translationX: 40,
                consumedContentOffsetDelta: 0,
                contentWidth: 0,
                totalFrames: 500
            ) == 0
        )
    }

    @Test func edgeBandsScrollAtTheFixedSubtitleReorderSpeed() {
        let width: CGFloat = 1_000
        func velocity(_ x: CGFloat, moved: Bool = true) -> CGFloat {
            NLEClipInPlaceReorderPolicy.edgeScrollVelocity(
                dragScreenX: x,
                viewportWidth: width,
                hasHorizontalMovement: moved
            )
        }
        #expect(velocity(100) == 360)
        #expect(velocity(200) == 360)
        #expect(velocity(201) == 0)
        #expect(velocity(500) == 0)
        #expect(velocity(799) == 0)
        #expect(velocity(800) == -360)
        #expect(velocity(950) == -360)
        // Holding without movement never starts the clock.
        #expect(velocity(50, moved: false) == 0)
        #expect(velocity(950, moved: false) == 0)
    }

    private func destination(_ clipID: String, _ frameDelta: Double) -> Int? {
        NLEClipInPlaceReorderPolicy.destinationIndex(
            entrySlots: slots,
            draggedClipID: clipID,
            frameDelta: frameDelta
        )
    }
}
