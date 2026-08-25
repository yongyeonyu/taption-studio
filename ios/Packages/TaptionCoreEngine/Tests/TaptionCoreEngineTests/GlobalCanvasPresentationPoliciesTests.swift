import CoreGraphics
import Testing
import TaptionCoreEngine

@Suite("Global canvas presentation policies")
struct GlobalCanvasPresentationPoliciesTests {
    @Test func previewFrameUsesPlaybackOrNavigationFocusAndClamps() {
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: 45,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: true
        ) == 90)
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: 250,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: false
        ) == 180)
        #expect(GlobalCanvasPreviewFramePolicy.frame(
            navigationFocusFrame: -20,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: false
        ) == 0)
    }

    @Test func viewportBoxPaintedEndpointsRoundTripAtNarrowWidths() {
        let bounds = CGRect(x: 0, y: 0, width: 1_366, height: 28)
        let totalFrames = 76_074
        let centerFrame = totalFrames / 2
        let pointsPerFrame = bounds.width / CGFloat(totalFrames)

        for width in [0, 1, 2, 3, 4] as [CGFloat] {
            let frameDelta = Int((width / pointsPerFrame).rounded())
            let box = GlobalCanvasPresentationGeometry.viewportBox(
                startFrame: centerFrame,
                endFrame: centerFrame + frameDelta,
                canvasBounds: bounds,
                totalFrames: totalFrames
            )

            expectActualStrokeMatchesReportedEndpoints(
                box,
                startFrame: centerFrame,
                endFrame: centerFrame + frameDelta,
                canvasBounds: bounds,
                totalFrames: totalFrames,
                label: "\(width)pt center"
            )
        }
    }

    @Test func viewportBoxPaintedEndpointsStayExactAtBothCanvasEdges() {
        let bounds = CGRect(x: 0, y: 0, width: 1_366, height: 28)
        let totalFrames = 76_074
        let pointsPerFrame = bounds.width / CGFloat(totalFrames)

        for width in [0, 1, 2, 3, 4] as [CGFloat] {
            let frameDelta = Int((width / pointsPerFrame).rounded())
            for frames in [
                (start: 0, end: frameDelta, edge: "leading"),
                (
                    start: totalFrames - frameDelta,
                    end: totalFrames,
                    edge: "trailing"
                )
            ] {
                let box = GlobalCanvasPresentationGeometry.viewportBox(
                    startFrame: frames.start,
                    endFrame: frames.end,
                    canvasBounds: bounds,
                    totalFrames: totalFrames
                )
                expectActualStrokeMatchesReportedEndpoints(
                    box,
                    startFrame: frames.start,
                    endFrame: frames.end,
                    canvasBounds: bounds,
                    totalFrames: totalFrames,
                    label: "\(width)pt \(frames.edge)"
                )
            }
        }
    }

    @Test func viewportBoxPaintedEndpointsRoundTripForLongFrameDomain() {
        let bounds = CGRect(x: 0, y: 0, width: 1_366, height: 28)
        let totalFrames = 2_000_000
        let startFrame = 987_654
        let endFrame = startFrame + 3
        let box = GlobalCanvasPresentationGeometry.viewportBox(
            startFrame: startFrame,
            endFrame: endFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )

        expectActualStrokeMatchesReportedEndpoints(
            box,
            startFrame: startFrame,
            endFrame: endFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames,
            label: "long frame domain"
        )
    }

    private func expectActualStrokeMatchesReportedEndpoints(
        _ box: GlobalCanvasPresentationGeometry.ViewportBox,
        startFrame: Int,
        endFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int,
        label: String
    ) {
        let baseWidth = box.baseMaxX - box.baseMinX
        let lineWidth = min(
            GlobalCanvasPresentationGeometry.viewportBoxLineWidth,
            baseWidth
        )
        let actualPaintedMinX = box.pathRect.minX - lineWidth / 2
        let actualPaintedMaxX = box.pathRect.maxX + lineWidth / 2
        let tolerance: CGFloat = 0.000_001

        #expect(
            abs(actualPaintedMinX - box.paintedMinX) < tolerance,
            "\(label) reported leading endpoint differs from the actual stroke"
        )
        #expect(
            abs(actualPaintedMaxX - box.paintedMaxX) < tolerance,
            "\(label) reported trailing endpoint differs from the actual stroke"
        )
        #expect(
            abs(box.paintedMinX - box.baseMinX) < tolerance,
            "\(label) leading endpoint moved from the published frame"
        )
        #expect(
            abs(box.paintedMaxX - box.baseMaxX) < tolerance,
            "\(label) trailing endpoint moved from the published frame"
        )
        #expect(
            GlobalCanvasPresentationGeometry.viewportBoxDeltaFrames(
                box: box,
                startFrame: startFrame,
                endFrame: endFrame,
                canvasBounds: canvasBounds,
                totalFrames: totalFrames
            ) == 0,
            "\(label) did not round-trip to the published frames"
        )
    }
}
