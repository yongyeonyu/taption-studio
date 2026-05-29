import CoreGraphics
import Testing
@testable import iPadSubtitleEditor

struct TimelineTrackpadDotPatternTests {
    @Test func defaultExcludedRectsAreEmptyWhenControlsLiveOutsideMainTrackpad() {
        let rects = TimelineTrackpadDotPattern.defaultExcludedRects(
            for: CGSize(width: 360, height: 180)
        )

        #expect(rects.isEmpty)
    }

    @Test func dotCentersCoverTopAndBottomWhenNoOverlayExclusionBandExists() {
        let size = CGSize(width: 180, height: 180)
        let centers = TimelineTrackpadDotPattern.dotCenters(in: size, excludedRects: [])

        #expect(!centers.isEmpty)
        #expect(centers.contains(where: { $0.y <= 20 }))
        #expect(centers.contains(where: { $0.y >= size.height - TimelineTrackpadDotPattern.edgeInset - 8 }))
    }

    @Test func tallerTrackpadProducesMoreDotsAutomatically() {
        let narrow = TimelineTrackpadDotPattern.dotCenters(
            in: CGSize(width: 360, height: 120),
            excludedRects: TimelineTrackpadDotPattern.defaultExcludedRects(
                for: CGSize(width: 360, height: 120)
            )
        )
        let tall = TimelineTrackpadDotPattern.dotCenters(
            in: CGSize(width: 360, height: 240),
            excludedRects: TimelineTrackpadDotPattern.defaultExcludedRects(
                for: CGSize(width: 360, height: 240)
            )
        )

        #expect(tall.count > narrow.count)
    }

    @Test func cachedDotPathKeepsSameBoundingBoxAcrossRepeatedCalls() {
        let size = CGSize(width: 320, height: 180)
        let excluded = TimelineTrackpadDotPattern.defaultExcludedRects(for: size)
        let first = TimelineTrackpadDotPattern.dotPath(in: size, excludedRects: excluded)
        let second = TimelineTrackpadDotPattern.dotPath(in: size, excludedRects: excluded)

        #expect(!first.boundingBox.isNull)
        #expect(first.boundingBox == second.boundingBox)
    }

    @Test func subtitleRenderWindowFrameRangeMatchesVisibleBounds() {
        let layout = TimelineViewportLayout(
            viewportWidth: 500,
            contentWidth: 2_000,
            contentOffsetX: -300,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )

        let frameRange = SubtitleSegmentRenderWindow.frameRange(
            for: layout,
            totalFrames: 2_000,
            margin: 0
        )

        #expect(frameRange.lowerBound == 300)
        #expect(frameRange.upperBound == 800)
    }

    @Test func subtitleRenderWindowIntersectsIncludesBoundaryTouch() {
        let layout = TimelineViewportLayout(
            viewportWidth: 500,
            contentWidth: 2_000,
            contentOffsetX: -300,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )

        #expect(
            SubtitleSegmentRenderWindow.intersects(
                startFrame: 100,
                endFrame: 300,
                totalFrames: 2_000,
                layout: layout,
                margin: 0
            )
        )
        #expect(
            !SubtitleSegmentRenderWindow.intersects(
                startFrame: 100,
                endFrame: 299,
                totalFrames: 2_000,
                layout: layout,
                margin: 0
            )
        )
    }
}
