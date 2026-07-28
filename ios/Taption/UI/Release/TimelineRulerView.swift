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
    // User markers are independent from analysis cut boundaries. A ruler tap
    // creates one, a marker tap opens its memo, and a marker hold deletes it.
    var markers: [TimelineMarker] = []
    var onMarkerAdd: (_ frame: Int) -> TimelineMarker? = { _ in nil }
    var onMarkerTap: (_ marker: TimelineMarker) -> Void = { _ in }
    var onMarkerDelete: (_ marker: TimelineMarker) -> Void = { _ in }
    var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.appUILocalization) private var appUILocalization
    @StateObject private var renderCache = TimelineRulerRenderDataCache()
    @State private var activeCutBoundaryDrag: TimelineRulerCutBoundaryDragState?
    @State private var activeMarkerGesture: TimelineRulerMarkerGestureState?

    private static let longPressDuration: TimeInterval = 0.45
    private static let longPressMovementTolerance: CGFloat = 8
    private static let markerHitRadius: CGFloat = 22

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
        let timelineDuration = FrameTimeQuantizer.time(
            for: resolvedTotalFrames,
            fps: fps
        )
        let pointsPerSecond = Double(max(layout.contentWidth, 1)) / max(timelineDuration, 0.000_001)
        return TimelineRulerCutBoundaryHandlePolicy.frame(
            forDragX: x,
            contentOffsetX: cutBoundaryFrameConversionOffsetX(),
            pointsPerSecond: pointsPerSecond,
            fps: fps,
            totalFrames: resolvedTotalFrames
        )
    }

    private func nearestMarker(toRulerX x: CGFloat) -> TimelineMarker? {
        markers.min { lhs, rhs in
            abs(markerX(frame: lhs.frame) - x) < abs(markerX(frame: rhs.frame) - x)
        }.flatMap { marker in
            abs(markerX(frame: marker.frame) - x) <= Self.markerHitRadius ? marker : nil
        }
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
                Group {
                    Rectangle().fill(editorInterfaceSettings.palette.panelBackground)
                    Canvas(rendersAsynchronously: TimelineRenderPerformanceTuning.usesAsyncTimelineRulerCanvas) { context, size in
                        // B1: fine subdivision ticks render as small round dots
                        // (r≈1pt) rather than line segments. The major/second ticks
                        // below stay as lines. Accumulate every dot into one path and
                        // fill once so the per-frame Canvas cost is a single draw.
                        let frameDotRadius: CGFloat = 1
                        let frameDotCenterY: CGFloat = 40
                        var frameDotPath = Path()
                        for x in renderData.frameTickPixelPositions {
                            let centerX = TimelineCanvasPixelAlignmentPolicy.pixelAlignedStrokeCenter(
                                x,
                                lineWidth: frameDotRadius * 2,
                                displayScale: displayScale
                            )
                            frameDotPath.addEllipse(
                                in: CGRect(
                                    x: centerX - frameDotRadius,
                                    y: frameDotCenterY - frameDotRadius,
                                    width: frameDotRadius * 2,
                                    height: frameDotRadius * 2
                                )
                            )
                        }
                        context.fill(
                            frameDotPath,
                            with: .color(editorInterfaceSettings.palette.mutedText.opacity(0.76))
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
                .timelineResidentStaticDrawingGroupIfNeeded(
                    retainedWindow != nil
                        && TimelineRenderPerformanceTuning.usesTimelineRulerDrawingGroup
                )
                .allowsHitTesting(false)

                ForEach(markers) { marker in
                    TimelineMarkerPin()
                        .position(x: markerX(frame: marker.frame), y: 30)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .simultaneousGesture(markerInteractionGesture())
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        appUILocalization.text("Timeline ruler markers")
                    )
                    .accessibilityHint(
                        appUILocalization.text(
                            "Tap to add a marker. Tap a marker to edit its memo. Hold a marker to delete it."
                        )
                    )
                    .accessibilityIdentifier("gesture.timeline_markers")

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
                        .highPriorityGesture(
                            cutBoundaryEditingGesture(
                                handles: cutBoundaryHandles,
                                rulerWidth: width
                            )
                        )
                        .modifier(
                            TimelineRulerCutBoundaryGestureAccessibility(
                                handles: cutBoundaryHandles
                            )
                        )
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

    private func markerInteractionGesture() -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard activeMarkerGesture == nil else { return }
                activeMarkerGesture = TimelineRulerMarkerGestureState(
                    marker: nearestMarker(toRulerX: value.startLocation.x),
                    startLocation: value.startLocation,
                    startedUptime: ProcessInfo.processInfo.systemUptime
                )
            }
            .onEnded { value in
                guard let gesture = activeMarkerGesture else { return }
                activeMarkerGesture = nil
                let movement = hypot(
                    value.location.x - gesture.startLocation.x,
                    value.location.y - gesture.startLocation.y
                )
                guard movement <= Self.longPressMovementTolerance else { return }
                let elapsed = ProcessInfo.processInfo.systemUptime - gesture.startedUptime
                if elapsed >= Self.longPressDuration {
                    if let marker = gesture.marker {
                        onMarkerDelete(marker)
                    }
                    return
                }
                if let marker = gesture.marker {
                    AutomationLogger.shared.log(
                        "timeline_marker_ruler_tapped",
                        fields: [
                            "marker_id": .string(marker.id),
                            "frame": .int(marker.frame),
                            "marker_count": .int(markers.count),
                            "retained_window_active": .bool(retainedWindow != nil)
                        ]
                    )
                    onMarkerTap(marker)
                    return
                }
                let frame = cutBoundaryFrame(forRulerX: value.location.x)
                if let marker = onMarkerAdd(frame) {
                    onMarkerTap(marker)
                }
            }
    }

    private func cutBoundaryEditingGesture(
        handles: [TimelineRulerCutBoundaryHandle],
        rulerWidth: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard cutBoundaryEditingEnabled else { return }
                if activeCutBoundaryDrag == nil {
                    let nearest = TimelineRulerCutBoundaryHandlePolicy.nearestHandle(
                        toX: value.startLocation.x,
                        in: handles,
                        radius: TimelineRulerCutBoundaryHandlePolicy.defaultHitRadius
                    )
                    activeCutBoundaryDrag = TimelineRulerCutBoundaryDragState(
                        handle: nearest,
                        startLocation: value.startLocation,
                        previewFrame: nearest?.frame ?? cutBoundaryFrame(forRulerX: value.startLocation.x),
                        startedUptime: ProcessInfo.processInfo.systemUptime
                    )
                    AutomationLogger.shared.log(
                        "cut_boundary_ruler_drag_probe",
                        fields: [
                            "phase": .string("began"),
                            "start_x": .double(Double(value.startLocation.x)),
                            "start_y": .double(Double(value.startLocation.y)),
                            "ruler_width": .double(Double(rulerWidth)),
                            "hit_target": .bool(nearest != nil),
                            "nearest_frame": .int(nearest?.frame ?? -1),
                            "nearest_x": .double(Double(nearest?.x ?? -1)),
                            "hit_radius": .double(Double(TimelineRulerCutBoundaryHandlePolicy.defaultHitRadius)),
                            "conversion_offset_x": .double(Double(cutBoundaryFrameConversionOffsetX())),
                            "retained_window_active": .bool(retainedWindow != nil)
                        ]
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
                let targetFrame = cutBoundaryFrame(forRulerX: value.location.x)
                AutomationLogger.shared.log(
                    "cut_boundary_ruler_drag_probe",
                    fields: [
                        "phase": .string("ended"),
                        "start_x": .double(Double(drag.startLocation.x)),
                        "end_x": .double(Double(value.location.x)),
                        "drag_delta_x": .double(Double(value.location.x - drag.startLocation.x)),
                        "movement": .double(Double(movement)),
                        "elapsed_ms": .double(elapsed * 1_000),
                        "ruler_width": .double(Double(rulerWidth)),
                        "hit_target": .bool(drag.handle != nil),
                        "from_frame": .int(drag.handle?.frame ?? -1),
                        "preview_frame": .int(drag.previewFrame),
                        "target_frame": .int(targetFrame),
                        "stationary_long_press": .bool(isStationaryLongPress),
                        "conversion_offset_x": .double(Double(cutBoundaryFrameConversionOffsetX())),
                        "retained_window_active": .bool(retainedWindow != nil)
                    ]
                )
                if let handle = drag.handle {
                    if isStationaryLongPress {
                        onCutBoundaryDelete(handle.frame)
                    } else {
                        guard targetFrame != handle.frame else { return }
                        onCutBoundaryDragEnded(handle.frame, targetFrame)
                    }
                } else if isStationaryLongPress {
                    onCutBoundaryAdd(cutBoundaryFrame(forRulerX: value.location.x))
                }
            }
    }
}

/// Owner-approved commercial-NLE UX candidate: a checkered-flag marker pin
/// drawn at the top of the timeline ruler. Owner P6 unifies every marker
/// surface on the `flag.checkered` glyph; P1 keeps the tint red.
private struct TimelineMarkerPin: View {
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let quality = AdaptiveResourceGovernor.shared.currentBudget.editorPresentationQuality
        Image(systemName: TimelineMarker.iconSystemName)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
            .frame(width: 12, height: 12)
            .shadow(
                color: quality.decorativeOverlayEffectsEnabled
                    ? .black.opacity(0.4 * quality.shadowOpacityMultiplier)
                    : .clear,
                radius: quality.decorativeOverlayEffectsEnabled ? 0.5 : 0,
                x: 0,
                y: quality.decorativeOverlayEffectsEnabled ? 0.5 : 0
            )
    }
}

private struct TimelineRulerMarkerGestureState {
    let marker: TimelineMarker?
    let startLocation: CGPoint
    let startedUptime: TimeInterval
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
                .id("cut-boundary-pin-\(index)-\(frame)-\(kind.rawValue)")
                .accessibilityElement()
                .accessibilityIdentifier("handle.cut_boundary_pin.\(index)")
                .accessibilityValue("frame \(frame) kind \(kind.rawValue)")
        } else {
            content.accessibilityHidden(true)
        }
    }
}

