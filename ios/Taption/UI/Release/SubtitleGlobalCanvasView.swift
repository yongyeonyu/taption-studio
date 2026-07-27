import Combine
import SwiftUI
import UIKit

nonisolated enum SubtitleGlobalCanvasMarkerHitPolicy {
    static let horizontalHitRadius: CGFloat = 18

    static func markerBandHeight(canvasHeight: CGFloat) -> CGFloat {
        max(12, min(18, canvasHeight * 0.3))
    }

    static func marker(
        at location: CGPoint,
        canvasSize: CGSize,
        totalFrames: Int,
        markers: [TimelineMarker]
    ) -> TimelineMarker? {
        guard canvasSize.width > 0,
              totalFrames > 0,
              location.y <= markerBandHeight(canvasHeight: canvasSize.height) + 3
        else {
            return nil
        }
        let transform = TimelineFrameXTransform(
            contentWidth: canvasSize.width,
            totalFrames: totalFrames
        )
        let eligibleMarkers = markers.filter {
            $0.frame >= 0 && $0.frame <= totalFrames
        }
        guard let nearest = eligibleMarkers.min(by: {
                abs(transform.contentX(forFrame: $0.frame) - location.x)
                    < abs(transform.contentX(forFrame: $1.frame) - location.x)
            })
        else {
            return nil
        }
        let markerX = transform.contentX(forFrame: nearest.frame)
        return abs(markerX - location.x) <= horizontalHitRadius ? nearest : nil
    }
}

struct SubtitleGlobalCanvasView: View, Equatable {
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let accentTheme: EditorAccentTheme
    let overlappingSubtitleIDs: Set<UUID>
    let videoState: VideoPresentationState
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let totalFrames: Int
    let navigationFocusFrame: Int?
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let followsPlaybackCentered: Bool
    let isPlaying: Bool
    var nleTimelineClips: [AISSProjectMappedClip] = []
    var selectedNLEClipID: String?
    var timelineMarkers: [TimelineMarker] = []
    var onMarkerTap: (TimelineMarker) -> Void = { _ in }
    var showsPlayheadIndicator = true
    var prefersHighPriorityScrubGesture = true
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: (Int, Bool) -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var isScrubGestureActive = false
    @State private var livePlaybackFrame: Int?
    @State private var livePlaybackRefreshRevision = 0
    @State private var playbackTickScratch = PlaybackTickScratchBox()
    @State private var nleClipMutationFocusFrame: Int?
    @StateObject private var snapshotGeometryCache = SubtitleGlobalCanvasSnapshotGeometryCacheOwner()

