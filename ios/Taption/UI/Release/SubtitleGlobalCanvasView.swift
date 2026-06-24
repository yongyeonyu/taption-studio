import SwiftUI

struct SubtitleGlobalCanvasView: View {
    let subtitles: [SubtitleSegment]
    let subtitleRenderFingerprint: Int
    let overlappingSubtitleIDs: Set<UUID>
    let restoredLastEditedSubtitleID: UUID?
    let videoState: VideoPresentationState
    let totalFrames: Int
    let navigationFocusFrame: Int?
    let zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let followsPlaybackCentered: Bool
    var showsPlayheadIndicator = true
    var prefersHighPriorityScrubGesture = true
    var preservesKeyboardDuringScrub = false
    let onUserNavigationStarted: () -> Void
    var onKeyboardNavigationTouchBegan: () -> Void = {}
    var onKeyboardNavigationTouchEnded: () -> Void = {}
    let onScrubFrame: (Int, Bool) -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var isScrubGestureActive = false
    @State private var isKeyboardPreservingTouchActive = false
    @State private var scrubGestureSessionToken = 0
    @State private var pendingScrubCancelToken: Int?
    @State private var segmentCache = SubtitleGlobalCanvasSegmentCache()
    @GestureState private var isScrubGestureTouchActive = false

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: max(1, proxy.size.width), height: max(1, proxy.size.height))
            let resolvedTotalFrames = max(1, totalFrames)
            let previewFrame = SubtitleGlobalCanvasSnapshot.previewFrame(
                navigationFocusFrame: navigationFocusFrame,
                currentFrame: videoState.currentFrame,
                totalFrames: resolvedTotalFrames,
                followsPlaybackCentered: followsPlaybackCentered
            )
            let segmentLanes = segmentCache.segmentLanes(
                subtitles: subtitles,
                renderFingerprint: subtitleRenderFingerprint,
                totalFrames: resolvedTotalFrames,
                fps: videoState.normalizedFPS,
                overlappingSubtitleIDs: overlappingSubtitleIDs
            )
            let snapshot = SubtitleGlobalCanvasSnapshot.make(
                subtitles: subtitles,
                currentFrame: previewFrame,
                totalFrames: resolvedTotalFrames,
                fps: videoState.normalizedFPS,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                zoomState: zoomState,
                viewportState: viewportState,
                viewportWidth: size.width,
                followsPlaybackCentered: followsPlaybackCentered,
                segmentLanes: segmentLanes,
                trustsRequestedTotalFrames: true
            )
            let renderBackend = TimelineRenderSurfaceView.resolvedBackend(
                TimelineRenderPerformanceTuning.timelineRenderBackend
            )
            let usesUIKitInputOverlay = TimelineRenderPerformanceTuning.usesUIKitTimelineInputOverlay
            let renderPacket = globalCanvasRenderPacket(
                snapshot: snapshot,
                size: size,
                backend: renderBackend
            )

            Group {
                if renderBackend == .swiftui {
                    Canvas(rendersAsynchronously: true) { context, canvasSize in
                        draw(snapshot: snapshot, in: CGRect(origin: .zero, size: canvasSize), context: context)
                    }
                } else {
                    TimelineRenderSurfaceView(packet: renderPacket)
                }
            }
            .overlay(alignment: .topLeading) {
                if usesUIKitInputOverlay {
                    TimelineInputOverlayView(
                        packet: renderPacket,
                        coordinateSpace: .viewport,
                        onPreviewChanged: { _ in },
                        onCapturedInput: { preview in
                            handleTimelineInputOverlayCapturedInput(
                                preview,
                                snapshot: snapshot,
                                width: size.width
                            )
                        }
                    )
                        .frame(width: size.width, height: size.height)
                }
            }
            .modifier(
                GlobalCanvasScrubGestureModifier(
                    scrubGesture: scrubGesture(snapshot: snapshot, width: size.width),
                    prefersHighPriorityGesture: prefersHighPriorityScrubGesture,
                    isEnabled: !usesUIKitInputOverlay
                )
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Global canvas")
            .accessibilityValue(accessibilityValue(snapshot))
            .accessibilityIdentifier("panel.global_canvas")
            .overlay(alignment: .topLeading) {
                Text("Global canvas")
                    .font(.system(size: 1, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.01))
                    .lineLimit(1)
                    .frame(width: 1, height: 1)
                    .clipped()
                    .accessibilityElement()
                    .accessibilityLabel("Global canvas")
                    .accessibilityValue(accessibilityValue(snapshot))
                    .accessibilityIdentifier("panel.global_canvas")
            }
        }
        .frame(minHeight: 28)
        .onChange(of: isScrubGestureTouchActive) { _, isActive in
            if !isActive {
                scheduleScrubGestureCancelRecovery()
            }
        }
        .onDisappear {
            endScrubGestureSessionIfNeeded()
            endKeyboardPreservingTouchIfNeeded()
        }
    }

    private func scrubGesture(snapshot: SubtitleGlobalCanvasSnapshot, width: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($isScrubGestureTouchActive) { _, state, _ in
                state = true
            }
            .onChanged { value in
                beginKeyboardPreservingTouchIfNeeded()
                beginScrubGestureSessionIfNeeded()
                navigate(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: false
                )
            }
            .onEnded { value in
                if !isScrubGestureActive {
                    beginScrubGestureSessionIfNeeded()
                }
                navigate(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: true
                )
                endScrubGestureSessionIfNeeded()
                endKeyboardPreservingTouchIfNeeded()
            }
        )
    }

    private func scheduleScrubGestureCancelRecovery() {
        let token = scrubGestureSessionToken
        pendingScrubCancelToken = token
        DispatchQueue.main.async {
            guard pendingScrubCancelToken == token else { return }
            pendingScrubCancelToken = nil
            guard scrubGestureSessionToken == token else { return }
            endScrubGestureSessionIfNeeded()
            endKeyboardPreservingTouchIfNeeded()
        }
    }

    private func beginScrubGestureSessionIfNeeded() {
        if pendingScrubCancelToken != nil {
            pendingScrubCancelToken = nil
            isScrubGestureActive = false
        }
        guard !isScrubGestureActive else { return }
        scrubGestureSessionToken += 1
        isScrubGestureActive = true
        onUserNavigationStarted()
    }

    private func endScrubGestureSessionIfNeeded() {
        pendingScrubCancelToken = nil
        guard isScrubGestureActive else { return }
        isScrubGestureActive = false
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardDuringScrub else { return }
        guard !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardNavigationTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardNavigationTouchEnded()
    }

    private func navigate(
        toViewportX x: CGFloat,
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat,
        finished: Bool
    ) {
        let targetFrame = snapshot.frame(atViewportX: x, width: width)
        navigate(
            targetFrame,
            totalFrames: snapshot.totalFrames,
            viewportWidth: width,
            contentWidth: zoomState.contentWidth(fitting: width),
            finished: finished
        )
    }

    private func handleTimelineInputOverlayCapturedInput(
        _ preview: TimelineInputOverlayPreview,
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat
    ) {
        switch preview.phase {
        case .began:
            beginKeyboardPreservingTouchIfNeeded()
        case .moved:
            if !isKeyboardPreservingTouchActive {
                beginKeyboardPreservingTouchIfNeeded()
            }
        case .ended, .cancelled:
            break
        }
        guard let route = TimelineInputOverlayGlobalCanvasRoutingPolicy.route(
            preview: preview,
            totalFrames: snapshot.totalFrames,
            width: width,
            hasActiveScrubSession: isScrubGestureActive
        ) else {
            return
        }
        if route.startsNavigation {
            beginScrubGestureSessionIfNeeded()
        }
        if route.updatesScrubFrame {
            navigate(
                toFrame: route.frame,
                totalFrames: snapshot.totalFrames,
                width: width,
                finished: route.finished
            )
        }
        if route.finished || route.cancelsScrub {
            endScrubGestureSessionIfNeeded()
        }
        switch preview.phase {
        case .ended, .cancelled:
            endKeyboardPreservingTouchIfNeeded()
        case .began, .moved:
            break
        }
    }

    private func navigate(
        toFrame targetFrame: Int,
        totalFrames: Int,
        width: CGFloat,
        finished: Bool
    ) {
        navigate(
            targetFrame,
            totalFrames: totalFrames,
            viewportWidth: width,
            contentWidth: zoomState.contentWidth(fitting: width),
            finished: finished
        )
    }

    private func navigate(
        _ targetFrame: Int,
        totalFrames: Int,
        viewportWidth: CGFloat,
        contentWidth: CGFloat,
        finished: Bool
    ) {
        viewportState.centerOnFrame(
            targetFrame,
            totalFrames: totalFrames,
            viewportWidth: viewportWidth,
            contentWidth: contentWidth
        )
        onScrubFrame(targetFrame, finished)
    }

    private func draw(snapshot: SubtitleGlobalCanvasSnapshot, in rect: CGRect, context: GraphicsContext) {
        guard rect.width > 0, rect.height > 0 else { return }

        let markerHeight = max(12, min(18, rect.height * 0.3))
        let laneTop = rect.minY + markerHeight + 1
        let laneHeight = max(1, (rect.height - markerHeight - 3) / 2)
        let silenceRect = CGRect(x: rect.minX, y: laneTop, width: rect.width, height: laneHeight)
        let subtitleRect = CGRect(x: rect.minX, y: laneTop + laneHeight + 1, width: rect.width, height: laneHeight)

        let isWhiteMode = editorInterfaceSettings.whiteModeEnabled
        let canvasBgColor = isWhiteMode ? Color(red: 0.972, green: 0.976, blue: 0.982) : Color(red: 0.005, green: 0.006, blue: 0.008)
        let markerBgColor = isWhiteMode ? Color.black.opacity(0.03) : Color.white.opacity(0.025)
        let silenceBgColor = Color.purple.opacity(isWhiteMode ? 0.08 : 0.13)
        let subtitleBgColor = Color.blue.opacity(isWhiteMode ? 0.08 : 0.13)
        let strokeColor = isWhiteMode ? Color.black.opacity(0.13) : Color.white.opacity(0.13)
        let outerStrokeColor = isWhiteMode ? Color.black.opacity(0.18) : Color.white.opacity(0.18)

        context.fill(Path(rect), with: .color(canvasBgColor))
        context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: markerHeight)), with: .color(markerBgColor))
        context.fill(Path(silenceRect), with: .color(silenceBgColor))
        context.fill(Path(subtitleRect), with: .color(subtitleBgColor))

        drawDivider(y: laneTop - 1, in: rect, strokeColor: strokeColor, context: context)
        drawDivider(y: subtitleRect.minY - 1, in: rect, strokeColor: strokeColor, context: context)
        drawSegments(
            snapshot.silenceSegments,
            laneRect: silenceRect,
            fill: Color.purple.opacity(isWhiteMode ? 0.28 : 0.36),
            stroke: Color.purple.opacity(isWhiteMode ? 0.52 : 0.62),
            context: context
        )
        drawSegments(
            snapshot.subtitleSegments,
            laneRect: subtitleRect,
            fill: Color.blue.opacity(isWhiteMode ? 0.26 : 0.38),
            stroke: Color.blue.opacity(isWhiteMode ? 0.72 : 0.76),
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            context: context
        )
        drawViewport(snapshot: snapshot, in: rect, context: context)
        context.stroke(Path(rect), with: .color(outerStrokeColor), lineWidth: 1)
    }

    private func drawSegments(
        _ segments: [SubtitleGlobalCanvasSegment],
        laneRect: CGRect,
        fill: Color,
        stroke: Color,
        restoredLastEditedSubtitleID: UUID? = nil,
        context: GraphicsContext
    ) {
        for segment in segments {
            let startX = laneRect.minX + laneRect.width * CGFloat(segment.startFraction)
            let endX = laneRect.minX + laneRect.width * CGFloat(segment.endFraction)
            let width = max(1, endX - startX)
            let rect = CGRect(
                x: startX,
                y: laneRect.minY + 2,
                width: min(width, max(1, laneRect.maxX - startX)),
                height: max(1, laneRect.height - 4)
            )
            let resolvedFill = segment.isOverlapping ? overlapFill : fill
            let resolvedStroke = segment.isOverlapping ? overlapStroke : stroke
            context.fill(Path(rect), with: .color(resolvedFill))
            if rect.width > 1 {
                context.stroke(Path(rect), with: .color(resolvedStroke), lineWidth: segment.isOverlapping ? 1.4 : 1)
            }
            if segment.subtitleID == restoredLastEditedSubtitleID {
                context.stroke(
                    Path(rect.insetBy(dx: -1.5, dy: -1.5)),
                    with: .color(Color(red: 1.0, green: 0.05, blue: 0.05).opacity(0.96)),
                    lineWidth: 2.2
                )
            }
        }
    }

    private func drawViewport(
        snapshot: SubtitleGlobalCanvasSnapshot,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        let startX = rect.minX + rect.width * CGFloat(snapshot.viewportStartFraction)
        let endX = rect.minX + rect.width * CGFloat(snapshot.viewportEndFraction)
        let rawViewportRect = CGRect(
            x: startX,
            y: rect.minY + 2,
            width: max(2, endX - startX),
            height: max(1, rect.height - 5)
        )
        let viewportRect = insetViewportRect(rawViewportRect, in: rect)
        context.stroke(
            Path(viewportRect),
            with: .color(editorInterfaceSettings.palette.accentPrimaryStroke),
            lineWidth: 2
        )
        if showsPlayheadIndicator {
            drawPlayheadIndicator(
                snapshot: snapshot,
                viewportRect: viewportRect,
                context: context
            )
        }
    }

    private func drawDivider(y: CGFloat, in rect: CGRect, strokeColor: Color, context: GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: y))
        path.addLine(to: CGPoint(x: rect.maxX, y: y))
        context.stroke(path, with: .color(strokeColor), lineWidth: 1)
    }

    private func accessibilityValue(_ snapshot: SubtitleGlobalCanvasSnapshot) -> String {
        var value = "frame \(snapshot.playheadFrame) / \(snapshot.totalFrames), viewport \(Int((snapshot.viewportStartFraction * 100).rounded()))-\(Int((snapshot.viewportEndFraction * 100).rounded())) percent"
        if snapshot.overlapCount > 0 {
            value += ", overlap \(snapshot.overlapCount)"
        }
        return value
    }

    private var overlapFill: Color {
        (editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.27, blue: 0.23))
        .opacity(0.48)
    }

    private var overlapStroke: Color {
        (editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.12, blue: 0.08))
        .opacity(0.98)
    }

    private func insetViewportRect(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        guard rect.width > 4 else {
            return rect
        }
        let insetRect = rect.insetBy(dx: 1, dy: 0)
        return insetRect.intersection(bounds)
    }

    private func drawPlayheadIndicator(
        snapshot: SubtitleGlobalCanvasSnapshot,
        viewportRect: CGRect,
        context: GraphicsContext
    ) {
        guard viewportRect.width > 0, viewportRect.height > 0 else { return }
        let playheadX = viewportRect.minX + viewportRect.width * playheadRelativeFraction(in: snapshot)
        var path = Path()
        path.move(to: CGPoint(x: playheadX, y: viewportRect.minY))
        path.addLine(to: CGPoint(x: playheadX, y: viewportRect.maxY))
        context.stroke(
            path,
            with: .color(
                (editorInterfaceSettings.whiteModeEnabled
                    ? editorInterfaceSettings.palette.accentAlert
                    : Color(red: 1.0, green: 0.22, blue: 0.18))
                .opacity(0.96)
            ),
            lineWidth: 1.5
        )
    }

    private func playheadRelativeFraction(in snapshot: SubtitleGlobalCanvasSnapshot) -> CGFloat {
        let viewportSpan = max(
            0.000_1,
            snapshot.viewportEndFraction - snapshot.viewportStartFraction
        )
        let relative = (snapshot.playheadFraction - snapshot.viewportStartFraction) / viewportSpan
        return max(0, min(1, CGFloat(relative)))
    }

    private func globalCanvasRenderPacket(
        snapshot: SubtitleGlobalCanvasSnapshot,
        size: CGSize,
        backend: TimelineRenderBackend
    ) -> TimelineRenderPacket {
        let layout = TimelineViewportLayout(
            viewportWidth: max(1, size.width),
            contentWidth: max(1, size.width),
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: false
        )
        return TimelineRenderPacket.make(
            backend: backend,
            interactionMode: .normal,
            layout: layout,
            surfaceHeight: max(1, size.height),
            rectPrimitives: SubtitleGlobalCanvasPrimitiveFactory.rectPrimitives(
                snapshot: snapshot,
                rect: CGRect(origin: .zero, size: size),
                showsPlayheadIndicator: showsPlayheadIndicator,
                restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
                editorInterfaceSettings: editorInterfaceSettings
            ),
            totalFrames: snapshot.totalFrames,
            currentFrame: snapshot.playheadFrame,
            fps: videoState.normalizedFPS,
            renderBlocks: [],
            activeSubtitleID: nil,
            selectedSubtitleID: nil,
            editingSubtitleID: nil,
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: [],
            longPressSelectedSegmentIDs: [],
            mergePreviewCandidateSegmentIDs: [],
            palette: editorInterfaceSettings.palette,
            displayHz: PlaybackRefreshClock.supportedDisplayFPS()
        )
    }
}