/// Test-only observability for the exact ruler overlay that owns the editing
/// gesture. A retained and a viewport-pinned ruler can briefly coexist, so pin
/// elements from a sibling render instance are not a reliable commit oracle.
private struct TimelineRulerCutBoundaryGestureAccessibility: ViewModifier {
    let handles: [TimelineRulerCutBoundaryHandle]

    func body(content: Content) -> some View {
        if TimelineRulerCutBoundaryPinAccessibilityPolicy.isExposed {
            let frames = handles.map(\.frame).sorted()
            let value = frames.map(String.init).joined(separator: ",")
            content
                .id("cut-boundary-ruler-gesture-\(value)")
                .accessibilityElement()
                .accessibilityIdentifier("debug.cut_boundary_ruler_gesture")
                .accessibilityValue("frames \(value)")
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

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let quality = AdaptiveResourceGovernor.shared.currentBudget.editorPresentationQuality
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
        .shadow(
            color: quality.decorativeOverlayEffectsEnabled
                ? .black.opacity(0.55 * quality.shadowOpacityMultiplier)
                : .clear,
            radius: quality.decorativeOverlayEffectsEnabled ? 0.75 : 0,
            x: 0,
            y: quality.decorativeOverlayEffectsEnabled ? 0.5 : 0
        )
        .opacity(kind == .exact ? 0.95 : 0.78)
    }

    private var fillColor: Color {
        switch kind {
        case .exact:
            return isActive ? editorInterfaceSettings.palette.clipEmphasisAccent : editorInterfaceSettings.palette.chromeInk(1.0)
        case .detected:
            return isActive
                ? editorInterfaceSettings.palette.accentPrimary
                : editorInterfaceSettings.palette.infoAccentColor.opacity(0.86)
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