    static func == (lhs: Self, rhs: Self) -> Bool {
        let bothPlaying = lhs.isPlaying && rhs.isPlaying
        let videoStateMatches = (bothPlaying || (
            lhs.videoState.currentTime == rhs.videoState.currentTime &&
            lhs.videoState.currentFrame == rhs.videoState.currentFrame
        )) &&
            lhs.videoState.duration == rhs.videoState.duration &&
            lhs.videoState.totalFrames == rhs.videoState.totalFrames &&
            lhs.videoState.fps == rhs.videoState.fps &&
            lhs.videoState.resolution == rhs.videoState.resolution &&
            lhs.videoState.sourceName == rhs.videoState.sourceName &&
            lhs.videoState.details == rhs.videoState.details &&
            lhs.videoState.sourceTimecode == rhs.videoState.sourceTimecode

        return lhs.subtitlesRevision == rhs.subtitlesRevision &&
            lhs.subtitles.count == rhs.subtitles.count &&
            lhs.accentTheme == rhs.accentTheme &&
            lhs.overlappingSubtitleIDs == rhs.overlappingSubtitleIDs &&
            videoStateMatches &&
            lhs.playTimePublisher === rhs.playTimePublisher &&
            lhs.totalFrames == rhs.totalFrames &&
            lhs.navigationFocusFrame == rhs.navigationFocusFrame &&
            lhs.zoomState == rhs.zoomState &&
            lhs.viewportState == rhs.viewportState &&
            lhs.followsPlaybackCentered == rhs.followsPlaybackCentered &&
            lhs.isPlaying == rhs.isPlaying &&
            lhs.nleTimelineClips == rhs.nleTimelineClips &&
            lhs.selectedNLEClipID == rhs.selectedNLEClipID &&
            lhs.timelineMarkers == rhs.timelineMarkers &&
            lhs.showsPlayheadIndicator == rhs.showsPlayheadIndicator &&
            lhs.prefersHighPriorityScrubGesture == rhs.prefersHighPriorityScrubGesture
    }

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: max(1, proxy.size.width), height: max(1, proxy.size.height))
            let livePlaybackRevision = livePlaybackRefreshRevision
            let _ = self.updatePlaybackTickScratchViewport(width: size.width)
            let resolvedCurrentFrame = currentFrameForRendering(totalFrames: totalFrames)
            let followsLivePlayback = followsPlaybackCentered || isPlaying || livePlaybackFrame != nil
            let previewFrame = SubtitleGlobalCanvasSnapshot.previewFrame(
                navigationFocusFrame: nleClipMutationFocusFrame ?? navigationFocusFrame,
                currentFrame: resolvedCurrentFrame,
                totalFrames: totalFrames,
                followsPlaybackCentered: followsLivePlayback
            )
            let geometry = snapshotGeometryCache.geometry(
                subtitles: subtitles,
                subtitlesRevision: subtitlesRevision,
                totalFrames: totalFrames,
                fps: videoState.normalizedFPS,
                overlappingSubtitleIDs: overlappingSubtitleIDs,
                nleTimelineClips: nleTimelineClips
            )
            let snapshot = SubtitleGlobalCanvasSnapshot.make(
                geometry: geometry,
                currentFrame: previewFrame,
                selectedNLEClipID: selectedNLEClipID,
                zoomState: zoomState,
                viewportState: viewportState,
                viewportWidth: size.width,
                followsPlaybackCentered: followsLivePlayback
            )
            let detailedViewportLayout = TimelineViewportLayout.make(
                viewportWidth: size.width,
                currentFrame: previewFrame,
                totalFrames: totalFrames,
                zoomState: zoomState
            )

            ZStack(alignment: .topLeading) {
                Canvas(rendersAsynchronously: false) { context, canvasSize in
                    _ = livePlaybackRevision
                    draw(
                        snapshot: snapshot,
                        in: CGRect(origin: .zero, size: canvasSize),
                        context: context
                    )
                }
                .allowsHitTesting(false)

                // IMPORTANT!! The global overview is part of the same live
                // pinch contract. Its viewport/playhead chrome is a tiny
                // retained CAShapeLayer overlay updated by the shared pinch
                // callback, while the hundreds of static mini-map segments
                // remain untouched.
                SubtitleGlobalCanvasViewportOverlay(
                    viewportStartFraction: snapshot.viewportStartFraction,
                    viewportEndFraction: snapshot.viewportEndFraction,
                    playheadFraction: snapshot.playheadFraction,
                    showsPlayhead: showsPlayheadIndicator,
                    isPinchInteractionActive: zoomState.isPinchInteractionActive,
                    viewportColor: UIColor(
                        editorInterfaceSettings.palette.accentPrimaryStroke
                    ),
                    playheadColor: UIColor(
                        (editorInterfaceSettings.whiteModeEnabled
                            ? editorInterfaceSettings.palette.accentAlert
                            : editorInterfaceSettings.palette.destructiveAccent)
                            .opacity(0.96)
                    )
                )
                .frame(width: size.width, height: size.height)
                .allowsHitTesting(false)
            }
            // The global overview's one-finger drag keeps its direct frame
            // scrub below. A two-finger pinch shares the detailed lanes'
            // retained zoom/viewport owner, so a gesture beginning on empty
            // overview space changes the exact same frame-to-X transform.
            .timelineViewportGestures(
                zoomState: $zoomState,
                viewportState: $viewportState,
                viewportWidth: size.width,
                contentWidth: detailedViewportLayout.contentWidth,
                playheadContentX: detailedViewportLayout.playheadContentX,
                totalFrames: totalFrames,
                allowsPan: false,
                allowsPinch: true,
                isPlaying: isPlaying,
                surfaceRole: "subtitle_global_canvas",
                onUserNavigationStarted: onUserNavigationStarted
            )
            .modifier(
                GlobalCanvasScrubGestureModifier(
                    scrubGesture: scrubGesture(snapshot: snapshot, width: size.width),
                    tapGesture: tapGesture(snapshot: snapshot, size: size),
                    prefersHighPriorityGesture: prefersHighPriorityScrubGesture
                )
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(appUILocalization.text("Global canvas"))
            .accessibilityValue(accessibilityValue(snapshot))
            .accessibilityIdentifier("panel.global_canvas")
            .overlay(alignment: .topLeading) {
                Text(appUILocalization.text("Global canvas"))
                    .font(.system(size: 1, weight: .regular))
                    .foregroundStyle(Color.white.opacity(0.01))
                    .lineLimit(1)
                    .frame(width: 1, height: 1)
                    .clipped()
                    .accessibilityElement()
                    .accessibilityLabel(appUILocalization.text("Global canvas"))
                    .accessibilityValue(accessibilityValue(snapshot))
                    .accessibilityIdentifier("panel.global_canvas")
            }
        }
        .frame(minHeight: 28)
        .onChange(of: nleTimelineClips.count) { _, _ in
            // Progressive cut analysis publishes each completed clip immediately.
            // Follow that same frame in the global overview even when a stale
            // navigation-focus token still exists from an earlier editor action.
            nleClipMutationFocusFrame = videoState.currentFrame
        }
        .onChange(of: navigationFocusFrame) { _, _ in
            nleClipMutationFocusFrame = nil
        }
        .onReceive(playTimePublisher) { timeInfo in
            let frame = FrameClockSync.clampedFrame(timeInfo.currentFrame, totalFrames: max(totalFrames, 1))
            if livePlaybackFrame == frame {
                livePlaybackRefreshRevision &+= 1
                return
            }
            guard PlaybackTickLeafIsolationPolicy.isEnabled else {
                livePlaybackFrame = frame
                return
            }
            // The mini-map playhead marker only needs a body re-evaluation
            // when it moves by at least one device pixel.
            let bucket = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
                frame: frame,
                totalFrames: totalFrames,
                viewportWidth: playbackTickScratch.viewportWidth,
                displayScale: playbackTickScratch.displayScale
            )
            if bucket != playbackTickScratch.lastMarkerBucket || livePlaybackFrame == nil {
                playbackTickScratch.lastMarkerBucket = bucket
                livePlaybackFrame = frame
            }
        }
        .onChange(of: isPlaying) { _, playing in
            if !playing {
                livePlaybackFrame = nil
                playbackTickScratch.reset()
            }
        }
        .onChange(of: videoState.currentFrame) { _, newFrame in
            if !isPlaying {
                livePlaybackFrame = nil
            } else if livePlaybackFrame == nil {
                livePlaybackFrame = FrameClockSync.clampedFrame(newFrame, totalFrames: max(totalFrames, 1))
            }
        }
        .onChange(of: videoState.sourceName) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
        .onChange(of: totalFrames) { _, _ in
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
        .onDisappear {
            if isScrubGestureActive {
                PerformanceInteractionIntervalRecorder.shared.cancel(.scrub)
            }
            isScrubGestureActive = false
            livePlaybackFrame = nil
            playbackTickScratch.reset()
        }
    }

    private func updatePlaybackTickScratchViewport(width: CGFloat) {
        playbackTickScratch.viewportWidth = width
        playbackTickScratch.displayScale = displayScale
    }

    private func currentFrameForRendering(totalFrames: Int) -> Int {
        let frame = livePlaybackFrame ?? videoState.currentFrame
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }

    private func scrubGesture(snapshot: SubtitleGlobalCanvasSnapshot, width: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if !isScrubGestureActive {
                    isScrubGestureActive = true
                    PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                    onUserNavigationStarted()
                }
                navigate(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: false
                )
            }
            .onEnded { value in
                defer { PerformanceInteractionIntervalRecorder.shared.end(.scrub) }
                if !isScrubGestureActive {
                    PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                    onUserNavigationStarted()
                }
                navigate(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: true
                )
                isScrubGestureActive = false
            }
        )
    }

    private func tapGesture(
        snapshot: SubtitleGlobalCanvasSnapshot,
        size: CGSize
    ) -> AnyGesture<SpatialTapGesture.Value> {
        AnyGesture(
            SpatialTapGesture(coordinateSpace: .local)
                .onEnded { value in
                    onUserNavigationStarted()
                    if let marker = SubtitleGlobalCanvasMarkerHitPolicy.marker(
                        at: value.location,
                        canvasSize: size,
                        totalFrames: snapshot.totalFrames,
                        markers: timelineMarkers
                    ) {
                        onMarkerTap(marker)
                        return
                    }
                    navigate(
                        toViewportX: value.location.x,
                        snapshot: snapshot,
                        width: size.width,
                        finished: true
                    )
                }
        )
    }

    private func navigate(
        toViewportX x: CGFloat,
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat,
        finished: Bool
    ) {
        let targetFrame = snapshot.frame(atViewportX: x, width: width)
        let contentWidth = zoomState.contentWidth(fitting: width)
        if contentWidth > max(1, width) {
            viewportState.centerOnFrame(
                targetFrame,
                totalFrames: snapshot.totalFrames,
                viewportWidth: width,
                contentWidth: contentWidth
            )
        } else if !viewportState.isSettledAtFit {
            viewportState.resetToFit()
        }
        onScrubFrame(targetFrame, finished)
    }

    private func draw(snapshot: SubtitleGlobalCanvasSnapshot, in rect: CGRect, context: GraphicsContext) {
        guard rect.width > 0, rect.height > 0 else { return }

        let markerHeight = SubtitleGlobalCanvasMarkerHitPolicy.markerBandHeight(
            canvasHeight: rect.height
        )
        let laneTop = rect.minY + markerHeight + 1
        let laneHeight = max(1, (rect.height - markerHeight - 3) / 2)
        let silenceRect = CGRect(x: rect.minX, y: laneTop, width: rect.width, height: laneHeight)
        let subtitleRect = CGRect(x: rect.minX, y: laneTop + laneHeight + 1, width: rect.width, height: laneHeight)

        let isWhiteMode = editorInterfaceSettings.whiteModeEnabled
        let canvasBgColor = editorInterfaceSettings.palette.surfaceRecessed
        let markerBgColor = isWhiteMode ? Color.black.opacity(0.03) : Color.white.opacity(0.025)
        let silenceHue = editorInterfaceSettings.palette.accentSecondary
        let subtitleHue = editorInterfaceSettings.palette.accentPrimary
        let silenceBgColor = silenceHue.opacity(isWhiteMode ? 0.08 : 0.13)
        let subtitleBgColor = subtitleHue.opacity(isWhiteMode ? 0.08 : 0.13)
        let strokeColor = isWhiteMode ? Color.black.opacity(0.13) : Color.white.opacity(0.13)
        let outerStrokeColor = isWhiteMode ? Color.black.opacity(0.18) : Color.white.opacity(0.18)

        context.fill(Path(rect), with: .color(canvasBgColor))
        drawClipOverlays(
            snapshot.clipOverlays,
            in: CGRect(
                x: rect.minX,
                y: laneTop,
                width: rect.width,
                height: max(1, rect.maxY - laneTop)
            ),
            context: context
        )
        // Owner: an empty project must not paint colored lane bands. Each
        // lane's tinted track background appears only when that lane has
        // content — segments/markers then render on top of it, matching how
        // the subtitle and silence lanes were always meant to read.
        if !timelineMarkers.isEmpty {
            context.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: markerHeight)), with: .color(markerBgColor))
        }
        drawTimelineMarkers(
            in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: markerHeight),
            totalFrames: snapshot.totalFrames,
            context: context
        )
        if !snapshot.silenceSegments.isEmpty {
            context.fill(Path(silenceRect), with: .color(silenceBgColor))
        }
        if !snapshot.subtitleSegments.isEmpty {
            context.fill(Path(subtitleRect), with: .color(subtitleBgColor))
        }
        drawDivider(y: laneTop - 1, in: rect, strokeColor: strokeColor, context: context)
        drawDivider(y: subtitleRect.minY - 1, in: rect, strokeColor: strokeColor, context: context)
        drawSegments(
            snapshot.silenceSegments,
            laneRect: silenceRect,
            fill: silenceHue.opacity(isWhiteMode ? 0.28 : 0.36),
            stroke: silenceHue.opacity(isWhiteMode ? 0.52 : 0.62),
            context: context
        )
        drawSegments(
            snapshot.subtitleSegments,
            laneRect: subtitleRect,
            fill: subtitleHue.opacity(isWhiteMode ? 0.26 : 0.38),
            stroke: subtitleHue.opacity(isWhiteMode ? 0.72 : 0.76),
            context: context
        )
        context.stroke(Path(rect), with: .color(outerStrokeColor), lineWidth: 1)
    }

    /// Owner: bookmarks must read on the mini-map — red ticks in the empty
    /// band above the silence lane, at the marker's timeline fraction.
    private func drawTimelineMarkers(in bandRect: CGRect, totalFrames: Int, context: GraphicsContext) {
        guard totalFrames > 0, !timelineMarkers.isEmpty else { return }
        // Owner (07-18): the 4px tick was invisible on the wide mini-map.
        // Draw a high-contrast pole + a flag pennant so a marker reads like a
        // bookmark. A marker carrying a chapter title flies the accent color;
        // a memo-only marker uses the destructive (red) accent.
        let poleWidth: CGFloat = 2
        let flagWidth = max(7, min(11, bandRect.height * 0.7))
        let flagHeight = max(5, bandRect.height * 0.42)
        let redAccent = editorInterfaceSettings.palette.destructiveAccent
        let chapterAccent = editorInterfaceSettings.palette.accentPrimary
        let transform = TimelineFrameXTransform(
            contentWidth: bandRect.width,
            totalFrames: totalFrames
        )
        for marker in timelineMarkers {
            guard marker.frame >= 0, marker.frame <= totalFrames else { continue }
            let rawX = bandRect.minX + transform.contentX(forFrame: marker.frame)
            let x = min(max(bandRect.minX + poleWidth / 2, rawX), bandRect.maxX - poleWidth / 2 - flagWidth)
            let color = marker.hasChapterTitle ? chapterAccent : redAccent
            // Pole: full band height.
            let pole = CGRect(
                x: x - poleWidth / 2,
                y: bandRect.minY + 1,
                width: poleWidth,
                height: max(1, bandRect.height - 2)
            )
            context.fill(Path(pole), with: .color(color))
            // Flag pennant at the top, pointing right.
            var flag = Path()
            let topY = bandRect.minY + 1.5
            flag.move(to: CGPoint(x: x + poleWidth / 2, y: topY))
            flag.addLine(to: CGPoint(x: x + poleWidth / 2 + flagWidth, y: topY + flagHeight / 2))
            flag.addLine(to: CGPoint(x: x + poleWidth / 2, y: topY + flagHeight))
            flag.closeSubpath()
            context.fill(flag, with: .color(color))
        }
    }

    private func drawClipOverlays(
        _ clipOverlays: [SubtitleGlobalCanvasClipOverlay],
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard clipOverlays.count > 1, rect.width > 0, rect.height > 0 else { return }
        for clipOverlay in clipOverlays {
            guard clipOverlay.isSelected else { continue }
            let startX = rect.minX + rect.width * CGFloat(clipOverlay.startFraction)
            let endX = rect.minX + rect.width * CGFloat(clipOverlay.endFraction)
            let width = max(1, endX - startX)
            let overlayRect = CGRect(
                x: startX,
                y: rect.minY,
                width: min(width, max(1, rect.maxX - startX)),
                height: rect.height
            )
            let fill = Color.white.opacity(0.24)
            context.fill(Path(overlayRect), with: .color(fill))
        }
    }

    private func drawSegments(
        _ segments: [SubtitleGlobalCanvasSegment],
        laneRect: CGRect,
        fill: Color,
        stroke: Color,
        context: GraphicsContext
    ) {
        var regularFillPath = Path()
        var regularStrokePath = Path()
        var overlapFillPath = Path()
        var overlapStrokePath = Path()
        var hasRegularFill = false
        var hasRegularStroke = false
        var hasOverlapFill = false
        var hasOverlapStroke = false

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

            if segment.isOverlapping {
                overlapFillPath.addRect(rect)
                hasOverlapFill = true
                if rect.width > 1 {
                    overlapStrokePath.addRect(rect)
                    hasOverlapStroke = true
                }
            } else {
                regularFillPath.addRect(rect)
                hasRegularFill = true
                if rect.width > 1 {
                    regularStrokePath.addRect(rect)
                    hasRegularStroke = true
                }
            }
        }

        if hasRegularFill {
            context.fill(regularFillPath, with: .color(fill))
        }
        if hasRegularStroke {
            context.stroke(regularStrokePath, with: .color(stroke), lineWidth: 1)
        }
        if hasOverlapFill {
            context.fill(overlapFillPath, with: .color(overlapFill))
        }
        if hasOverlapStroke {
            context.stroke(overlapStrokePath, with: .color(overlapStroke), lineWidth: 1.4)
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
            : editorInterfaceSettings.palette.destructiveAccent)
        .opacity(0.48)
    }

    private var overlapStroke: Color {
        (editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentAlert
            : editorInterfaceSettings.palette.accentAlert)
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
                    : editorInterfaceSettings.palette.destructiveAccent)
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
}

