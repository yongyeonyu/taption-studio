import Testing
@testable import Taption
import UIKit

struct SubtitleSegmentRenderWindowTests {
    @Test func phoneDefaultMarginIsMoreAggressiveThanPadWindow() {
        let phoneMargin = SubtitleSegmentRenderWindow.defaultMargin(
            forViewportWidth: 390,
            idiom: .phone
        )
        let padMargin = SubtitleSegmentRenderWindow.defaultMargin(
            forViewportWidth: 1024,
            idiom: .pad
        )

        #expect(phoneMargin == 96)
        #expect(padMargin > phoneMargin)
    }

    @Test func visibleWindowUsesFixedCenterFrameOffsetWithMargin() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10)
        )

        let bounds = SubtitleSegmentRenderWindow.bounds(for: layout, margin: 120)

        #expect(bounds.lowerContentX == 3_416)
        #expect(bounds.upperContentX == 4_656)
    }

    @Test func retainedPlaybackWindowKeepsSmallPlaybackTicksInsideSameFrameRange() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10)
        )
        let baseRange = SubtitleSegmentRenderWindow.frameRange(
            for: layout,
            totalFrames: 10_000,
            margin: 120
        )
        let retainedRange = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: baseRange,
            layout: layout,
            totalFrames: 10_000
        )
        let nextTickRange = (baseRange.lowerBound + 2)...(baseRange.upperBound + 2)

        #expect(retainedRange.lowerBound <= baseRange.lowerBound)
        #expect(retainedRange.upperBound >= baseRange.upperBound)
        #expect(retainedRange.lowerBound <= nextTickRange.lowerBound)
        #expect(retainedRange.upperBound >= nextTickRange.upperBound)
    }

    @Test func retainedPlaybackWindowMovesOnlyAfterLeavingRetainedTile() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: -4_000,
            playheadContentX: 4_500,
            playheadScreenX: 500,
            isPlayheadVisible: true
        )
        let first = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: 4_000...5_000,
            layout: layout,
            totalFrames: 10_000
        )
        let second = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: 4_050...5_050,
            layout: layout,
            totalFrames: 10_000
        )
        let later = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: 8_100...9_100,
            layout: layout,
            totalFrames: 10_000
        )

        #expect(first == second)
        #expect(first != later)
    }

    @Test func c126HighZoomRetainedPlaybackWindowUsesBoundedPlaybackSpan() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 136_600,
            contentOffsetX: 0,
            playheadContentX: 683,
            playheadScreenX: 683,
            isPlayheadVisible: true
        )
        let baseRange = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: 1_800
        )
        let retainedRange = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: baseRange,
            layout: layout,
            totalFrames: 1_800
        )
        let retainedSpan = max(0, retainedRange.upperBound - retainedRange.lowerBound)
        let baseSpan = max(1, baseRange.upperBound - baseRange.lowerBound)

        #expect(
            SubtitleSegmentRenderWindow.playbackRetainedWindowViewportFactor(for: layout) ==
                SubtitleSegmentRenderWindow.highZoomPlaybackRetainedWindowViewportFactor
        )
        #expect(SubtitleSegmentRenderWindow.highZoomPlaybackRetainedWindowViewportFactor == 4)
        #expect(retainedRange.lowerBound <= baseRange.lowerBound)
        #expect(retainedRange.upperBound >= baseRange.upperBound)
        #expect(retainedSpan <= baseSpan * 2)
    }

    @Test func retainedPlaybackWindowNeverShrinksFullTimelineOverviewRequest() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 199_238.78,
            contentOffsetX: -79_173,
            playheadContentX: 79_856,
            playheadScreenX: 683,
            isPlayheadVisible: true
        )
        let fullTimeline = 0...101_557

        let retainedRange = SubtitleSegmentRenderWindow.retainedPlaybackFrameRange(
            containing: fullTimeline,
            layout: layout,
            totalFrames: 101_557
        )

        #expect(retainedRange == fullTimeline)
    }

    @Test func overviewDynamicSelectionKeepsHighlightChrome() {
        #expect(SubtitleFrameTrackDynamicChromePolicy.drawsChrome(allowsTimelineEditing: false))
        #expect(!SubtitleFrameTrackDynamicChromePolicy.drawsChrome(allowsTimelineEditing: true))
    }

    @Test func wholeSegmentMoveHidesEveryAffectedCanonicalSegment() {
        let moving = UUID()
        let crossed = UUID()
        let replacementSegmentIDs = Set([moving, crossed])

        #expect(
            SubtitleWholeSegmentMoveCanonicalPixelPolicy.hiddenSegmentIDs(
                visualKind: .segmentReorder,
                replacementSegmentIDs: replacementSegmentIDs
            ) == replacementSegmentIDs
        )
        #expect(
            SubtitleWholeSegmentMoveCanonicalPixelPolicy.hiddenSegmentIDs(
                visualKind: .segmentMove,
                replacementSegmentIDs: replacementSegmentIDs
            ) == replacementSegmentIDs
        )
        #expect(
            SubtitleWholeSegmentMoveCanonicalPixelPolicy.hiddenSegmentIDs(
                visualKind: .boundaryTrim,
                replacementSegmentIDs: replacementSegmentIDs
            ).isEmpty
        )
    }

    @Test func wholeSegmentMoveAccumulatesEveryCrossedSegmentUntilRelease() {
        let moving = UUID()
        let firstCrossed = UUID()
        let secondCrossed = UUID()
        let firstStep = SubtitleWholeSegmentMoveVisualPolicy
            .accumulatedReplacementSegmentIDs(
                previousSegmentIDs: [],
                visualKind: .segmentReorder,
                previewSegmentIDs: [moving, firstCrossed],
                sharpSegmentIDs: [moving],
                dimmedSegmentIDs: [firstCrossed]
            )
        let secondStep = SubtitleWholeSegmentMoveVisualPolicy
            .accumulatedReplacementSegmentIDs(
                previousSegmentIDs: firstStep,
                visualKind: .segmentReorder,
                previewSegmentIDs: [moving, secondCrossed],
                sharpSegmentIDs: [moving],
                dimmedSegmentIDs: [secondCrossed]
            )

        #expect(firstStep == [moving, firstCrossed])
        #expect(secondStep == [moving, firstCrossed, secondCrossed])
        #expect(
            SubtitleWholeSegmentMoveVisualPolicy
                .accumulatedReplacementSegmentIDs(
                    previousSegmentIDs: secondStep,
                    visualKind: .boundaryTrim,
                    previewSegmentIDs: [],
                    sharpSegmentIDs: [],
                    dimmedSegmentIDs: []
                )
                .isEmpty
        )
    }

    @Test func wholeSegmentMoveHidesCommitAffectedRowsEvenWhenPreviewGeometryOmitsOne() {
        let moving = UUID()
        let geometryChanged = UUID()
        let orderOnly = UUID()

        let replacementIDs = SubtitleWholeSegmentMoveVisualPolicy
            .accumulatedReplacementSegmentIDs(
                previousSegmentIDs: [],
                visualKind: .segmentReorder,
                previewSegmentIDs: [moving, geometryChanged],
                sharpSegmentIDs: [moving],
                dimmedSegmentIDs: [geometryChanged],
                affectedSegmentIDs: [moving, geometryChanged, orderOnly]
            )

        #expect(replacementIDs == [moving, geometryChanged, orderOnly])
        #expect(
            SubtitleWholeSegmentMoveCanonicalPixelPolicy.hiddenSegmentIDs(
                visualKind: .segmentReorder,
                replacementSegmentIDs: replacementIDs
            ) == [moving, geometryChanged, orderOnly]
        )
    }

    @Test func c115HighZoomPrewarmsRetainedPlaybackWindowBeforePlayback() {
        let normalLayout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 16_000,
            contentOffsetX: 0,
            playheadContentX: 683,
            playheadScreenX: 683,
            isPlayheadVisible: true
        )
        let textVisibleLayout = TimelineViewportLayout(
            viewportWidth: 1_366,
            contentWidth: 30_621,
            contentOffsetX: 0,
            playheadContentX: 683,
            playheadScreenX: 683,
            isPlayheadVisible: true
        )

        #expect(!SubtitleSegmentRenderWindow.prewarmsRetainedPlaybackWindow(for: normalLayout))
        #expect(SubtitleSegmentRenderWindow.prewarmsRetainedPlaybackWindow(for: textVisibleLayout))
    }

    @Test func visibleWindowSkipsFarOffscreenSegments() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10)
        )

        #expect(!SubtitleSegmentRenderWindow.intersects(
            startFrame: 0,
            endFrame: 100,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
        #expect(SubtitleSegmentRenderWindow.intersects(
            startFrame: 3_950,
            endFrame: 4_050,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
    }

    @Test func visibleWindowKeepsNearEdgeSegmentsWarm() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10)
        )

        #expect(SubtitleSegmentRenderWindow.intersects(
            startFrame: 3_400,
            endFrame: 3_430,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
        #expect(!SubtitleSegmentRenderWindow.intersects(
            startFrame: 3_370,
            endFrame: 3_390,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
    }

    @Test func c103VisibleFrameRangeUsesOneViewportPaddingAroundLayoutVisibleRange() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: -4_000,
            playheadContentX: 4_500,
            playheadScreenX: 500,
            isPlayheadVisible: true
        )

        let range = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: 10_000
        )

        #expect(layout.visibleFrameRange(totalFrames: 10_000) == 4_000...5_000)
        #expect(range == 3_000...6_000)
    }

    @Test func c103VisibleFrameRangeClampsViewportPaddingToTotalFrames() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: -9_250,
            playheadContentX: 9_500,
            playheadScreenX: 250,
            isPlayheadVisible: true
        )

        let range = SubtitleSegmentRenderWindow.visibleFrameRangeWithViewportPadding(
            for: layout,
            totalFrames: 10_000
        )

        #expect(layout.visibleFrameRange(totalFrames: 10_000) == 9_250...10_000)
        #expect(range == 8_500...10_000)
    }

    @Test func zoomMovementDefersOneViewportPrewarmUntilSettle() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: -4_000,
            playheadContentX: 4_500,
            playheadScreenX: 500,
            isPlayheadVisible: true
        )

        let moving = SubtitleSegmentRenderWindow.materializationFrameRange(
            for: layout,
            totalFrames: 10_000,
            isMovementInFlight: true
        )
        let settled = SubtitleSegmentRenderWindow.materializationFrameRange(
            for: layout,
            totalFrames: 10_000,
            isMovementInFlight: false
        )

        #expect(moving == 4_000...5_000)
        #expect(settled == 3_000...6_000)
    }

    @Test func overviewDoesNotMaterializeTimelineEditBodies() {
        #expect(
            !SubtitleTimelineSegmentMaterializationPolicy.materializesEditBodies(
                allowsTimelineEditing: false
            )
        )
        #expect(
            SubtitleTimelineSegmentMaterializationPolicy.materializesEditBodies(
                allowsTimelineEditing: true
            )
        )
    }

    @Test func blockVisibleOverviewKeepsWidthEligibleTextAvailableBelowEditZoom() {
        #expect(
            SubtitleTimelineSegmentMaterializationPolicy.allowsTextOverview(
                showsTimelineSegmentBlocks: true
            )
        )
        #expect(
            !SubtitleTimelineSegmentMaterializationPolicy.allowsTextOverview(
                showsTimelineSegmentBlocks: false
            )
        )
    }

    @Test func settledMaterializationBiasesWarmMarginTowardLastMovementDirection() {
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: 10_000,
            contentOffsetX: -4_000,
            playheadContentX: 4_500,
            playheadScreenX: 500,
            isPlayheadVisible: true
        )

        let later = SubtitleSegmentRenderWindow.materializationFrameRange(
            for: layout,
            totalFrames: 10_000,
            isMovementInFlight: false,
            lastMovementDirection: .towardLaterFrames
        )
        let earlier = SubtitleSegmentRenderWindow.materializationFrameRange(
            for: layout,
            totalFrames: 10_000,
            isMovementInFlight: false,
            lastMovementDirection: .towardEarlierFrames
        )

        #expect(later == 3_500...6_500)
        #expect(earlier == 2_500...5_500)
    }

    @Test func visibleBlockIndexRangeReturnsContiguousVisibleWindow() {
        let starts = [0, 101, 201, 301, 401]
        let ends = [100, 200, 300, 400, 500]

        let range = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: starts.count,
            lowerBoundFrame: 150,
            upperBoundFrame: 350,
            startFrameAt: { starts[$0] },
            endFrameAt: { ends[$0] }
        )

        #expect(range == 1...3)
    }

    @Test func visibleBlockIndexRangeIncludesEarlierOverlappingBlocks() {
        let starts = [0, 80, 160, 260]
        let ends = [220, 140, 240, 320]

        let range = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: starts.count,
            lowerBoundFrame: 150,
            upperBoundFrame: 180,
            startFrameAt: { starts[$0] },
            endFrameAt: { ends[$0] }
        )

        // Block 0 starts outside the lower bound but extends into the visible window.
        #expect(range == 0...2)
    }

    @Test func visibleBlockIndexRangeReturnsNilWhenAllBlocksOutsideWindow() {
        let starts = [0, 100, 200]
        let ends = [50, 150, 250]

        let range = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: starts.count,
            lowerBoundFrame: 300,
            upperBoundFrame: 350,
            startFrameAt: { starts[$0] },
            endFrameAt: { ends[$0] }
        )

        #expect(range == nil)
    }
}
