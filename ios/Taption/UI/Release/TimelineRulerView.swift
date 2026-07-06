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
    // Owner-approved commercial-NLE UX candidate: user timeline markers.
    // Rendered as display-only pins on the ruler; navigation is via the
    // marker jump controls (tap-to-jump deferred to avoid contending with
    // the ruler scrub gesture).
    var markers: [TimelineMarker] = []
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var renderCache = TimelineRulerRenderDataCache()

    /// x within this ruler sub-view for a marker frame, honouring both the
    /// retained content-space window and the viewport-pinned fallback.
    private func markerX(frame: Int) -> CGFloat {
        let contentX = layout.contentX(frame: frame, totalFrames: max(totalFrames, 1))
        if let retainedWindow {
            return contentX - retainedWindow.startX
        }
        return contentX + layout.contentOffsetX
    }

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

                ForEach(markers) { marker in
                    TimelineMarkerPin(color: Color(hex: marker.colorHex) ?? .orange)
                        .position(x: markerX(frame: marker.frame), y: 30)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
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

/// Owner-approved commercial-NLE UX candidate: a downward-pointing marker pin
/// drawn at the top of the timeline ruler.
private struct TimelineMarkerPin: View {
    let color: Color

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 0))
            path.addLine(to: CGPoint(x: 9, y: 0))
            path.addLine(to: CGPoint(x: 4.5, y: 8))
            path.closeSubpath()
        }
        .fill(color)
        .frame(width: 9, height: 8)
        .shadow(color: .black.opacity(0.4), radius: 0.5, x: 0, y: 0.5)
    }
}

private extension Color {
    /// Parses `#RRGGBB` / `#RRGGBBAA` (or without the leading `#`). Returns
    /// nil for malformed input so callers can fall back to a default.
    init?(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        guard cleaned.count == 6 || cleaned.count == 8,
              let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        let hasAlpha = cleaned.count == 8
        let r = Double((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = Double((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = Double((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? Double(value & 0xFF) / 255 : 1
        self = Color(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}
