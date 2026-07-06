import SwiftUI

/// Slice-4 retained ruler window: content-space position/width and frame
/// range for `TimelineRulerView` to render, decoupled from the live scroll
/// offset. `nil` from the caller falls back to legacy viewport-pinned
/// rendering.
struct TimelineRulerRetainedWindow: Equatable {
    let startX: CGFloat
    let width: CGFloat
    let frameRange: ClosedRange<Int>
}

struct TimelineRulerView: View {
    let videoState: VideoPresentationState
    let totalFrames: Int
    let layout: TimelineViewportLayout
    var retainedWindow: TimelineRulerRetainedWindow?
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var renderCache = TimelineRulerRenderDataCache()

    var body: some View {
        GeometryReader { proxy in
            let totalFrames = max(totalFrames, 1)
            let fps = videoState.normalizedFPS
            let width = max(proxy.size.width, 1)
            let renderData: TimelineRulerRenderData = {
                if let retainedWindow {
                    return renderCache.retainedRenderData(
                        videoState: videoState,
                        totalFrames: totalFrames,
                        layout: layout,
                        windowStartX: retainedWindow.startX,
                        windowWidth: max(retainedWindow.width, 1),
                        windowFrameRange: retainedWindow.frameRange,
                        displayScale: displayScale
                    )
                }
                return renderCache.renderData(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    layout: layout,
                    width: width,
                    displayScale: displayScale
                )
            }()
            ZStack(alignment: .topLeading) {
                Rectangle().fill(editorInterfaceSettings.palette.panelBackground)
                Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncTimelineRulerCanvas) { context, size in
                    var frameTickPath = Path()
                    for x in renderData.frameTickPixelPositions {
                        let centerX = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                            x,
                            lineWidth: 1,
                            displayScale: displayScale
                        )
                        frameTickPath.move(to: CGPoint(x: centerX, y: 36))
                        frameTickPath.addLine(to: CGPoint(x: centerX, y: 43))
                    }
                    context.stroke(
                        frameTickPath,
                        with: .color(editorInterfaceSettings.palette.mutedText.opacity(0.76)),
                        lineWidth: 1
                    )

                    var secondTickPath = Path()
                    for x in renderData.secondTickPixelPositions {
                        let centerX = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                            x,
                            lineWidth: 1,
                            displayScale: displayScale
                        )
                        secondTickPath.move(to: CGPoint(x: centerX, y: 26))
                        secondTickPath.addLine(to: CGPoint(x: centerX, y: 43.5))
                    }
                    context.stroke(
                        secondTickPath,
                        with: .color(editorInterfaceSettings.palette.primaryText.opacity(0.92)),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)

                ForEach(renderData.secondMarks) { mark in
                    if renderData.resolvedSecondLabels.contains(mark.second) {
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
}