@MainActor
enum SubtitleGlobalCanvasPrimitiveFactory {
    static func rectPrimitives(
        snapshot: SubtitleGlobalCanvasSnapshot,
        rect: CGRect,
        showsPlayheadIndicator: Bool,
        restoredLastEditedSubtitleID: UUID?,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> [TimelineRenderRectPrimitive] {
        guard rect.width > 0, rect.height > 0 else { return [] }

        let geometry = geometry(in: rect)
        let isWhiteMode = editorInterfaceSettings.whiteModeEnabled
        let canvasBgColor = isWhiteMode ? Color(red: 0.972, green: 0.976, blue: 0.982) : Color(red: 0.005, green: 0.006, blue: 0.008)
        let markerBgColor = isWhiteMode ? Color.black.opacity(0.03) : Color.white.opacity(0.025)
        let silenceBgColor = Color.purple.opacity(isWhiteMode ? 0.08 : 0.13)
        let subtitleBgColor = Color.blue.opacity(isWhiteMode ? 0.08 : 0.13)
        let strokeColor = isWhiteMode ? Color.black.opacity(0.13) : Color.white.opacity(0.13)
        let outerStrokeColor = isWhiteMode ? Color.black.opacity(0.18) : Color.white.opacity(0.18)

        var primitives: [TimelineRenderRectPrimitive] = [
            TimelineRenderRectPrimitive(
                role: .globalCanvasBackground,
                rect: rect,
                fill: TimelineRenderColor(canvasBgColor)
            ),
            TimelineRenderRectPrimitive(
                role: .globalCanvasMarkerBackground,
                rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: geometry.markerHeight),
                fill: TimelineRenderColor(markerBgColor)
            ),
            TimelineRenderRectPrimitive(
                role: .globalCanvasSilenceLane,
                rect: geometry.silenceRect,
                fill: TimelineRenderColor(silenceBgColor)
            ),
            TimelineRenderRectPrimitive(
                role: .globalCanvasSubtitleLane,
                rect: geometry.subtitleRect,
                fill: TimelineRenderColor(subtitleBgColor)
            )
        ]
        primitives.append(divider(y: geometry.laneTop - 1, in: rect, color: TimelineRenderColor(strokeColor)))
        primitives.append(divider(y: geometry.subtitleRect.minY - 1, in: rect, color: TimelineRenderColor(strokeColor)))
        primitives.append(contentsOf: segmentPrimitives(
            snapshot.silenceSegments,
            laneRect: geometry.silenceRect,
            fill: Color.purple.opacity(isWhiteMode ? 0.28 : 0.36),
            stroke: Color.purple.opacity(isWhiteMode ? 0.52 : 0.62),
            restoredLastEditedSubtitleID: nil,
            overlapFill: overlapFill(editorInterfaceSettings: editorInterfaceSettings),
            overlapStroke: overlapStroke(editorInterfaceSettings: editorInterfaceSettings)
        ))
        primitives.append(contentsOf: segmentPrimitives(
            snapshot.subtitleSegments,
            laneRect: geometry.subtitleRect,
            fill: Color.blue.opacity(isWhiteMode ? 0.26 : 0.38),
            stroke: Color.blue.opacity(isWhiteMode ? 0.72 : 0.76),
            restoredLastEditedSubtitleID: restoredLastEditedSubtitleID,
            overlapFill: overlapFill(editorInterfaceSettings: editorInterfaceSettings),
            overlapStroke: overlapStroke(editorInterfaceSettings: editorInterfaceSettings)
        ))
        primitives.append(contentsOf: viewportPrimitives(
            snapshot: snapshot,
            in: rect,
            showsPlayheadIndicator: showsPlayheadIndicator,
            editorInterfaceSettings: editorInterfaceSettings
        ))
        primitives.append(contentsOf: strokePrimitives(
            role: .globalCanvasDivider,
            rect: rect,
            color: TimelineRenderColor(outerStrokeColor),
            lineWidth: 1
        ))
        return primitives
    }

