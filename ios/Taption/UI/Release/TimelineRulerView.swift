import SwiftUI

struct TimelineRulerView: View {
    let videoState: VideoPresentationState
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var renderCache = TimelineRulerRenderDataCache()

    var body: some View {
        GeometryReader { proxy in
            let totalFrames = max(totalFrames, 1)
            let fps = videoState.normalizedFPS
            let width = max(proxy.size.width, 1)
            let renderData = renderCache.renderData(
                videoState: videoState,
                totalFrames: totalFrames,
                layout: layout,
                width: width,
                displayScale: displayScale
            )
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
                        frameTickPath.move(to: CGPoint(x: centerX, y: 33))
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
