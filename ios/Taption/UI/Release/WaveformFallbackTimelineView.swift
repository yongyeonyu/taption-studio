import SwiftUI

/// Where the waveform status label ("Loading waveform… NN%", "No audio
/// waveform…") is rendered relative to the retained timeline page.
///
/// IMPORTANT!! The fallback grid is time-domain timeline content: its ticks
/// MUST scale with a pinch. The status label is chrome. Owner contract 11
/// requires glyph, stroke and hit-target sizes to stay fixed in screen space
/// during zoom, and the retained page carries a live CALayer `scaleX` plus a
/// live translation during pinch/drag, so a label drawn inside that page is
/// stretched horizontally while the gesture runs and snaps back on the commit
/// re-layout. That is exactly the "글자가 늘었다 줄었다" the owner reported on
/// build 657. `.screenSpaceForeground` moves only the glyphs into the canvas's
/// direct foreground slot — the same slot the clip trim ghost already uses —
/// which never receives the retained transform.
nonisolated enum WaveformTimelineStatusMessagePlacement: Equatable, Sendable {
    /// Legacy/simple hosts with no retained pinch surface: the label is drawn
    /// inside this view.
    case inlineTimelineContent
    /// The retained timeline page: this view draws the grid only and the host
    /// renders the label in its unscaled direct foreground.
    case screenSpaceForeground

    /// True when the label inherits the retained page's pinch scale and live
    /// translation, i.e. when it is NOT fixed in screen space.
    var inheritsRetainedPinchTransform: Bool {
        self == .inlineTimelineContent
    }

    var rendersInlineMessage: Bool {
        self == .inlineTimelineContent
    }
}

/// Owner (2026-07-29): "처음에 파형 불러올 때 클립세그먼트에 눈금은 왜 뜨는 거냐?
/// 없어도 될 것 같은데."
///
/// The grid is drawn in the SAME vertical band as the clip strip — `nleClipOverlay`
/// is offset to `waveformTopY` with `height: waveformHeight`, i.e. exactly the band
/// `waveformLayer` fills — so its full-height second ticks run straight through the
/// clip segments. That is what the owner saw.
///
/// While the waveform is LOADING the grid buys nothing the lane does not already
/// have. `TimelineRulerView` sits directly above it and draws the same second and
/// frame ticks plus their time labels for the same frames, and it renders for the
/// whole load (it is gated on `videoState.duration`, not on the waveform). Dropping
/// the grid therefore leaves no blank band: the clip segments keep rendering at
/// zIndex 20, the ruler keeps the time reference, and "Loading waveform… NN%" keeps
/// its screen-space foreground slot.
///
/// It is deliberately NOT dropped for the permanent no-audio fallback
/// (`usesFallbackTimeline`): there no waveform is ever coming, and the grid is the
/// only time-domain content this lane will carry for the rest of the session.
nonisolated enum WaveformFallbackTimelineGridPolicy {
    static func drawsGrid(isLoading: Bool, usesFallbackTimeline: Bool) -> Bool {
        // Loading wins over the fallback flag: a load in flight is transient and
        // the ruler above already covers it.
        guard !isLoading else { return false }
        return usesFallbackTimeline
    }
}

struct WaveformFallbackTimelineView: View {
    let totalFrames: Int
    let fps: Double
    let layout: TimelineViewportLayout?
    let message: String
    let messagePlacement: WaveformTimelineStatusMessagePlacement
    /// When false the surface keeps its accessibility element and its inline
    /// message slot but draws no ruler debris over the clip segments.
    let drawsGrid: Bool
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale

    init(
        totalFrames: Int,
        fps: Double,
        layout: TimelineViewportLayout? = nil,
        message: String = AppUIStrings.waveformFallbackMessage,
        messagePlacement: WaveformTimelineStatusMessagePlacement = .inlineTimelineContent,
        drawsGrid: Bool = true
    ) {
        self.totalFrames = totalFrames
        self.fps = fps
        self.layout = layout
        self.message = message
        self.messagePlacement = messagePlacement
        self.drawsGrid = drawsGrid
    }

    var body: some View {
        ZStack {
            if drawsGrid {
                Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncWaveformCanvas) { context, size in
                    let rect = TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect(
                        CGRect(origin: .zero, size: size),
                        displayScale: displayScale
                    )
                    drawFallbackGrid(in: rect, context: context)
                }
            } else {
                Color.clear
            }

            if messagePlacement.rendersInlineMessage {
                Text(message)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.faintText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .allowsHitTesting(false)
            }
        }
        // The host still attaches `accessibilityValue(loadState...)` here, so
        // this surface must remain one accessibility element even when the
        // visible glyphs moved to the foreground.
        .accessibilityElement(children: .ignore)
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
