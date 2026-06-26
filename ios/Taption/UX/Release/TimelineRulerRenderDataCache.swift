import Combine
import CoreGraphics
import Foundation

nonisolated struct TimelineRulerSecondMarkRenderData: Identifiable, Equatable, Sendable {
    let second: Int
    let frame: Int
    let x: CGFloat
    let showsLabel: Bool

    var id: Int { second }
}

nonisolated struct TimelineRulerRenderData: Equatable, Sendable {
    let frameTickPixelPositions: [CGFloat]
    let secondTickPixelPositions: [CGFloat]
    let secondMarks: [TimelineRulerSecondMarkRenderData]
    let resolvedSecondLabels: Set<Int>
}

nonisolated struct TimelineRulerRenderSignature: Equatable, Sendable {
    let visibleLowerFrame: Int
    let visibleUpperFrame: Int
    let totalFrames: Int
    let fpsMilliframe: Int64
    let viewportWidthPixels: Int
    let contentWidthPixels: Int
    let contentOffsetPixels: Int
    let displayScaleMilli: Int

    init(
        visibleFrameRange: ClosedRange<Int>,
        totalFrames: Int,
        fps: Double,
        width: CGFloat,
        layout: TimelineViewportLayout,
        displayScale: CGFloat
    ) {
        let scale = max(displayScale, 1)
        visibleLowerFrame = visibleFrameRange.lowerBound
        visibleUpperFrame = visibleFrameRange.upperBound
        self.totalFrames = max(1, totalFrames)
        fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
        viewportWidthPixels = Self.pixelSignature(width, scale: scale)
        contentWidthPixels = Self.pixelSignature(layout.contentWidth, scale: scale)
        contentOffsetPixels = Self.pixelSignature(layout.contentOffsetX, scale: scale)
        displayScaleMilli = Int((scale * 1_000).rounded())
    }

    private static func pixelSignature(_ value: CGFloat, scale: CGFloat) -> Int {
        guard value.isFinite else { return 0 }
        return Int((value * scale).rounded())
    }
}

@MainActor
final class TimelineRulerRenderDataCache: ObservableObject {
    private var lastSignature: TimelineRulerRenderSignature?
    private var lastRenderData = TimelineRulerRenderData(
        frameTickPixelPositions: [],
        secondTickPixelPositions: [],
        secondMarks: [],
        resolvedSecondLabels: []
    )
    private(set) var rebuildCount = 0

    func renderData(
        videoState: VideoPresentationState,
        totalFrames: Int,
        layout: TimelineViewportLayout,
        width: CGFloat,
        displayScale: CGFloat
    ) -> TimelineRulerRenderData {
        let resolvedTotalFrames = max(totalFrames, 1)
        let fps = videoState.normalizedFPS
        let visibleFrameRange = layout.visibleFrameRange(totalFrames: resolvedTotalFrames)
        let startFrame = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: resolvedTotalFrames)
        let endFrame = max(
            startFrame + 1,
            FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: resolvedTotalFrames)
        )
        let rulerRange = startFrame...endFrame
        let signature = TimelineRulerRenderSignature(
            visibleFrameRange: rulerRange,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            width: width,
            layout: layout,
            displayScale: displayScale
        )
        if signature == lastSignature {
            return lastRenderData
        }

        let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: rulerRange,
            totalFrames: resolvedTotalFrames,
            fps: fps,
            width: width
        )
        let secondMarks = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: width
        )
        let labelSecondStep = TimelineRulerTickPolicy.labelSecondStep(
            visibleFrameRange: rulerRange,
            fps: fps,
            width: width
        )
        let firstVisibleSecond = secondMarks.first ?? 0
        let lastVisibleSecond = secondMarks.last ?? firstVisibleSecond
        let frameTickPixelPositions = Self.uniquePixelPositions(
            for: frameTickFrames,
            totalFrames: resolvedTotalFrames,
            visibleStartFrame: startFrame,
            visibleEndFrame: endFrame,
            width: width,
            layout: layout
        )
        let secondMarkRenderData: [TimelineRulerSecondMarkRenderData] = secondMarks.map { second in
            let frame = TimelineRulerTickPolicy.secondMarkFrame(
                second: second,
                fps: fps,
                totalFrames: resolvedTotalFrames
            )
            let x = Self.clampedViewportX(
                frame: frame,
                totalFrames: resolvedTotalFrames,
                visibleStartFrame: startFrame,
                visibleEndFrame: endFrame,
                width: width,
                layout: layout
            )
            return TimelineRulerSecondMarkRenderData(
                second: second,
                frame: frame,
                x: x,
                showsLabel: TimelineRulerTickPolicy.shouldShowSecondLabel(
                    second: second,
                    firstVisibleSecond: firstVisibleSecond,
                    lastVisibleSecond: lastVisibleSecond,
                    labelStep: labelSecondStep
                )
            )
        }
        let labelCandidates = secondMarkRenderData
            .filter(\.showsLabel)
            .map { TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x) }
        let resolvedSecondLabels = TimelineRulerTickPolicy.resolvedSecondLabels(
            candidates: labelCandidates
        )
        let secondTickPixelPositions = Self.uniquePixelPositions(
            forXValues: secondMarkRenderData.map(\.x),
            width: width
        )
        let data = TimelineRulerRenderData(
            frameTickPixelPositions: frameTickPixelPositions.isEmpty ? [0, width] : frameTickPixelPositions,
            secondTickPixelPositions: secondTickPixelPositions.isEmpty ? [0, width] : secondTickPixelPositions,
            secondMarks: secondMarkRenderData,
            resolvedSecondLabels: resolvedSecondLabels
        )
        lastSignature = signature
        lastRenderData = data
        rebuildCount += 1
        return data
    }

    private static func uniquePixelPositions(
        for frames: [Int],
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(frames.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for frame in frames {
            let x = resolvedViewportX(
                frame: frame,
                totalFrames: totalFrames,
                visibleStartFrame: visibleStartFrame,
                visibleEndFrame: visibleEndFrame,
                width: width,
                layout: layout
            )
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private static func uniquePixelPositions(
        forXValues xValues: [CGFloat],
        width: CGFloat
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(xValues.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for x in xValues {
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private static func clampedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        let x = resolvedViewportX(
            frame: frame,
            totalFrames: totalFrames,
            visibleStartFrame: visibleStartFrame,
            visibleEndFrame: visibleEndFrame,
            width: width,
            layout: layout
        )
        guard x.isFinite else { return width / 2 }
        return min(width - 1, max(1, x))
    }

    private static func resolvedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat,
        layout: TimelineViewportLayout
    ) -> CGFloat {
        let rawX = layout.viewportX(frame: frame, totalFrames: totalFrames)
        if rawX.isFinite {
            return rawX
        }
        let clampedFrame = min(visibleEndFrame, max(visibleStartFrame, frame))
        let visibleSpan = max(1, visibleEndFrame - visibleStartFrame)
        let ratio = CGFloat(clampedFrame - visibleStartFrame) / CGFloat(visibleSpan)
        return width * ratio
    }
}