    private struct Geometry {
        let markerHeight: CGFloat
        let laneTop: CGFloat
        let silenceRect: CGRect
        let subtitleRect: CGRect
    }

    private static func geometry(in rect: CGRect) -> Geometry {
        let markerHeight = max(12, min(18, rect.height * 0.3))
        let laneTop = rect.minY + markerHeight + 1
        let laneHeight = max(1, (rect.height - markerHeight - 3) / 2)
        return Geometry(
            markerHeight: markerHeight,
            laneTop: laneTop,
            silenceRect: CGRect(x: rect.minX, y: laneTop, width: rect.width, height: laneHeight),
            subtitleRect: CGRect(x: rect.minX, y: laneTop + laneHeight + 1, width: rect.width, height: laneHeight)
        )
    }

    private static func segmentPrimitives(
        _ segments: [SubtitleGlobalCanvasSegment],
        laneRect: CGRect,
        fill: Color,
        stroke: Color,
        restoredLastEditedSubtitleID: UUID?,
        overlapFill: Color,
        overlapStroke: Color
    ) -> [TimelineRenderRectPrimitive] {
        var primitives: [TimelineRenderRectPrimitive] = []
        primitives.reserveCapacity(segments.count * 6)
        for segment in segments {
            let startX = laneRect.minX + laneRect.width * CGFloat(segment.startFraction)
            let endX = laneRect.minX + laneRect.width * CGFloat(segment.endFraction)
            let width = max(1, endX - startX)
            let rect = CGRect(
                x: startX,
                y: laneRect.minY + 2,
                width: min(width, max(1, laneRect.maxX - startX)),
                height: max(1, laneRect.height - 4)
            )
            let fillRole: TimelineRenderPrimitiveRole = segment.lane == .silence
                ? .globalCanvasSilenceSegment
                : .globalCanvasSubtitleSegment
            primitives.append(TimelineRenderRectPrimitive(
                role: fillRole,
                rect: rect,
                fill: TimelineRenderColor(segment.isOverlapping ? overlapFill : fill)
            ))
            if rect.width > 1 {
                primitives.append(contentsOf: strokePrimitives(
                    role: .globalCanvasSegmentStroke,
                    rect: rect,
                    color: TimelineRenderColor(segment.isOverlapping ? overlapStroke : stroke),
                    lineWidth: segment.isOverlapping ? 1.4 : 1
                ))
            }
            if segment.subtitleID == restoredLastEditedSubtitleID {
                primitives.append(contentsOf: strokePrimitives(
                    role: .globalCanvasRestoredMarker,
                    rect: rect.insetBy(dx: -1.5, dy: -1.5),
                    color: TimelineRenderColor(red: 1, green: 0.05, blue: 0.05, alpha: 0.96),
                    lineWidth: 2.2
                ))
            }
        }
        return primitives
    }