private struct SubtitleGlobalCanvasViewportOverlay: UIViewRepresentable {
    let viewportStartFraction: Double
    let viewportEndFraction: Double
    let playheadFraction: Double
    let showsPlayhead: Bool
    let isPinchInteractionActive: Bool
    let viewportColor: UIColor
    let playheadColor: UIColor

    func makeUIView(context: Context) -> SubtitleGlobalCanvasViewportOverlayView {
        let view = SubtitleGlobalCanvasViewportOverlayView()
        TimelinePinchSurfaceCoordinator.shared.registerOverlay(view)
        return view
    }

    func updateUIView(
        _ view: SubtitleGlobalCanvasViewportOverlayView,
        context: Context
    ) {
        view.update(
            viewportStartFraction: viewportStartFraction,
            viewportEndFraction: viewportEndFraction,
            playheadFraction: playheadFraction,
            showsPlayhead: showsPlayhead,
            isPinchInteractionActive: isPinchInteractionActive,
            viewportColor: viewportColor,
            playheadColor: playheadColor
        )
    }

    static func dismantleUIView(
        _ view: SubtitleGlobalCanvasViewportOverlayView,
        coordinator: ()
    ) {
        TimelinePinchSurfaceCoordinator.shared.unregisterOverlay(view)
    }
}

