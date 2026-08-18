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

    @Test func subtitleMoveUsesTheOuterTwentyPercentOfTheVisibleViewport() {
        let viewportWidth: CGFloat = 100
        let threshold = SubtitleSegmentMoveEdgeAutoScrollPolicy.edgeThreshold(
            viewportWidth: viewportWidth
        )

        #expect(threshold == 20)
        #expect(SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity == 360)
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 0,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == 360
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 20,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == 360
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 20.01,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == 0
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 79.99,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == 0
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 80,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == -360
        )
        #expect(
            TimelineDragEdgeAutoScrollPolicy.contentOffsetVelocity(
                dragScreenX: 100,
                viewportWidth: viewportWidth,
                edgeThreshold: threshold,
                maximumVelocity:
                    SubtitleSegmentMoveEdgeAutoScrollPolicy.maximumVelocity,
                speedMode: .constantMaximum
            ) == -360
        )
    }

    @Test func subtitleMoveAutoScrollRequiresARealFiniteFingerCoordinate() {
        #expect(
            SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: 0,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: true
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: nil,
                targetFrame: 120,
                hasPhysicalHorizontalMovement: true
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: .nan,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: true
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: nil,
                targetFrame: nil,
                hasPhysicalHorizontalMovement: false
            )
        )
        #expect(
            !SubtitleSegmentMoveEdgeAutoScrollPolicy.isInteractionActive(
                dragScreenX: 0,
                targetFrame: 0,
                hasPhysicalHorizontalMovement: false
            )
        )
    }

    @Test func subtitleMoveUsesOriginalTouchAsSlowdownAndReversalPivot() {
        let progress = SubtitleSegmentMoveEdgeAutoScrollProgress()
        let arguments = (
            originalTouchX: CGFloat(50),
            viewportWidth: CGFloat(100),
            edgeThreshold: CGFloat(20),
            maximumVelocity: CGFloat(360)
        )

        #expect(
            progress.contentOffsetVelocity(
                dragScreenX: 70,
                originalTouchX: arguments.originalTouchX,
                viewportWidth: arguments.viewportWidth,
                edgeThreshold: arguments.edgeThreshold,
                maximumVelocity: arguments.maximumVelocity
            ) == 0
        )
        #expect(
            progress.contentOffsetVelocity(
                dragScreenX: 100,
                originalTouchX: arguments.originalTouchX,
                viewportWidth: arguments.viewportWidth,
                edgeThreshold: arguments.edgeThreshold,
                maximumVelocity: arguments.maximumVelocity
            ) == -360
        )
        #expect(
            progress.contentOffsetVelocity(
                dragScreenX: 75,
                originalTouchX: arguments.originalTouchX,
                viewportWidth: arguments.viewportWidth,
                edgeThreshold: arguments.edgeThreshold,
                maximumVelocity: arguments.maximumVelocity
            ) == -180
        )
        #expect(
            progress.contentOffsetVelocity(
                dragScreenX: 50,
                originalTouchX: arguments.originalTouchX,
                viewportWidth: arguments.viewportWidth,
                edgeThreshold: arguments.edgeThreshold,
                maximumVelocity: arguments.maximumVelocity
            ) == 0
        )
        #expect(
            progress.contentOffsetVelocity(
                dragScreenX: 25,
                originalTouchX: arguments.originalTouchX,
                viewportWidth: arguments.viewportWidth,
                edgeThreshold: arguments.edgeThreshold,
                maximumVelocity: arguments.maximumVelocity
            ) == 180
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