    private static func viewportPrimitives(
        snapshot: SubtitleGlobalCanvasSnapshot,
        in rect: CGRect,
        showsPlayheadIndicator: Bool,
        editorInterfaceSettings: EditorInterfaceSettings
    ) -> [TimelineRenderRectPrimitive] {
        let startX = rect.minX + rect.width * CGFloat(snapshot.viewportStartFraction)
        let endX = rect.minX + rect.width * CGFloat(snapshot.viewportEndFraction)
        let rawViewportRect = CGRect(
            x: startX,
            y: rect.minY + 2,
            width: max(2, endX - startX),
            height: max(1, rect.height - 5)
        )
        let viewportRect = insetViewportRect(rawViewportRect, in: rect)
        var primitives = strokePrimitives(
            role: .globalCanvasViewportStroke,
            rect: viewportRect,
            color: TimelineRenderColor(editorInterfaceSettings.palette.accentPrimaryStroke),
            lineWidth: 2
        )
        if showsPlayheadIndicator, viewportRect.width > 0, viewportRect.height > 0 {
            let playheadX = viewportRect.minX + viewportRect.width * playheadRelativeFraction(in: snapshot)
            let color = (editorInterfaceSettings.whiteModeEnabled
                ? editorInterfaceSettings.palette.accentAlert
                : Color(red: 1.0, green: 0.22, blue: 0.18))
                .opacity(0.96)
            primitives.append(TimelineRenderRectPrimitive(
                role: .globalCanvasPlayhead,
                rect: CGRect(x: playheadX - 0.75, y: viewportRect.minY, width: 1.5, height: viewportRect.height),
                fill: TimelineRenderColor(color)
            ))
        }
        return primitives
    }