@MainActor
private final class SubtitleGlobalCanvasViewportOverlayView: UIView,
    TimelinePinchDynamicOverlayParticipant {
    private let viewportLayer = CAShapeLayer()
    private let playheadLayer = CAShapeLayer()
    private var viewportStartFraction = 0.0
    private var viewportEndFraction = 1.0
    private var playheadFraction = 0.0
    private var showsPlayhead = false
    private var isPinchInteractionActive = false
    private var appliedPinchScaleX: CGFloat = 1

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        viewportLayer.fillColor = nil
        viewportLayer.lineWidth = 2
        playheadLayer.fillColor = nil
        playheadLayer.lineWidth = 1.5
        for shapeLayer in [viewportLayer, playheadLayer] {
            shapeLayer.actions = [
                "path": NSNull(),
                "position": NSNull(),
                "bounds": NSNull(),
                "strokeColor": NSNull(),
                "hidden": NSNull()
            ]
            layer.addSublayer(shapeLayer)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updatePaths()
    }

    func update(
        viewportStartFraction: Double,
        viewportEndFraction: Double,
        playheadFraction: Double,
        showsPlayhead: Bool,
        isPinchInteractionActive: Bool,
        viewportColor: UIColor,
        playheadColor: UIColor
    ) {
        if !TimelinePinchSurfaceCoordinator.shared.isAcceptingPinchInput {
            self.viewportStartFraction = min(1, max(0, viewportStartFraction))
            self.viewportEndFraction = min(
                1,
                max(self.viewportStartFraction, viewportEndFraction)
            )
            self.playheadFraction = min(1, max(0, playheadFraction))
            self.showsPlayhead = showsPlayhead
            self.isPinchInteractionActive = isPinchInteractionActive
            if !isPinchInteractionActive {
                appliedPinchScaleX = 1
            }
        }
        viewportLayer.strokeColor = viewportColor.cgColor
        playheadLayer.strokeColor = playheadColor.cgColor
        updatePaths()
    }

    var timelinePinchOverlayRole: String {
        "global_canvas_viewport"
    }

    func applyTimelinePinchOverlay(scaleX: CGFloat) {
        isPinchInteractionActive = true
        appliedPinchScaleX =
            TimelinePinchLayerTransformPolicy.clampedScaleX(scaleX)
        updatePaths()
    }

    func resetTimelinePinchOverlay() {
        isPinchInteractionActive = false
        appliedPinchScaleX = 1
        updatePaths()
    }

    private func updatePaths() {
        guard bounds.width > 0, bounds.height > 0 else { return }
        let scaleX = isPinchInteractionActive ? appliedPinchScaleX : 1
        let projectedRange =
            TimelinePinchGlobalViewportProjectionPolicy.projectedRange(
                baseStart: viewportStartFraction,
                baseEnd: viewportEndFraction,
                anchor: playheadFraction,
                scaleX: scaleX
            )
        let startFraction = projectedRange.start
        let endFraction = projectedRange.end
        let startX = bounds.minX + bounds.width * CGFloat(startFraction)
        let endX = bounds.minX + bounds.width * CGFloat(endFraction)
        var viewportRect = CGRect(
            x: startX,
            y: bounds.minY + 2,
            width: max(2, endX - startX),
            height: max(1, bounds.height - 5)
        )
        if viewportRect.width > 4 {
            viewportRect = viewportRect
                .insetBy(dx: 1, dy: 0)
                .intersection(bounds)
        }
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        viewportLayer.frame = bounds
        viewportLayer.path = UIBezierPath(rect: viewportRect).cgPath
        playheadLayer.frame = bounds
        playheadLayer.isHidden = !showsPlayhead
        if showsPlayhead, viewportRect.width > 0, viewportRect.height > 0 {
            let span = max(0.000_1, endFraction - startFraction)
            let relative = max(
                0,
                min(1, (playheadFraction - startFraction) / span)
            )
            let playheadX = viewportRect.minX
                + viewportRect.width * CGFloat(relative)
            let path = UIBezierPath()
            path.move(to: CGPoint(x: playheadX, y: viewportRect.minY))
            path.addLine(to: CGPoint(x: playheadX, y: viewportRect.maxY))
            playheadLayer.path = path.cgPath
        } else {
            playheadLayer.path = nil
        }
        if ownsTransaction {
            CATransaction.commit()
        }
    }
}

private struct GlobalCanvasScrubGestureModifier: ViewModifier {
    let scrubGesture: AnyGesture<DragGesture.Value>
    let tapGesture: AnyGesture<SpatialTapGesture.Value>
    let prefersHighPriorityGesture: Bool

    func body(content: Content) -> some View {
        if prefersHighPriorityGesture {
            content
                .contentShape(Rectangle())
                .highPriorityGesture(scrubGesture)
                .highPriorityGesture(tapGesture)
        } else {
            content
                .contentShape(Rectangle())
                .gesture(scrubGesture)
                .gesture(tapGesture)
        }
    }
}
