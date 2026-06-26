import SwiftUI
import Combine

struct TimelineRulerView: View {
    private struct SecondMarkRenderData: Identifiable {
        let second: Int
        let frame: Int
        let x: CGFloat
        let showsLabel: Bool

        var id: Int { second }
    }

    let videoState: VideoPresentationState
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { proxy in
            let totalFrames = max(totalFrames, 1)
            let fps = videoState.normalizedFPS
            let width = max(proxy.size.width, 1)
            let visibleFrameRange = layout.visibleFrameRange(totalFrames: totalFrames)
            let startFrame = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: totalFrames)
            let endFrame = max(startFrame + 1, FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: totalFrames))
            let rulerRange = startFrame...endFrame
            let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
                visibleFrameRange: rulerRange,
                totalFrames: totalFrames,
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
            let frameTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    for: frameTickFrames,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            let secondMarkRenderData: [SecondMarkRenderData] = secondMarks.map { second in
                let frame = TimelineRulerTickPolicy.secondMarkFrame(
                    second: second,
                    fps: fps,
                    totalFrames: totalFrames
                )
                let x = clampedViewportX(
                    frame: frame,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return SecondMarkRenderData(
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
            let secondTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    forXValues: secondMarkRenderData.map(\.x),
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            ZStack(alignment: .topLeading) {
                Rectangle().fill(editorInterfaceSettings.palette.panelBackground)
                Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncTimelineRulerCanvas) { context, size in
                    var frameTickPath = Path()
                    for x in frameTickPixelPositions {
                        let centerX = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                            x,
                            lineWidth: 1,
                            displayScale: displayScale
                        )
                        frameTickPath.move(to: CGPoint(x: centerX, y: 33))
                        frameTickPath.addLine(to: CGPoint(x: centerX, y: 43))
                    }
                    context.stroke(
                        frameTickPath,
                        with: .color(editorInterfaceSettings.palette.mutedText.opacity(0.76)),
                        lineWidth: 1
                    )

                    var secondTickPath = Path()
                    for x in secondTickPixelPositions {
                        let centerX = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                            x,
                            lineWidth: 1,
                            displayScale: displayScale
                        )
                        secondTickPath.move(to: CGPoint(x: centerX, y: 18.5))
                        secondTickPath.addLine(to: CGPoint(x: centerX, y: 43.5))
                    }
                    context.stroke(
                        secondTickPath,
                        with: .color(editorInterfaceSettings.palette.primaryText.opacity(0.92)),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)

                ForEach(secondMarkRenderData) { mark in
                    if resolvedSecondLabels.contains(mark.second) {
                        Text(FrameClockSync.clockText(frame: mark.frame, fps: fps))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.94))
                            .fixedSize()
                            .position(x: max(22, min(width - 22, mark.x)), y: 12)
                    }
                }
            }
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(editorInterfaceSettings.palette.divider.opacity(0.72))
                    .frame(height: 1)
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
        }
    }

    private func uniquePixelPositions(
        for frames: [Int],
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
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
                width: width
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

    private func uniquePixelPositions(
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

    private func clampedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> CGFloat {
        let x = resolvedViewportX(
            frame: frame,
            totalFrames: totalFrames,
            visibleStartFrame: visibleStartFrame,
            visibleEndFrame: visibleEndFrame,
            width: width
        )
        guard x.isFinite else { return width / 2 }
        return min(width - 1, max(1, x))
    }

    private func resolvedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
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
