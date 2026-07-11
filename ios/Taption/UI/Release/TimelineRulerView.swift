import Foundation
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
    var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @StateObject private var renderCache = TimelineRulerRenderDataCache()
    @State private var activeCutBoundaryDrag: TimelineRulerCutBoundaryDragState?

    private static let cutBoundaryHitRadius: CGFloat = 22
    private static let longPressDuration: TimeInterval = 0.45
    private static let longPressMovementTolerance: CGFloat = 8

    /// x within this ruler sub-view for a marker frame, honouring both the
    /// retained content-space window and the viewport-pinned fallback.
    private func markerX(frame: Int) -> CGFloat {
        let contentX = layout.contentX(frame: frame, totalFrames: max(totalFrames, 1))
        if let retainedWindow {
            return contentX - retainedWindow.startX
        }
        return contentX + layout.contentOffsetX
    }

    private func cutBoundaryHandles() -> [TimelineRulerCutBoundaryHandle] {
        let resolvedTotalFrames = max(totalFrames, cutBoundaries.totalFrames, 1)
        return cutBoundaries.candidates.map { candidate in
            let frame = FrameClockSync.clampedFrame(candidate.frame, totalFrames: resolvedTotalFrames)
            return TimelineRulerCutBoundaryHandle(
                frame: frame,
                x: markerX(frame: frame),
                kind: candidate.kind
            )
        }
    }

    private func cutBoundaryFrameConversionOffsetX() -> CGFloat {
        if let retainedWindow {
            return -retainedWindow.startX
        }
        return layout.contentOffsetX
    }

    private func cutBoundaryFrame(forRulerX x: CGFloat) -> Int {
        let resolvedTotalFrames = max(totalFrames, cutBoundaries.totalFrames, 1)
        let fps = videoState.normalizedFPS
        let pointsPerSecond = Double(max(layout.contentWidth, 1)) * fps / Double(resolvedTotalFrames)
        return TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: x,
            contentOffsetX: cutBoundaryFrameConversionOffsetX(),
            pointsPerSecond: pointsPerSecond,
            fps: fps,
            totalFrames: resolvedTotalFrames
        )
    }

    private func displayedCutBoundaryHandle(_ handle: TimelineRulerCutBoundaryHandle) -> TimelineRulerCutBoundaryHandle {
        guard let activeDrag = activeCutBoundaryDrag,
              let activeHandle = activeDrag.handle,
              activeHandle == handle else {
            return handle
        }
        return TimelineRulerCutBoundaryHandle(
            frame: activeDrag.previewFrame,
            x: markerX(frame: activeDrag.previewFrame),
            kind: handle.kind
        )
    }

    private func isActiveCutBoundaryHandle(_ handle: TimelineRulerCutBoundaryHandle) -> Bool {
        guard let activeHandle = activeCutBoundaryDrag?.handle else { return false }
        return activeHandle == handle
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

                if cutBoundaryEditingEnabled {
                    // Cut-boundary handles are only rendered / hit-tested while
                    // editing is enabled. Deriving them lazily here keeps the
                    // per-eval map+clamp+markerX work off the common (editing-off)
                    // scroll/zoom path without changing any rendered output.
                    let cutBoundaryHandles = cutBoundaryHandles()
                    ForEach(Array(cutBoundaryHandles.enumerated()), id: \.offset) { index, handle in
                        let displayedHandle = displayedCutBoundaryHandle(handle)
                        TimelineRulerCutBoundaryPin(
                            kind: displayedHandle.kind,
                            isActive: isActiveCutBoundaryHandle(handle)
                        )
                        .position(x: displayedHandle.x, y: 33)
                        .allowsHitTesting(false)
                        .modifier(
                            TimelineRulerCutBoundaryPinAccessibility(
                                index: index,
                                frame: displayedHandle.frame,
                                kind: displayedHandle.kind
                            )
                        )
                    }

                    Rectangle()
                        .fill(Color.clear)
                        .contentShape(Rectangle())
                        .highPriorityGesture(cutBoundaryEditingGesture(handles: cutBoundaryHandles))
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

    private func cutBoundaryEditingGesture(handles: [TimelineRulerCutBoundaryHandle]) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard cutBoundaryEditingEnabled else { return }
                if activeCutBoundaryDrag == nil {
                    let nearest = TimelineRulerCutBoundaryHandlePolicy.nearestHandle(
                        toX: value.startLocation.x,
                        in: handles,
                        radius: Self.cutBoundaryHitRadius
                    )
                    activeCutBoundaryDrag = TimelineRulerCutBoundaryDragState(
                        handle: nearest,
                        startLocation: value.startLocation,
                        previewFrame: nearest?.frame ?? cutBoundaryFrame(forRulerX: value.startLocation.x),
                        startedUptime: ProcessInfo.processInfo.systemUptime
                    )
                }
                guard var drag = activeCutBoundaryDrag else { return }
                drag.latestLocation = value.location
                if drag.handle != nil {
                    drag.previewFrame = cutBoundaryFrame(forRulerX: value.location.x)
                }
                activeCutBoundaryDrag = drag
            }
            .onEnded { value in
                guard cutBoundaryEditingEnabled,
                      let drag = activeCutBoundaryDrag else {
                    activeCutBoundaryDrag = nil
                    return
                }
                defer { activeCutBoundaryDrag = nil }
                let elapsed = ProcessInfo.processInfo.systemUptime - drag.startedUptime
                let movement = hypot(
                    value.location.x - drag.startLocation.x,
                    value.location.y - drag.startLocation.y
                )
                let isStationaryLongPress =
                    elapsed >= Self.longPressDuration
                    && movement <= Self.longPressMovementTolerance
                if let handle = drag.handle {
                    if isStationaryLongPress {
                        onCutBoundaryDelete(handle.frame)
                    } else {
                        let targetFrame = cutBoundaryFrame(forRulerX: value.location.x)
                        guard targetFrame != handle.frame else { return }
                        onCutBoundaryDragEnded(handle.frame, targetFrame)
                    }
                } else if isStationaryLongPress {
                    onCutBoundaryAdd(cutBoundaryFrame(forRulerX: value.location.x))
                }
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

/// Internal/test-only kill switch (default OFF) that surfaces the otherwise
/// `accessibilityHidden` ruler cut-boundary pins to the XCUITest a11y tree so a
/// real-touch test can locate a pin by identifier and read its anchored frame.
/// Mirrors the `getenv`-gated idiom of `TimelineRulerCutBoundaryEditingPolicy`;
/// it is never set in release, so production accessibility/visuals/behavior are
/// unchanged. Only used by `CutBoundaryDragUITests`
/// (env `AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y=1`).
nonisolated enum TimelineRulerCutBoundaryPinAccessibilityPolicy {
    nonisolated static let isExposed: Bool = {
        guard let rawValue = getenv("AISS_EXPOSE_CUT_BOUNDARY_PIN_A11Y") else {
            return false
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }()
}

/// Applies the default `accessibilityHidden(true)` to a ruler cut-boundary pin,
/// EXCEPT when the internal exposure flag is set — in which case the pin becomes
/// a queryable a11y element carrying `handle.cut_boundary_pin.<index>` and a
/// `frame <n> kind <exact|detected>` value. Hit-testing is unaffected (the pin
/// already has `allowsHitTesting(false)`; the drag gesture stays on the overlay).
private struct TimelineRulerCutBoundaryPinAccessibility: ViewModifier {
    let index: Int
    let frame: Int
    let kind: TimelineCutBoundaryCandidate.Kind

    func body(content: Content) -> some View {
        if TimelineRulerCutBoundaryPinAccessibilityPolicy.isExposed {
            content
                .accessibilityElement()
                .accessibilityIdentifier("handle.cut_boundary_pin.\(index)")
                .accessibilityValue("frame \(frame) kind \(kind.rawValue)")
        } else {
            content.accessibilityHidden(true)
        }
    }
}

private struct TimelineRulerCutBoundaryDragState {
    let handle: TimelineRulerCutBoundaryHandle?
    let startLocation: CGPoint
    var latestLocation: CGPoint
    var previewFrame: Int
    let startedUptime: TimeInterval

    init(
        handle: TimelineRulerCutBoundaryHandle?,
        startLocation: CGPoint,
        previewFrame: Int,
        startedUptime: TimeInterval
    ) {
        self.handle = handle
        self.startLocation = startLocation
        self.latestLocation = startLocation
        self.previewFrame = previewFrame
        self.startedUptime = startedUptime
    }
}

private struct TimelineRulerCutBoundaryPin: View {
    let kind: TimelineCutBoundaryCandidate.Kind
    let isActive: Bool

    var body: some View {
        VStack(spacing: 0) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: 10, y: 0))
                path.addLine(to: CGPoint(x: 5, y: 7))
                path.closeSubpath()
            }
            .fill(fillColor)
            .frame(width: 10, height: 7)

            Rectangle()
                .fill(fillColor)
                .frame(width: isActive ? 2 : 1, height: 10)
        }
        .shadow(color: .black.opacity(0.55), radius: 0.75, x: 0, y: 0.5)
        .opacity(kind == .exact ? 0.95 : 0.78)
    }

    private var fillColor: Color {
        switch kind {
        case .exact:
            return isActive ? Color.yellow : Color.white
        case .detected:
            return isActive ? Color.cyan : Color.blue.opacity(0.86)
        }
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
