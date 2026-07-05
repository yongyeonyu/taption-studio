import SwiftUI

struct WaveformFallbackTimelineView: View {
    let totalFrames: Int
    let fps: Double
    let layout: TimelineViewportLayout?
    let message: String
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    init(
        totalFrames: Int,
        fps: Double,
        layout: TimelineViewportLayout? = nil,
        message: String = AppUIStrings.waveformFallbackMessage
    ) {
        self.totalFrames = totalFrames
        self.fps = fps
        self.layout = layout
        self.message = message
    }

    var body: some View {
        ZStack {
            Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, size in
                let rect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                    CGRect(origin: .zero, size: size),
                    displayScale: displayScale
                )
                drawFallbackGrid(in: rect, context: context)
            }

            Text(message)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.faintText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .allowsHitTesting(false)
        }
        .accessibilityLabel(message)
    }

    private func drawFallbackGrid(in rect: CGRect, context: GraphicsContext) {
        guard rect.width > 0, rect.height > 0 else { return }

        let midY = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
            rect.midY,
            lineWidth: 1,
            displayScale: displayScale
        )
        var baseline = Path()
        baseline.move(to: CGPoint(x: rect.minX, y: midY))
        baseline.addLine(to: CGPoint(x: rect.maxX, y: midY))
        context.stroke(
            baseline,
            with: .color(
                editorInterfaceSettings.whiteModeEnabled
                    ? editorInterfaceSettings.palette.accentWarning.opacity(0.30)
                    : editorInterfaceSettings.palette.accentPrimary.opacity(0.28)
            ),
            lineWidth: 1
        )

        drawFrameTicks(in: rect, context: context)
        drawSecondTicks(in: rect, context: context)
    }

    private func drawFrameTicks(in rect: CGRect, context: GraphicsContext) {
        let frames = max(1, totalFrames)
        let visibleRange = normalizedVisibleFrameRange(totalFrames: frames)
        let frameTicks = TimelineRulerTickPolicy.frameTickFrames(
            visibleFrameRange: visibleRange,
            totalFrames: frames,
            fps: fps,
            width: rect.width
        )
        var path = Path()
        for frame in frameTicks {
            let x = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                xPosition(
                    frame: frame,
                    rect: rect,
                    totalFrames: frames,
                    visibleRange: visibleRange
                ),
                lineWidth: 1,
                displayScale: displayScale
            )
            path.move(to: CGPoint(x: x, y: rect.maxY - 14))
            path.addLine(to: CGPoint(x: x, y: rect.maxY - 4))
        }
        context.stroke(
            path,
            with: .color(
                editorInterfaceSettings.whiteModeEnabled
                    ? editorInterfaceSettings.palette.accentPrimary.opacity(0.20)
                    : editorInterfaceSettings.palette.accentPrimary.opacity(0.18)
            ),
            lineWidth: 1
        )
    }

    private func drawSecondTicks(in rect: CGRect, context: GraphicsContext) {
        let frames = max(1, totalFrames)
        let visibleRange = normalizedVisibleFrameRange(totalFrames: frames)
        let secondMarks = TimelineRulerTickPolicy.secondMarks(
            visibleFrameRange: visibleRange,
            fps: fps,
            width: rect.width
        )
        var path = Path()
        for second in secondMarks {
            let frame = TimelineRulerTickPolicy.secondMarkFrame(
                second: second,
                fps: fps,
                totalFrames: frames
            )
            let x = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                xPosition(
                    frame: frame,
                    rect: rect,
                    totalFrames: frames,
                    visibleRange: visibleRange
                ),
                lineWidth: 1,
                displayScale: displayScale
            )
            path.move(to: CGPoint(x: x, y: rect.minY + 6))
            path.addLine(to: CGPoint(x: x, y: rect.maxY - 6))
        }
        context.stroke(path, with: .color(editorInterfaceSettings.palette.border.opacity(0.72)), lineWidth: 1)
    }

    private func normalizedVisibleFrameRange(totalFrames: Int) -> ClosedRange<Int> {
        let visibleFrameRange = layout?.visibleFrameRange(totalFrames: totalFrames) ?? (0...totalFrames)
        let lower = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: totalFrames)
        let upper = max(lower + 1, FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: totalFrames))
        return lower...upper
    }

    private func xPosition(
        frame: Int,
        rect: CGRect,
        totalFrames: Int,
        visibleRange: ClosedRange<Int>
    ) -> CGFloat {
        guard let layout else {
            let visibleFrames = max(1, visibleRange.upperBound - visibleRange.lowerBound)
            return rect.minX + rect.width * CGFloat(frame - visibleRange.lowerBound) / CGFloat(visibleFrames)
        }
        let rawX = layout.viewportX(frame: frame, totalFrames: totalFrames)
        if rawX.isFinite {
            return rect.minX + rawX
        }
        // Keep fallback ruler visible during unstable zoom/layout transitions.
        let visibleFrames = max(1, visibleRange.upperBound - visibleRange.lowerBound)
        let clampedFrame = min(visibleRange.upperBound, max(visibleRange.lowerBound, frame))
        let ratio = CGFloat(clampedFrame - visibleRange.lowerBound) / CGFloat(visibleFrames)
        return rect.minX + rect.width * ratio
    }
}