    private static func divider(
        y: CGFloat,
        in rect: CGRect,
        color: TimelineRenderColor
    ) -> TimelineRenderRectPrimitive {
        TimelineRenderRectPrimitive(
            role: .globalCanvasDivider,
            rect: CGRect(x: rect.minX, y: y - 0.5, width: rect.width, height: 1),
            fill: color
        )
    }

    private static func strokePrimitives(
        role: TimelineRenderPrimitiveRole,
        rect: CGRect,
        color: TimelineRenderColor,
        lineWidth: CGFloat
    ) -> [TimelineRenderRectPrimitive] {
        let width = max(0.5, lineWidth)
        return [
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: width), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.maxY - width, width: rect.width, height: width), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height), fill: color),
            TimelineRenderRectPrimitive(role: role, rect: CGRect(x: rect.maxX - width, y: rect.minY, width: width, height: rect.height), fill: color)
        ]
    }

    private static func insetViewportRect(_ rect: CGRect, in bounds: CGRect) -> CGRect {
        guard rect.width > 4 else {
            return rect
        }
        return rect.insetBy(dx: 1, dy: 0).intersection(bounds)
    }

    private static func playheadRelativeFraction(in snapshot: SubtitleGlobalCanvasSnapshot) -> CGFloat {
        let viewportSpan = max(
            0.000_1,
            snapshot.viewportEndFraction - snapshot.viewportStartFraction
        )
        let relative = (snapshot.playheadFraction - snapshot.viewportStartFraction) / viewportSpan
        return max(0, min(1, CGFloat(relative)))
    }

    private static func overlapFill(editorInterfaceSettings: EditorInterfaceSettings) -> Color {
        (editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.27, blue: 0.23))
        .opacity(0.48)
    }

    private static func overlapStroke(editorInterfaceSettings: EditorInterfaceSettings) -> Color {
        (editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : Color(red: 1.0, green: 0.12, blue: 0.08))
        .opacity(0.98)
    }
}

private struct GlobalCanvasScrubGestureModifier: ViewModifier {
    let scrubGesture: AnyGesture<DragGesture.Value>
    let prefersHighPriorityGesture: Bool
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if !isEnabled {
            content
        } else if prefersHighPriorityGesture {
            content
                .contentShape(Rectangle())
                .highPriorityGesture(scrubGesture)
        } else {
            content
                .contentShape(Rectangle())
                .gesture(scrubGesture)
        }
    }
}
