import CoreGraphics
import Testing
@testable import Taption

struct TimelineViewportLayoutTests {
    @Test func canonicalLaneProjectionKeepsDivergentLocalContainersOnOneFrameMap() {
        let canonicalWidth: CGFloat = 983.52
        let waveformWidth = TimelineLaneProjectionContract.resolvedViewportWidth(
            canonicalWidth: canonicalWidth,
            localWidth: 983.52
        )
        let subtitleWidth = TimelineLaneProjectionContract.resolvedViewportWidth(
            canonicalWidth: canonicalWidth,
            localWidth: 846.92
        )

        #expect(waveformWidth == canonicalWidth)
        #expect(subtitleWidth == canonicalWidth)

        let totalFrames = 103_849
        let sampledFrames = [0, 175, 24_000, 60_899, totalFrames]
        let triangleScale = TimelineZoomState.timelineEditingScaleThreshold(
            totalDuration: 1_731,
            detailWindowDuration: 8
        )
        for scale in [TimelineZoomState.fitScale, triangleScale, TimelineZoomState.maximumScale] {
            let zoomState = TimelineZoomState(scale: scale)
            let waveform = TimelineViewportLayout.make(
                viewportWidth: waveformWidth,
                currentFrame: 60_899,
                totalFrames: totalFrames,
                zoomState: zoomState,
                followsPlaybackCentered: true,
                displayScale: 2
            )
            let subtitle = TimelineViewportLayout.make(
                viewportWidth: subtitleWidth,
                currentFrame: 60_899,
                totalFrames: totalFrames,
                zoomState: zoomState,
                followsPlaybackCentered: true,
                displayScale: 2
            )

            #expect(waveform.viewportWidth == subtitle.viewportWidth)
            #expect(waveform.contentWidth == subtitle.contentWidth)
            #expect(waveform.contentOffsetX == subtitle.contentOffsetX)
            #expect(waveform.playheadScreenX == subtitle.playheadScreenX)
            for frame in sampledFrames {
                #expect(abs(
                    waveform.viewportX(frame: frame, totalFrames: totalFrames)
                        - subtitle.viewportX(frame: frame, totalFrames: totalFrames)
                ) <= 0.5)
            }
        }
    }

    @Test func canonicalLaneProjectionFallsBackOnlyForStandaloneSurface() {
        #expect(
            TimelineLaneProjectionContract.resolvedViewportWidth(
                canonicalWidth: nil,
                localWidth: 846.92
            ) == 846.92
        )
        #expect(
            TimelineLaneProjectionContract.resolvedViewportWidth(
                canonicalWidth: .nan,
                localWidth: 0
            ) == 1
        )
    }

    @Test func frameXCoordinateCacheResolvesTimelineFrameCoordinates() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 1_200,
            totalFrames: 1_200,
            displayScale: 2
        )

        #expect(cache.coordinateCount == 1_201)
        #expect(cache.contentX(forFrame: 0) == 0)
        #expect(cache.contentX(forFrame: 600) == 600)
        #expect(cache.contentX(forFrame: 1_200) == 1_200)
    }

    @Test func frameXTransformKeepsTimelineLanesOnOneMapping() {
        let contentWidth: CGFloat = 4_000
        let totalFrames = 1_200
        let frame = 333
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let geometry = TimelineViewportFrameGeometry(
            contentWidth: contentWidth,
            contentOffsetX: -900,
            totalFrames: totalFrames
        )
        let layout = TimelineViewportLayout(
            viewportWidth: 1_000,
            contentWidth: contentWidth,
            contentOffsetX: -900,
            playheadContentX: transform.contentX(forFrame: frame),
            playheadScreenX: transform.contentX(forFrame: frame) - 900,
            isPlayheadVisible: true
        )
        let snapshot = TimelineSnapshot(
            documentVersion: 1,
            totalFrames: totalFrames,
            fps: 60,
            segments: [],
            clips: []
        )
        let expectedX = transform.contentX(forFrame: frame)

        #expect(transform.normalizedPosition(forFrame: frame) == Double(frame) / Double(totalFrames))
        #expect(cache.contentX(forFrame: frame) == expectedX)
        #expect(geometry.xPosition(frame: frame) == expectedX)
        #expect(layout.contentX(frame: frame, totalFrames: totalFrames) == expectedX)
        #expect(
            NLEClipStripTimelineLayout.contentX(
                forFrame: frame,
                totalFrames: totalFrames,
                contentWidth: contentWidth,
                viewportWidth: 1_000
            ) == expectedX
        )
        #expect(snapshot.contentX(forFrame: frame, contentWidth: contentWidth) == expectedX)
        #expect(
            SubtitleSegmentDragPreviewPolicy.contentX(
                frame: frame,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            ) == expectedX
        )
    }

    @Test func frameXTransformPreservesNearestFloorAndCeilBoundaries() {
        let transform = TimelineFrameXTransform(
            contentWidth: 4_000,
            totalFrames: 1_000
        )
        let midpointX = (
            transform.contentX(forFrame: 250)
                + transform.contentX(forFrame: 251)
        ) / 2

        #expect(transform.contentFrame(atContentX: midpointX) == 251)
        #expect(transform.contentFrame(atContentX: midpointX, rounding: .down) == 250)
        #expect(transform.contentFrame(atContentX: midpointX, rounding: .up) == 251)
        #expect(transform.contentFrame(atContentX: -CGFloat.infinity) == 0)
        #expect(transform.contentFrame(atContentX: CGFloat.infinity) == 0)
        #expect(transform.contentFrame(atContentX: -100) == 0)
        #expect(transform.contentFrame(atContentX: 5_000) == 1_000)
    }

    @Test func frameXTransformRoundTripsLongProjectAtFractionalContentWidth() {
        let totalFrames = 101_555
        let transform = TimelineFrameXTransform(
            contentWidth: 295_832.48,
            totalFrames: totalFrames
        )

        for frame in stride(from: 0, through: totalFrames, by: 137) {
            #expect(
                transform.contentFrame(
                    atContentX: transform.contentX(forFrame: frame)
                ) == frame
            )
        }
        #expect(
            transform.contentFrame(
                atContentX: transform.contentX(forFrame: totalFrames)
            ) == totalFrames
        )
    }

    @Test func frameXCoordinateCacheClampsFrameLookup() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 2_400,
            totalFrames: 1_200,
            displayScale: 2
        )

        #expect(cache.contentX(forFrame: -100) == 0)
        #expect(cache.contentX(forFrame: 2_000) == 2_400)
    }

    @Test func frameXCoordinateCacheMatchesViewportGeometry() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_200
        )
        let geometry = TimelineViewportFrameGeometry(
            contentWidth: 4_000,
            contentOffsetX: -1_500,
            totalFrames: 1_200
        )

        #expect(abs(cache.contentX(forFrame: 300) - geometry.xPosition(frame: 300)) < 0.001)
        #expect(abs(cache.screenX(forFrame: 300, contentOffsetX: -1_500) - geometry.viewportX(frame: 300)) < 0.001)
    }

    @Test func frameXCoordinateCacheMapsViewportXBackToNearestFrame() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_000
        )

        #expect(cache.viewportFrame(atViewportX: 500, contentOffsetX: -500) == 250)
        #expect(cache.viewportFrame(atViewportX: -200, contentOffsetX: -500) == 75)
        #expect(cache.viewportFrame(atViewportX: 4_500, contentOffsetX: -500) == 1_000)
    }

    @Test func frameXCoordinateCacheDoesNotQuantizeContentCoordinatesByDisplayScale() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 1_000,
            totalFrames: 3,
            displayScale: 2
        )

        #expect(abs(cache.contentX(forFrame: 1) - 333.333_333) < 0.001)
    }

    @Test func frameXCoordinateCacheInterpolatesFractionalRenderFrames() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_200,
            displayScale: 2
        )
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2
        )

        #expect(abs(cache.contentX(forFrame: 600.5) - layout.playheadContentX) < 0.001)
        #expect(cache.screenX(
            forFrame: 600.5,
            contentOffsetX: layout.contentOffsetX,
            displayScale: 2
        ) == layout.playheadScreenX)
    }

    @Test func frameXCoordinateCacheSignatureDetectsZoomOrScaleChanges() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_200,
            displayScale: 2
        )

        #expect(cache.matches(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2))
        #expect(!cache.matches(contentWidth: 4_100, totalFrames: 1_200, displayScale: 2))
        #expect(!cache.matches(contentWidth: 4_000, totalFrames: 1_201, displayScale: 2))
        #expect(!cache.matches(contentWidth: 4_000, totalFrames: 1_200, displayScale: 3))
    }

    @Test func frameXCoordinateCacheStoreReusesMatchingSignature() {
        var store = TimelineFrameXCoordinateCacheStore()

        let first = store.resolve(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2)
        let second = store.resolve(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2)

        #expect(first.coordinateCount == second.coordinateCount)
        #expect(first.contentX(forFrame: 600) == second.contentX(forFrame: 600))
        #expect(store.rebuildCount == 1)
    }

    @Test func frameXCoordinateCacheStoreRebuildsWhenSignatureChanges() {
        var store = TimelineFrameXCoordinateCacheStore()

        _ = store.resolve(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2)
        _ = store.resolve(contentWidth: 4_500, totalFrames: 1_200, displayScale: 2)
        _ = store.resolve(contentWidth: 4_500, totalFrames: 1_201, displayScale: 2)
        _ = store.resolve(contentWidth: 4_500, totalFrames: 1_201, displayScale: 3)

        #expect(store.rebuildCount == 4)
    }

    @Test func frameXCoordinateCacheStoreInvalidationForcesRebuild() {
        var store = TimelineFrameXCoordinateCacheStore()

        _ = store.resolve(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2)
        store.invalidate()
        _ = store.resolve(contentWidth: 4_000, totalFrames: 1_200, displayScale: 2)

        #expect(store.rebuildCount == 2)
    }

    @Test func frameXCoordinateCacheStoreIsScrollOffsetInvariant() {
        // The frame → content-x mapping (content_width * frame / total_frames)
        // does not depend on the scroll/content offset, so panning the viewport
        // during a scrub never invalidates the cache; only a zoom
        // (content_width), a project change (total_frames) or a display-scale
        // change does. This is the frame-x analogue of coalescing scroll churn.
        var store = TimelineFrameXCoordinateCacheStore()
        let cache = store.resolve(contentWidth: 4_000, totalFrames: 5_400, displayScale: 2)
        #expect(store.rebuildCount == 1)

        // Re-resolving with identical mapping inputs (only the caller's scroll
        // offset moved, which is not a cache input) reuses the cache.
        _ = store.resolve(contentWidth: 4_000, totalFrames: 5_400, displayScale: 2)
        #expect(store.rebuildCount == 1)

        // One cache maps the same frame to different viewport X across offsets
        // without any rebuild.
        let atRest = cache.viewportFrame(atViewportX: 500, contentOffsetX: 0)
        let scrolled = cache.viewportFrame(atViewportX: 500, contentOffsetX: -1_200)
        #expect(atRest != scrolled)
        #expect(store.rebuildCount == 1)

        // A genuine zoom (content_width) change rebuilds.
        _ = store.resolve(contentWidth: 8_000, totalFrames: 5_400, displayScale: 2)
        #expect(store.rebuildCount == 2)
    }

    @Test func frameXCoordinateCacheEvaluatesLinearMappingAnalyticallyAtScale() {
        // No materialized coordinate table: a full-timeline (0% zoom) cache with
        // a very large frame count still resolves exact linear coordinates.
        let totalFrames = 500_000
        let contentWidth: CGFloat = 3_000_000
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: contentWidth,
            totalFrames: totalFrames,
            displayScale: 2
        )

        #expect(cache.coordinateCount == totalFrames + 1)
        for frame in [0, 1, 123_456, 250_000, totalFrames] {
            let expected = contentWidth * CGFloat(frame) / CGFloat(totalFrames)
            #expect(cache.contentX(forFrame: frame) == expected)
        }
        // Over/under-range frames clamp to the timeline ends.
        #expect(cache.contentX(forFrame: -10) == 0)
        #expect(cache.contentX(forFrame: totalFrames + 10) == contentWidth)
    }

    @Test func frameXCoordinateCacheContentFrameRoundTripsAnalyticContentX() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_000,
            displayScale: 2
        )

        for frame in [0, 1, 250, 333, 500, 999, 1_000] {
            #expect(cache.contentFrame(atContentX: cache.contentX(forFrame: frame)) == frame)
        }
        // Midpoint between two frames keeps the upper-on-tie nearest behavior.
        let midpointX = (cache.contentX(forFrame: 250) + cache.contentX(forFrame: 251)) / 2
        #expect(cache.contentFrame(atContentX: midpointX) == 251)
    }

    @Test @MainActor func frameXCoordinateCacheOwnerReusesTrackpadSignature() {
        let owner = TimelineFrameXCoordinateCacheOwner()

        let first = owner.resolve(
            contentWidth: 4_000,
            totalFrames: 1_200,
            displayScale: 2,
            isPlaying: false,
            surfaceRole: "timeline_trackpad"
        )
        let second = owner.resolve(
            contentWidth: 4_000,
            totalFrames: 1_200,
            displayScale: 2,
            isPlaying: false,
            surfaceRole: "timeline_trackpad"
        )

        #expect(first.coordinateCount == second.coordinateCount)
        #expect(first.contentX(forFrame: 600) == second.contentX(forFrame: 600))
        #expect(owner.rebuildCount == 1)
    }

    @Test func frameXCoordinateCachePolicySkipsPlaceholderGeometry() {
        #expect(!TimelineFrameXCoordinateCachePolicy.shouldResolveCache(viewportWidth: 1, totalFrames: 1_200))
        #expect(!TimelineFrameXCoordinateCachePolicy.shouldResolveCache(viewportWidth: 1_000, totalFrames: 1))
        #expect(TimelineFrameXCoordinateCachePolicy.shouldResolveCache(viewportWidth: 1_000, totalFrames: 1_200))
    }

    @Test func layoutMakeAcceptsMatchingFrameXCacheWithoutGeometryDrift() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_200,
            displayScale: 2
        )
        let cached = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2,
            frameXCache: cache
        )
        let uncached = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2
        )

        #expect(abs(cached.viewportWidth - uncached.viewportWidth) < 0.001)
        #expect(abs(cached.contentWidth - uncached.contentWidth) < 0.001)
        #expect(abs(cached.contentOffsetX - uncached.contentOffsetX) < 0.001)
        #expect(abs(cached.playheadContentX - uncached.playheadContentX) < 0.001)
        #expect(abs(cached.playheadScreenX - uncached.playheadScreenX) < 0.001)
        #expect(cached.isPlayheadVisible == uncached.isPlayheadVisible)
    }

    @Test func layoutUsesMatchingFrameXCacheForReverseScrubMapping() {
        let cache = TimelineFrameXCoordinateCache(
            contentWidth: 4_000,
            totalFrames: 1_000,
            displayScale: 2
        )
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -500),
            displayScale: 2,
            frameXCache: cache
        )

        #expect(NLEDragSkimmingPolicy.frame(
            atViewportX: 500,
            layout: layout,
            totalFrames: 1_000,
            surface: .globalCanvasDrag
        ) == 250)
        #expect(NLEDragSkimmingPolicy.frame(
            atViewportX: -200,
            layout: layout,
            totalFrames: 1_000,
            surface: .globalCanvasDrag
        ) == 75)
    }

    @Test func layoutMakeIgnoresMismatchedFrameXCache() {
        let mismatchedCache = TimelineFrameXCoordinateCache(
            contentWidth: 1_000,
            totalFrames: 1_200,
            displayScale: 2
        )
        let cached = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2,
            frameXCache: mismatchedCache
        )
        let uncached = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2
        )

        #expect(abs(cached.playheadContentX - uncached.playheadContentX) < 0.001)
        #expect(abs(cached.playheadScreenX - uncached.playheadScreenX) < 0.001)
    }

    // Legacy-path contract (kill-switch only): fixed-center playhead is the
    // product default since 2026-07-07, so legacy viewport semantics are
    // pinned with `usesFixedCenterPlayhead: false` until the legacy follow
    // paths are removed.
    @Test func fitModeKeepsTimelineCoordinatesAlignedToViewport() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 300,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 1),
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentWidth == 1_000)
        #expect(layout.contentOffsetX == 0)
        #expect(layout.playheadContentX == 250)
        #expect(layout.playheadScreenX == 250)
        #expect(layout.isPlayheadVisible)
    }

    @Test func zoomModeKeepsManualPanInsteadOfPinningPlayheadToCenter() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 300,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -180),
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 1_000)
        #expect(layout.playheadScreenX == 820)
        #expect(layout.contentOffsetX == -180)
        #expect(layout.isPlayheadVisible)
    }

    @Test func zoomModeLetsManualPanMovePastPlayhead() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 300,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -3_000),
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 1_000)
        #expect(layout.playheadScreenX == 36.0)
        #expect(layout.contentOffsetX == -964.0)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowCentersPlayheadWhenTimelineCanScroll() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 600,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -180),
            followsPlaybackCentered: true
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 2_000)
        #expect(layout.contentOffsetX == -1_500)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowAcceptsFractionalRenderFrameForSmoothDisplayRefresh() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.5,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true
        )

        #expect(layout.contentWidth == 4_000)
        #expect(abs(layout.playheadContentX - 2_001.666_667) < 0.001)
        #expect(abs(layout.contentOffsetX + 1_501.666_667) < 0.001)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowPixelAlignsViewportOffsetWhenDisplayScaleIsProvided() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            playheadFrame: 600.25,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true,
            displayScale: 2
        )

        #expect(layout.contentWidth == 4_000)
        #expect(abs(layout.playheadContentX - 2_000.833_333) < 0.001)
        #expect(layout.contentOffsetX == -1_501)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowKeepsPlayheadCenteredWhenCenterIsReachable() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 480,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -900),
            followsPlaybackCentered: true
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 1_600)
        #expect(layout.contentOffsetX == -1_100)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowUsesCenterAfterNaturalStateLocks() {
        var viewportState = TimelineViewportState(contentOffsetX: -900)
        viewportState.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_200
        )
        viewportState.followPlayheadNaturally(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            playheadContentX: 1_500
        )
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 450,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: viewportState,
            followsPlaybackCentered: true
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 1_500)
        #expect(layout.contentOffsetX == -1_000)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func playbackFollowKeepsEarlyPlayheadMovingUntilCenterIsReachable() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 60,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 4),
            followsPlaybackCentered: true
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.playheadContentX == 200)
        #expect(layout.contentOffsetX == 300)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func framePositionsUseClampedFrameGridAcrossContentWidth() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 500,
            currentFrame: 0,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 2)
        )

        #expect(layout.xPosition(frame: 250, totalFrames: 1_000) == 250)
        #expect(layout.xPosition(frame: -50, totalFrames: 1_000) == 0)
        #expect(layout.xPosition(frame: 1_500, totalFrames: 1_000) == 1_000)
    }

    @Test func viewportScrubXConvertsThroughCurrentTimelineOffset() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -500)
        )

        #expect(layout.contentWidth == 4_000)
        #expect(layout.frame(atViewportX: 500, totalFrames: 1_000) == 250)
        #expect(layout.frame(atViewportX: -200, totalFrames: 1_000) == 75)
        #expect(layout.frame(atViewportX: 4_500, totalFrames: 1_000) == 1_000)
    }

    @Test func viewportFrameTickPositionsKeepFractionalPanAlignment() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -503.5),
            usesFixedCenterPlayhead: false
        )

        #expect(layout.viewportX(frame: 125, totalFrames: 1_000) == -3.5)
        #expect(layout.viewportX(frame: 375, totalFrames: 1_000) == 996.5)
    }

    @Test func viewportTickRoundTripsBackToSameFrameEvenWhenPanIsFractional() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -503.5)
        )

        let targetX = layout.viewportX(frame: 375, totalFrames: 1_000)

        #expect(layout.frame(atViewportX: targetX, totalFrames: 1_000) == 375)
    }

    @Test func frameGeometryMatchesLayoutCoordinateConversions() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -503.5)
        )
        let geometry = layout.frameGeometry(totalFrames: 1_000)

        #expect(geometry.xPosition(frame: 375) == layout.xPosition(frame: 375, totalFrames: 1_000))
        #expect(geometry.viewportX(frame: 375) == layout.viewportX(frame: 375, totalFrames: 1_000))
        #expect(geometry.frame(atViewportX: 996.5) == layout.frame(atViewportX: 996.5, totalFrames: 1_000))
    }

    /// `xPosition(frame:)` is content-space and MUST NOT depend on scroll
    /// (`contentOffsetX`). `SubtitleFrameTrackCacheGeneration.visibleLayout`
    /// relies on this: its token extracts only `contentWidth`/`totalFrames`
    /// from `frameGeometry` and lets `renderFrameRange` (which moves with
    /// scroll) carry viewport motion. If `xPosition` ever folds in
    /// `contentOffsetX`, the visible-layout cache would silently hit stale
    /// block geometry while scrolling — this test fails loudly first.
    @Test func frameGeometryXPositionIsScrollInvariant() {
        let scrolledLeft = TimelineViewportFrameGeometry(
            contentWidth: 4_000,
            contentOffsetX: -1_500,
            totalFrames: 1_200
        )
        let scrolledRight = TimelineViewportFrameGeometry(
            contentWidth: 4_000,
            contentOffsetX: -3_100,
            totalFrames: 1_200
        )

        for frame in [0, 1, 300, 600, 1_199, 1_200] {
            #expect(scrolledLeft.xPosition(frame: frame) == scrolledRight.xPosition(frame: frame))
        }
        // Guard against a vacuous pass: the two geometries really are at
        // different scroll offsets, so `viewportX` (which does fold in the
        // offset) must diverge by exactly the offset delta.
        #expect(scrolledLeft.viewportX(frame: 300) != scrolledRight.viewportX(frame: 300))
        #expect(
            abs((scrolledLeft.viewportX(frame: 300) - scrolledRight.viewportX(frame: 300)) - 1_600) < 0.001
        )
    }

    @Test func visibleTimeRangeFollowsViewportOffset() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -500)
        )

        let range = layout.visibleTimeRange(duration: 100)

        #expect(range.lowerBound == 12.5)
        #expect(range.upperBound == 37.5)
    }

    @Test func visibleFrameRangeFollowsViewportOffsetForViewportOnlyRendering() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -500)
        )

        #expect(layout.visibleFrameRange(totalFrames: 1_000) == 125...375)
    }

    @Test func viewportRevealsDraggedSegmentNearRightEdge() {
        var viewportState = TimelineViewportState(contentOffsetX: -500)

        viewportState.revealContentRange(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            startContentX: 1_360,
            endContentX: 1_560,
            edgeInset: 120
        )

        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 365,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: viewportState,
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentOffsetX == -680)
        #expect(1_560 + layout.contentOffsetX == 880)
    }

    @Test func viewportRevealsDraggedSegmentNearLeftEdge() {
        var viewportState = TimelineViewportState(contentOffsetX: -500)

        viewportState.revealContentRange(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            startContentX: 420,
            endContentX: 520,
            edgeInset: 100
        )

        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 117,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: viewportState,
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentOffsetX == -320)
        #expect(420 + layout.contentOffsetX == 100)
    }
}
