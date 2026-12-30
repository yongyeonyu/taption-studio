import Foundation
import TaptionCoreEngine
import SwiftUI

private struct TimelineMarkerPreviewRenderClockKey: EnvironmentKey {
    static let defaultValue: TimelineRenderClock? = nil
}

extension EnvironmentValues {
    var timelineMarkerPreviewRenderClock: TimelineRenderClock? {
        get { self[TimelineMarkerPreviewRenderClockKey.self] }
        set { self[TimelineMarkerPreviewRenderClockKey.self] = newValue }
    }
}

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
    var trimClock: NLETrimClock = .identity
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
    var onMarkerMove: (_ marker: TimelineMarker, _ destinationFrame: Int) -> TimelineMarkerMoveResult = { _, _ in .missing }
    /// Frozen once when a marker drag starts. The ruler and release callback
    /// therefore use the same subtitle/VAD/cut candidate set without building
    /// it on every input sample.
    var markerSnapCandidateProvider: () -> [SubtitleBoundarySnapCandidate] = { [] }
    var markerSnappingEnabled = true
    var markerSnappingStrengthStep = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    var cutBoundaries: TimelineCutBoundaryCandidateStore = .empty
    var cutBoundaryEditingEnabled = false
    var onCutBoundaryDragEnded: (_ fromFrame: Int, _ toFrame: Int) -> Void = { _, _ in }
    var onCutBoundaryAdd: (_ frame: Int) -> Void = { _ in }
    var onCutBoundaryDelete: (_ frame: Int) -> Void = { _ in }
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.timelineMarkerPreviewRenderClock)
    private var markerPreviewRenderClock
    @StateObject private var renderCache = TimelineRulerRenderDataCache()
    @State private var activeCutBoundaryDrag: TimelineRulerCutBoundaryDragState?
    @State private var activeMarkerGesture: TimelineRulerMarkerGestureState?
    /// Reset on lift AND on system cancellation; only the lift runs `.onEnded`
    /// (`TimelineHandleGestureInterruptionPolicy`).
    @GestureState private var isMarkerGestureLive = false
    @GestureState private var isCutBoundaryGestureLive = false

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
                if !trimClock.isIdentity {
                    return renderCache.trimmedRenderData(
                        clock: trimClock, totalFrames: totalFrames, fps: fps, layout: layout,
                        width: width, window: retainedWindow.map { ($0.startX, $0.frameRange) }
                    )
                }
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
                            secondTickPath.move(
                                to: CGPoint(
                                    x: centerX,
                                    y: TimelineWaveformPlayheadMetrics.rulerSecondMarkTopY
                                )
                            )
                            secondTickPath.addLine(
                                to: CGPoint(
                                    x: centerX,
                                    y: TimelineWaveformPlayheadMetrics.rulerSecondMarkBottomY
                                )
                            )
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
                    let displayedMarker = displayedMarker(for: marker)
                    TimelineMarkerPin(marker: displayedMarker)
                        .position(x: markerX(frame: displayedMarker.frame), y: 30)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }

                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .simultaneousGesture(markerInteractionGesture())
                    .onChange(of: isMarkerGestureLive) { wasLive, isLive in
                        // One main-queue hop: a lift has already consumed the
                        // gesture state by then, so only a cancellation clears.
                        DispatchQueue.main.async {
                            guard TimelineHandleGestureInterruptionPolicy.isInterruption(
                                wasLive: wasLive,
                                isLive: isLive,
                                holdsDragState: activeMarkerGesture != nil
                            ) else { return }
                            cancelInterruptedMarkerGesture()
                        }
                    }
                    .onDisappear {
                        // The marker strip left the tree mid-drag: never let a
                        // later touch release against this drag.
                        cancelInterruptedMarkerGesture()
                    }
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
                        .onChange(of: isCutBoundaryGestureLive) { wasLive, isLive in
                            DispatchQueue.main.async {
                                guard TimelineHandleGestureInterruptionPolicy.isInterruption(
                                    wasLive: wasLive,
                                    isLive: isLive,
                                    holdsDragState: activeCutBoundaryDrag != nil
                                ) else { return }
                                activeCutBoundaryDrag = nil
                            }
                        }
                        .onDisappear {
                            // Editing turned off mid-drag: never let the next
                            // enabled touch release against this drag.
                            activeCutBoundaryDrag = nil
                        }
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
        .onDisappear {
            cancelInterruptedMarkerGesture()
        }
    }

    /// A cancelled marker touch never reaches `.onEnded`. Without clearing it,
    /// the next ruler tap reused the stale marker and start point: its release
    /// moved that marker to the tap, or (after the long-press time had passed
    /// since the stale start) deleted it.
    private func cancelInterruptedMarkerGesture() {
        guard let gesture = activeMarkerGesture else { return }
        if let markerID = gesture.marker?.id {
            markerPreviewRenderClock?.publishMarkerPreview(
                .cancelled(markerID: markerID)
            )
        }
        activeMarkerGesture = nil
    }

    private func markerInteractionGesture() -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .updating($isMarkerGestureLive) { _, isLive, _ in isLive = true }
            .onChanged { value in
                if activeMarkerGesture == nil {
                    let marker = nearestMarker(toRulerX: value.startLocation.x)
                    activeMarkerGesture = TimelineRulerMarkerGestureState(
                        marker: marker,
                        startLocation: value.startLocation,
                        startedUptime: ProcessInfo.processInfo.systemUptime,
                        previewFrame: marker?.frame ?? 0,
                        snapCandidates: []
                    )
                }
                guard var gesture = activeMarkerGesture,
                      gesture.marker != nil else { return }
                let movement = hypot(
                    value.location.x - gesture.startLocation.x,
                    value.location.y - gesture.startLocation.y
                )
                guard movement > Self.longPressMovementTolerance else { return }
                if !gesture.isDragging {
                    gesture.snapCandidates = markerSnapCandidateProvider()
                }
                gesture.isDragging = true
                gesture.previewFrame = snappedMarkerFrame(
                    forRulerX: value.location.x,
                    candidates: gesture.snapCandidates
                )
                activeMarkerGesture = gesture
                if let marker = gesture.marker {
                    markerPreviewRenderClock?.publishMarkerPreview(
                        .changed(
                            markerID: marker.id,
                            frame: gesture.previewFrame
                        )
                    )
                }
            }
            .onEnded { value in
                guard let gesture = activeMarkerGesture else { return }
                activeMarkerGesture = nil
                var keepsCommittedPreview = false
                defer {
                    if let marker = gesture.marker,
                       !keepsCommittedPreview {
                        markerPreviewRenderClock?.publishMarkerPreview(
                            .cancelled(markerID: marker.id)
                        )
                    }
                }
                let movement = hypot(
                    value.location.x - gesture.startLocation.x,
                    value.location.y - gesture.startLocation.y
                )
                if gesture.isDragging, let marker = gesture.marker {
                    let targetFrame = snappedMarkerFrame(
                        forRulerX: value.location.x,
                        candidates: gesture.snapCandidates
                    )
                    guard targetFrame != marker.frame else { return }
                    let result = onMarkerMove(marker, targetFrame)
                    if result == .moved {
                        markerPreviewRenderClock?.publishMarkerPreview(
                            .committed(
                                markerID: marker.id,
                                frame: targetFrame
                            )
                        )
                        keepsCommittedPreview = true
                    }
                    AutomationLogger.shared.log(
                        "timeline_marker_ruler_dragged",
                        fields: [
                            "marker_id": .string(marker.id),
                            "from_frame": .int(marker.frame),
                            "target_frame": .int(targetFrame),
                            "result": .string(result.rawValue),
                            "retained_window_active": .bool(retainedWindow != nil)
                        ]
                    )
                    return
                }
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
                let frame = snappedMarkerFrame(
                    forRulerX: value.location.x,
                    candidates: markerSnapCandidateProvider()
                )
                if let marker = onMarkerAdd(frame) {
                    onMarkerTap(marker)
                }
            }
    }

    private func displayedMarker(for marker: TimelineMarker) -> TimelineMarker {
        guard let active = activeMarkerGesture,
              active.isDragging,
              active.marker?.id == marker.id else {
            return marker
        }
        return TimelineMarker(
            id: marker.id,
            frame: active.previewFrame,
            label: marker.label,
            colorHex: marker.colorHex,
            chapterTitle: marker.chapterTitle,
            kind: marker.kind
        )
    }

    private func snappedMarkerFrame(
        forRulerX x: CGFloat,
        candidates: [SubtitleBoundarySnapCandidate]
    ) -> Int {
        TimelineMarkerPlacementPolicy.snappedFrame(
            requestedFrame: cutBoundaryFrame(forRulerX: x),
            candidates: candidates,
            fps: videoState.normalizedFPS,
            totalFrames: max(totalFrames, cutBoundaries.totalFrames, 1),
            enableMagnetSnapping: markerSnappingEnabled,
            magnetSnappingStrengthStep: markerSnappingStrengthStep
        )
    }

    private func cutBoundaryEditingGesture(
        handles: [TimelineRulerCutBoundaryHandle],
        rulerWidth: CGFloat
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .updating($isCutBoundaryGestureLive) { _, isLive, _ in isLive = true }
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
    let marker: TimelineMarker
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let quality = AdaptiveResourceGovernor.shared.currentBudget.editorPresentationQuality
        Image(systemName: TimelineMarker.iconSystemName)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(
                editorInterfaceSettings.palette.markerFlagAccent(for: marker.contentKind)
            )
            .frame(width: 12, height: 12)
            // WCAG 1.4.1 (UXD015H cue 5): kind badge from the shared policy;
            // an overlay, so the pin frame and hit area are unchanged.
            .overlay(alignment: .bottomTrailing) {
                TimelineMarkerKindCueBadge(
                    kind: marker.contentKind,
                    color: editorInterfaceSettings.palette.markerFlagAccent(for: marker.contentKind),
                    size: 4
                )
                .offset(x: 3, y: 2)
            }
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
    var isDragging = false
    var previewFrame: Int
    var snapCandidates: [SubtitleBoundarySnapCandidate]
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
