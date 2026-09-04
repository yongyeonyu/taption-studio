import CoreGraphics
import Testing
import TaptionCoreEngine

struct ExpandedGeometryPoliciesTests {
    @Test func frameTransformRoundTripsAndClamps() {
        let transform = PackagedTimelineFrameXTransform(
            contentWidth: 1_000,
            totalFrames: 10_000
        )
        #expect(transform.contentX(forFrame: 2_500) == 250)
        #expect(transform.contentFrame(atContentX: 250) == 2_500)
        #expect(transform.contentFrame(atContentX: 2_000) == 10_000)
        #expect(transform.normalizedPosition(forFrame: 2_500) == 0.25)
    }

    @Test func frameTransformVisibleRangeUsesRoundedEdgesAndViewportPadding() {
        let transform = PackagedTimelineFrameXTransform(
            contentWidth: 10_000,
            totalFrames: 10_000
        )

        #expect(
            transform.visibleFrameRange(
                viewportWidth: 1_000,
                contentOffsetX: -4_000
            ) == 4_000...5_000
        )
        #expect(
            transform.visibleFrameRangeWithViewportPadding(
                viewportWidth: 1_000,
                contentOffsetX: -4_000
            ) == 3_000...6_000
        )
        #expect(
            transform.visibleFrameRangeWithViewportPadding(
                viewportWidth: 1_000,
                contentOffsetX: -9_250
            ) == 8_500...10_000
        )
    }

    @Test func globalCanvasKeepsPlayheadIndependentFromViewportClamp() {
        let bounds = CGRect(x: 3, y: 0, width: 1_024, height: 20)
        let box = GlobalCanvasPresentationGeometry.viewportBox(
            startFrame: 4_000,
            endFrame: 4_001,
            canvasBounds: bounds,
            totalFrames: 100_000
        )
        #expect(box.isMinimumWidthClamped)
        let x = GlobalCanvasPresentationGeometry.playheadX(
            playheadFrame: 40_000,
            canvasBounds: bounds,
            totalFrames: 100_000
        )
        #expect(
            GlobalCanvasPresentationGeometry.playheadDeltaFrames(
                drawnX: x,
                playheadFrame: 40_000,
                canvasBounds: bounds,
                totalFrames: 100_000
            ) == 0
        )
    }

    @Test func minimumViewportBoxRemainsVisibleAtBothCanvasEdges() {
        let bounds = CGRect(x: 3, y: 0, width: 1_024, height: 20)
        let leading = GlobalCanvasPresentationGeometry.viewportBox(
            startFrame: 0,
            endFrame: 1,
            canvasBounds: bounds,
            totalFrames: 100_000
        )
        let trailing = GlobalCanvasPresentationGeometry.viewportBox(
            startFrame: 99_999,
            endFrame: 100_000,
            canvasBounds: bounds,
            totalFrames: 100_000
        )

        #expect(leading.isMinimumWidthClamped)
        #expect(trailing.isMinimumWidthClamped)
        #expect(leading.pathRect.minX >= bounds.minX)
        #expect(trailing.pathRect.maxX <= bounds.maxX)
        #expect(leading.paintedMinX >= bounds.minX)
        #expect(trailing.paintedMaxX <= bounds.maxX)
        #expect(leading.pathRect.width == trailing.pathRect.width)
    }

    @Test func markerHitFiltersBoundsAndDistance() {
        let size = CGSize(width: 100, height: 40)
        #expect(
            GlobalCanvasMarkerHitPolicy.nearestMarkerFrame(
                at: CGPoint(x: 50, y: 4),
                canvasSize: size,
                totalFrames: 100,
                markerFrames: [-1, 50, 101]
            ) == 50
        )
        #expect(
            GlobalCanvasMarkerHitPolicy.nearestMarkerFrame(
                at: CGPoint(x: 50, y: 40),
                canvasSize: size,
                totalFrames: 100,
                markerFrames: [50]
            ) == nil
        )
    }

    @Test func canvasSnapIsFreeUntilCenterOrGridOwnsAnAxis() {
        let free = PackagedVideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 13, y: -26.5),
            axis: .both
        )
        #expect(free.position == CGPoint(x: 13, y: -26.5))
        #expect(free.hapticTarget == nil)

        let snapped = PackagedVideoCanvasCenterSnapPolicy.snap(
            candidate: CGPoint(x: 5, y: 21.4),
            axis: .both
        )
        #expect(snapped.position == CGPoint(x: 0, y: 20))
        #expect(snapped.hapticTarget?.horizontal == 0)
        #expect(snapped.hapticTarget?.vertical == 20)
    }

    @Test func trackpadLayoutKeepsOneSharedRightRailWidth() {
        #expect(PackagedTimelineTrackpadSurfaceLayout.specialAreaRowCount == 5)
        #expect(PackagedTimelineTrackpadSurfaceLayout.compactSpecialAreaHeight == 280)
        let layout = PackagedTimelineTrackpadSurfaceLayout(
            totalSize: CGSize(
                width: 360,
                height: PackagedTimelineTrackpadSurfaceLayout.compactControlColumnHeight
            ),
            stretchesSpecialArea: false
        )
        #expect(layout.zoomToolbarFrame.width == layout.specialAreaFrame.width)
        #expect(
            layout.mainTrackpadSize.width
                == 360 - PackagedTimelineTrackpadSurfaceLayout.controlColumnOuterWidth
        )
        #expect(
            layout.specialAreaFrame.height
                == PackagedTimelineTrackpadSurfaceLayout.compactSpecialAreaHeight
        )
    }
}
