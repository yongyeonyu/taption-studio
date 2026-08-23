import CoreGraphics
import Testing
@testable import Taption

struct TimelineDragEdgeAutoScrollPolicyTests {
    @Test func returnsZeroAwayFromEdges() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 500,
            viewportWidth: 1_000
        )

        #expect(velocity == 0)
    }

    @Test func scrollsTowardEarlierContentNearLeftEdge() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 16,
            viewportWidth: 1_000,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(velocity == 540)
    }

    @Test func scrollsTowardLaterContentNearRightEdge() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 984,
            viewportWidth: 1_000,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(velocity == -540)
    }

    @Test func subtitleMoveUsesConstantMaximumSpeedThroughoutEdgeBands() {
        let leftVelocities = [0.0, 16.0, 63.9].map { x in
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: x,
                viewportWidth: 1_000,
                edgeThreshold: 64,
                maximumVelocity: 720,
                speedMode: .constantMaximum
            )
        }
        let rightVelocities = [936.1, 984.0, 1_000.0].map { x in
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: x,
                viewportWidth: 1_000,
                edgeThreshold: 64,
                maximumVelocity: 720,
                speedMode: .constantMaximum
            )
        }

        #expect(leftVelocities == [720, 720, 720])
        #expect(rightVelocities == [-720, -720, -720])
    }

    @Test func subtitleMoveStopsImmediatelyOutsideConstantEdgeBands() {
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 64.01,
                viewportWidth: 1_000,
                speedMode: .constantMaximum
            ) == 0
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 935.99,
                viewportWidth: 1_000,
                speedMode: .constantMaximum
            ) == 0
        )
    }

    @Test func subtitleMoveUsesTheFirstTwoAndLastTwoVisibleSubtitleSlots() throws {
        let slotBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: 0, y: 0, width: 15, height: 20),
                    CGRect(x: 20, y: 0, width: 15, height: 20),
                    CGRect(x: 40, y: 0, width: 15, height: 20),
                    CGRect(x: 60, y: 0, width: 15, height: 20),
                    CGRect(x: 80, y: 0, width: 15, height: 20)
                ],
                viewportWidth: 100
            )
        )
        #expect(SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity == 360)
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 10,
                slotBands: slotBands
            ) == 360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 30,
                slotBands: slotBands
            ) == 360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 45,
                slotBands: slotBands
            ) == 0
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 65,
                slotBands: slotBands
            ) == -360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 90,
                slotBands: slotBands
            ) == -360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 57,
                slotBands: slotBands
            ) == 0
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 99,
                slotBands: slotBands
            ) == -360
        )
    }

    @Test func subtitleMoveAutoScrollRequiresMovementAndAnOccupiedOuterSlot() throws {
        let slotBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: 0, y: 0, width: 20, height: 20),
                    CGRect(x: 80, y: 0, width: 20, height: 20)
                ],
                viewportWidth: 100
            )
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: 0,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: true,
                slotBands: slotBands
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: nil,
                targetFrame: 120,
                hasPhysicalHorizontalMovement: true,
                slotBands: slotBands
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: .nan,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: true,
                slotBands: slotBands
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: nil,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: false,
                slotBands: slotBands
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: 0,
                targetFrame: 0,
                hasPhysicalHorizontalMovement: false,
                slotBands: slotBands
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: 50,
                targetFrame: 50,
                hasPhysicalHorizontalMovement: true,
                slotBands: slotBands
            )
        )
    }

    @Test func subtitleMoveStopsOutsideSlotsAndReversesWithoutAnEdgeLatch() throws {
        let slotBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: 0, y: 0, width: 20, height: 20),
                    CGRect(x: 25, y: 0, width: 20, height: 20),
                    CGRect(x: 55, y: 0, width: 20, height: 20),
                    CGRect(x: 80, y: 0, width: 20, height: 20)
                ],
                viewportWidth: 100
            )
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 10,
                slotBands: slotBands
            ) == 360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 50,
                slotBands: slotBands
            ) == 0
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 90,
                slotBands: slotBands
            ) == -360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 50,
                slotBands: slotBands
            ) == 0
        )
    }

    @Test func refreshedOuterSlotBandsKeepAFingerAtTheViewportEdgeScrolling() throws {
        let initialBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: 10, y: 0, width: 20, height: 20),
                    CGRect(x: 70, y: 0, width: 20, height: 20)
                ],
                viewportWidth: 100
            )
        )
        let refreshedBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: -10, y: 0, width: 20, height: 20),
                    CGRect(x: 35, y: 0, width: 15, height: 20),
                    CGRect(x: 65, y: 0, width: 15, height: 20)
                ],
                viewportWidth: 100
            )
        )

        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 95,
                slotBands: initialBands
            ) == -360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 95,
                slotBands: refreshedBands
            ) == -360
        )
    }

    @Test func sparseVisibleSlotsResolveOverlapByViewportSide() throws {
        for rects in [
            [CGRect(x: 10, y: 0, width: 80, height: 20)],
            [
                CGRect(x: 10, y: 0, width: 30, height: 20),
                CGRect(x: 60, y: 0, width: 30, height: 20)
            ],
            [
                CGRect(x: 5, y: 0, width: 20, height: 20),
                CGRect(x: 40, y: 0, width: 20, height: 20),
                CGRect(x: 75, y: 0, width: 20, height: 20)
            ]
        ] {
            let slotBands = try #require(
                SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                    visibleSlotRects: rects,
                    viewportWidth: 100
                )
            )
            #expect(
                SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                    dragScreenX: 20,
                    slotBands: slotBands
                ) == 360
            )
            #expect(
                SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                    dragScreenX: 80,
                    slotBands: slotBands
                ) == -360
            )
            #expect(
                SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                    dragScreenX: 50,
                    slotBands: slotBands
                ) == 0
            )
        }
    }

    @Test func slotBandsClipPartialRowsAndRejectInvalidGeometry() throws {
        let slotBands = try #require(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [
                    CGRect(x: -40, y: 0, width: 50, height: 20),
                    CGRect(x: 20, y: 0, width: 20, height: 20),
                    CGRect(x: 80, y: 0, width: 40, height: 20),
                    CGRect(x: CGFloat.infinity, y: 0, width: 20, height: 20)
                ],
                viewportWidth: 100
            )
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 5,
                slotBands: slotBands
            ) == 360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 95,
                slotBands: slotBands
            ) == -360
        )
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.slotBands(
                visibleSlotRects: [],
                viewportWidth: 100
            ) == nil
        )
    }

    @Test func clampsThresholdForTinyViewports() {
        let velocity = TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
            dragScreenX: 1,
            viewportWidth: 80,
            edgeThreshold: 64,
            maximumVelocity: 720
        )

        #expect(abs(velocity - 702) < 0.001)
    }

    @Test func consumedViewportMovementExtendsContentSpaceDrag() {
        #expect(
            TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
                rawTranslationX: 40,
                consumedContentOffsetDelta: -120
            ) == 160
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.effectiveDragTranslation(
                rawTranslationX: -40,
                consumedContentOffsetDelta: 120
            ) == -160
        )
    }

    @Test func consumedViewportMovementConvertsToSymmetricWholeMoveFrameDelta() {
        #expect(
            TimelineDragEdgeAutoScrollPolicy.frameDeltaForConsumedContentOffset(
                -120,
                contentWidth: 1_200,
                totalFrames: 1_200
            ) == 120
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.frameDeltaForConsumedContentOffset(
                120,
                contentWidth: 1_200,
                totalFrames: 1_200
            ) == -120
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.frameDeltaForConsumedContentOffset(
                -0.1,
                contentWidth: 10_000,
                totalFrames: 1_000
            ) == 1
        )
    }

    @Test func hugeFiniteFrameDeltaSaturatesWithoutIntegerConversionTrap() {
        #expect(
            TimelineDragEdgeAutoScrollPolicy.frameDeltaForConsumedContentOffset(
                -1,
                contentWidth: 1,
                totalFrames: Int.max
            ) == Int.max
        )
        let nudge = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
            requestedContentOffsetDelta: -1,
            contentWidth: 1,
            totalFrames: Int.max,
            currentFrame: Int.max - 1
        )
        #expect(nudge?.targetFrame == Int.max)

        let malformedCurrentFrame = TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
            requestedContentOffsetDelta: -1,
            contentWidth: 1,
            totalFrames: Int.max,
            currentFrame: Int.min
        )
        #expect(malformedCurrentFrame?.targetFrame == Int.max)
    }

    @Test func fixedCenterNudgeConvertsOffsetDirectionToPlayheadFrame() throws {
        let later = try #require(
            TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                requestedContentOffsetDelta: -12,
                contentWidth: 1_200,
                totalFrames: 1_200,
                currentFrame: 600
            )
        )
        #expect(later.targetFrame == 612)
        #expect(later.consumedContentOffsetDelta == -12)

        let earlier = try #require(
            TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                requestedContentOffsetDelta: 12,
                contentWidth: 1_200,
                totalFrames: 1_200,
                currentFrame: 600
            )
        )
        #expect(earlier.targetFrame == 588)
        #expect(earlier.consumedContentOffsetDelta == 12)
    }

    @Test func fixedCenterNudgeStopsAtTimelineBounds() {
        #expect(
            TimelineDragEdgeAutoScrollPolicy.fixedCenterNudge(
                requestedContentOffsetDelta: -12,
                contentWidth: 1_200,
                totalFrames: 1_200,
                currentFrame: 1_200
            ) == nil
        )
    }
}
