import Testing
@testable import iPadSubtitleEditor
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

    @Test func visibleWindowUsesViewportOffsetWithMargin() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10),
            viewportState: TimelineViewportState(contentOffsetX: -4_000)
        )

        let bounds = SubtitleSegmentRenderWindow.bounds(for: layout, margin: 120)

        #expect(bounds.lowerContentX == 3_880)
        #expect(bounds.upperContentX == 5_120)
    }

    @Test func visibleWindowSkipsFarOffscreenSegments() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 4_036,
            totalFrames: 10_000,
            zoomState: TimelineZoomState(scale: 10),
            viewportState: TimelineViewportState(contentOffsetX: -4_000)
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
            zoomState: TimelineZoomState(scale: 10),
            viewportState: TimelineViewportState(contentOffsetX: -4_000)
        )

        #expect(SubtitleSegmentRenderWindow.intersects(
            startFrame: 3_860,
            endFrame: 3_900,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
        #expect(!SubtitleSegmentRenderWindow.intersects(
            startFrame: 3_820,
            endFrame: 3_850,
            totalFrames: 10_000,
            layout: layout,
            margin: 120
        ))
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
