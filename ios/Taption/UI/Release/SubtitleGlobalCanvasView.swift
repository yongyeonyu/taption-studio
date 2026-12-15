import Combine
import QuartzCore
import SwiftUI
import TaptionCoreEngine
import UIKit

nonisolated enum SubtitleGlobalCanvasMarkerHitPolicy {
    static let horizontalHitRadius = GlobalCanvasMarkerHitPolicy.horizontalHitRadius

    static func markerBandHeight(canvasHeight: CGFloat) -> CGFloat {
        GlobalCanvasMarkerHitPolicy.markerBandHeight(canvasHeight: canvasHeight)
    }

    static func marker(
        at location: CGPoint,
        canvasSize: CGSize,
        totalFrames: Int,
        markers: [TimelineMarker]
    ) -> TimelineMarker? {
        guard let frame = GlobalCanvasMarkerHitPolicy.nearestMarkerFrame(
            at: location,
            canvasSize: canvasSize,
            totalFrames: totalFrames,
            markerFrames: markers.map(\.frame)
        ) else { return nil }
        return markers.first { $0.frame == frame }
    }
}

struct SubtitleGlobalCanvasView: View, Equatable {
    let subtitles: [SubtitleSegment]
    let subtitlesRevision: Int
    let accentTheme: EditorAccentTheme
    let paletteIdentity: String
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
    var timelineFillerState: TaptionTimelineFillerState = .empty
    var selectedNLEClipID: String?
    var timelineMarkers: [TimelineMarker] = []
    var onMarkerTap: (TimelineMarker) -> Void = { _ in }
    var showsPlayheadIndicator = true
    var prefersHighPriorityScrubGesture = true
    /// EMOSEG1213: height of the emoticon lane at the bottom of the box. The
    /// marker, silence and subtitle lanes keep the space above it; the
    /// visible-window box, the playhead line, the outer border and the scrub
    /// cover the whole height, the lane included. 0 = no lane.
    var emoticonLaneHeight: CGFloat = 0
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: (Int, Bool) -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.displayScale) private var displayScale
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.decorEmoticonCanvas) private var decorEmoticonCanvas
    @State private var isScrubGestureActive = false
    @State private var scrubAnchor: (frame: Int, point: CGPoint)?
    @State private var scrubRecognizerSampleCount = 0
    @State private var livePlaybackFrame: Int?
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
            lhs.paletteIdentity == rhs.paletteIdentity &&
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
            lhs.timelineFillerState == rhs.timelineFillerState &&
            lhs.selectedNLEClipID == rhs.selectedNLEClipID &&
            lhs.timelineMarkers == rhs.timelineMarkers &&
            lhs.showsPlayheadIndicator == rhs.showsPlayheadIndicator &&
            lhs.prefersHighPriorityScrubGesture == rhs.prefersHighPriorityScrubGesture &&
            lhs.emoticonLaneHeight == rhs.emoticonLaneHeight
    }

    /// The emoticon lane never takes more than a third of the box, so the
    /// marker, silence and subtitle lanes stay readable.
    nonisolated static func resolvedEmoticonLaneHeight(_ requested: CGFloat, boxHeight: CGFloat) -> CGFloat {
        guard requested > 0, boxHeight > 0 else { return 0 }
        return min(requested, (boxHeight / 3).rounded(.down))
    }

    var body: some View {
        GeometryReader { proxy in
            let size = CGSize(width: max(1, proxy.size.width), height: max(1, proxy.size.height))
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

            let laneHeight = Self.resolvedEmoticonLaneHeight(emoticonLaneHeight, boxHeight: size.height)
            let lanesSize = CGSize(width: size.width, height: max(1, size.height - laneHeight))
            ZStack(alignment: .topLeading) {
                Canvas(rendersAsynchronously: false) { context, canvasSize in
                    if laneHeight > 0 {
                        // One box: the background runs under the emoticon lane.
                        context.fill(
                            Path(CGRect(origin: .zero, size: canvasSize)),
                            with: .color(editorInterfaceSettings.palette.globalCanvasBackground)
                        )
                    }
                    draw(
                        snapshot: snapshot,
                        in: CGRect(origin: .zero, size: CGSize(
                            width: canvasSize.width,
                            height: max(1, canvasSize.height - laneHeight)
                        )),
                        context: context
                    )
                    if laneHeight > 0 {
                        let usesLightCanvas = editorInterfaceSettings.palette.globalCanvasUsesLightAppearance
                        let dividerY = max(1, canvasSize.height - laneHeight)
                        var divider = Path()
                        divider.move(to: CGPoint(x: 0, y: dividerY))
                        divider.addLine(to: CGPoint(x: canvasSize.width, y: dividerY))
                        context.stroke(
                            divider,
                            with: .color(usesLightCanvas ? Color.black.opacity(0.10) : Color.white.opacity(0.10)),
                            lineWidth: 0.5
                        )
                        context.stroke(
                            Path(CGRect(origin: .zero, size: canvasSize)),
                            with: .color(usesLightCanvas ? Color.black.opacity(0.14) : Color.white.opacity(0.14)),
                            lineWidth: 0.75
                        )
                    }
                }
                .allowsHitTesting(false)

                if laneHeight > 0, let decorEmoticonCanvas {
                    DecorEmoticonOverviewLaneView(
                        environment: decorEmoticonCanvas,
                        totalFrames: snapshot.totalFrames
                    )
                    .frame(width: size.width, height: max(1, laneHeight - 2))
                    .offset(y: lanesSize.height)
                    .allowsHitTesting(false)
                }

                // IMPORTANT!! The global overview is part of the same live
                // pinch contract. Its viewport/playhead chrome is a tiny
                // retained CAShapeLayer overlay updated by the shared pinch
                // callback, while the hundreds of static mini-map segments
                // remain untouched.
                // Contract 15: the overlay is handed project frames, never
                // normalized fractions. It is the only surface that paints the
                // visible-window box (15-1) and the playhead line (15-2).
                SubtitleGlobalCanvasViewportOverlay(
                    totalFrames: snapshot.totalFrames,
                    viewportStartFrame: snapshot.viewportStartFrame,
                    viewportEndFrame: snapshot.viewportEndFrame,
                    playheadFrame: snapshot.playheadFrame,
                    showsPlayhead: showsPlayheadIndicator,
                    isPinchInteractionActive: zoomState.isPinchInteractionActive,
                    viewportColor: UIColor(
                        editorInterfaceSettings.palette.globalCanvasViewportAccent
                    ),
                    playheadColor: UIColor(
                        editorInterfaceSettings.palette.globalCanvasPlayheadAccent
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
                    scrubGesture: scrubGesture(
                        snapshot: snapshot,
                        width: size.width
                    ),
                    // Markers live in the top band of the lanes above the
                    // emoticon lane, so their hit test keeps that size.
                    tapGesture: tapGesture(snapshot: snapshot, size: lanesSize),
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
            guard livePlaybackFrame != frame else { return }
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

    private func scrubGesture(
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat
    ) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                if scrubAnchor == nil {
                    scrubAnchor = (
                        frame: snapshot.playheadFrame,
                        point: value.startLocation
                    )
                    scrubRecognizerSampleCount = 0
                }
                scrubRecognizerSampleCount += 1
                guard value.translation != .zero else { return }
                if !isScrubGestureActive {
                    isScrubGestureActive = true
                    PerformanceInteractionIntervalRecorder.shared.begin(.scrub)
                    onUserNavigationStarted()
                }
                navigateDrag(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: false
                )
            }
            .onEnded { value in
                defer {
                    if isScrubGestureActive {
                        PerformanceInteractionIntervalRecorder.shared.end(.scrub)
                    }
                    isScrubGestureActive = false
                    scrubAnchor = nil
                    scrubRecognizerSampleCount = 0
                }
                guard isScrubGestureActive else { return }
                scrubRecognizerSampleCount += 1
                let targetFrame = navigateDrag(
                    toViewportX: value.location.x,
                    snapshot: snapshot,
                    width: width,
                    finished: true
                )
                recordUpperNavigationDragSummary(
                    targetFrame: targetFrame,
                    location: value.location,
                    phase: "ended"
                )
            }
        )
    }

    @discardableResult
    private func navigateDrag(
        toViewportX x: CGFloat,
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat,
        finished: Bool
    ) -> Int {
        // The global canvas represents the complete project duration. Its
        // one-finger drag is therefore position-based: the frame under the
        // current fingertip is the frame shown by every synchronized surface.
        navigate(
            toViewportX: x,
            snapshot: snapshot,
            width: width,
            finished: finished
        )
    }

    private func recordUpperNavigationDragSummary(
        targetFrame: Int,
        location: CGPoint,
        phase: String
    ) {
        guard let scrubAnchor else { return }
        AutomationLogger.shared.log(
            "timeline_upper_navigation_drag_summary",
            fields: [
                "surface_role": .string("subtitle_global_canvas"),
                "recognizer_phase": .string(phase),
                "recognizer_samples": .int(scrubRecognizerSampleCount),
                "point_delta_x": .double(
                    Double(location.x - scrubAnchor.point.x)
                ),
                "point_delta_y": .double(
                    Double(location.y - scrubAnchor.point.y)
                ),
                "anchor_frame": .int(scrubAnchor.frame),
                "target_frame": .int(targetFrame),
                "target_frame_delta": .int(targetFrame - scrubAnchor.frame),
                "finger_x": .double(Double(location.x)),
                "frame_mapping": .string("overview_absolute_location"),
                "callback_source": .string(
                    "scrubTrackpadPlayheadTimelineNavigation"
                ),
                "input_source": .string("global_canvas"),
                "uses_overview_seek_throttle": .bool(false)
            ]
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

    @discardableResult
    private func navigate(
        toViewportX x: CGFloat,
        snapshot: SubtitleGlobalCanvasSnapshot,
        width: CGFloat,
        finished: Bool
    ) -> Int {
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
        return targetFrame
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

        let palette = editorInterfaceSettings.palette
        let usesLightCanvas = palette.globalCanvasUsesLightAppearance
        let canvasBackground = palette.globalCanvasBackground
        let silenceHue = palette.globalCanvasSilenceAccent
        let subtitleHue = palette.globalCanvasSubtitleAccent
        let silenceBgColor = silenceHue.opacity(usesLightCanvas ? 0.08 : 0.13)
        let subtitleBgColor = subtitleHue.opacity(usesLightCanvas ? 0.08 : 0.13)
        let strokeColor = usesLightCanvas ? Color.black.opacity(0.13) : Color.white.opacity(0.13)
        let outerStrokeColor = usesLightCanvas ? Color.black.opacity(0.18) : Color.white.opacity(0.18)

        context.fill(Path(rect), with: .color(canvasBackground))
        drawClipSegments(
            snapshot.clipOverlays,
            in: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: markerHeight),
            usesLightCanvas: usesLightCanvas,
            context: context
        )
        drawTimelineFillers(
            timelineFillerState.clips,
            in: CGRect(
                x: rect.minX,
                y: rect.minY,
                width: rect.width,
                height: markerHeight
            ),
            totalFrames: snapshot.totalFrames,
            context: context
        )
        // Owner: an empty project must not paint colored lane bands. Each
        // lane's tinted track background appears only when that lane has
        // content — segments/markers then render on top of it, matching how
        // the subtitle and silence lanes were always meant to read.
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
            fill: silenceHue.opacity(usesLightCanvas ? 0.28 : 0.36),
            stroke: silenceHue.opacity(usesLightCanvas ? 0.52 : 0.62),
            context: context
        )
        drawSegments(
            snapshot.subtitleSegments,
            laneRect: subtitleRect,
            fill: subtitleHue.opacity(usesLightCanvas ? 0.26 : 0.38),
            stroke: subtitleHue.opacity(usesLightCanvas ? 0.72 : 0.76),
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
        // bookmark. The palette maps the marker's trimmed chapter/memo content
        // to one shared semantic color across all marker surfaces.
        let poleWidth: CGFloat = 2
        let flagWidth = max(7, min(11, bandRect.height * 0.7))
        let flagHeight = max(5, bandRect.height * 0.42)
        let transform = TimelineFrameXTransform(
            contentWidth: bandRect.width,
            totalFrames: totalFrames
        )
        for marker in timelineMarkers {
            guard marker.frame >= 0, marker.frame <= totalFrames else { continue }
            let rawX = bandRect.minX + transform.contentX(forFrame: marker.frame)
            let x = min(max(bandRect.minX + poleWidth / 2, rawX), bandRect.maxX - poleWidth / 2 - flagWidth)
            let color = editorInterfaceSettings.palette.markerFlagAccent(
                for: marker.contentKind
            )
            // Pole: full band height.
            let pole = CGRect(
                x: x - poleWidth / 2,
                y: bandRect.minY + 1,
                width: poleWidth,
                height: max(1, bandRect.height - 2)
            )
            context.fill(Path(pole), with: .color(color))
            // Flag pennant at the top, pointing right. WCAG 1.4.1 (UXD015H
            // cue 5): its shape and a memo dot carry the kind without colour,
            // from the same policy as the retained clip-lane marker.
            let topY = bandRect.minY + 1.5
            let pennantRect = CGRect(
                x: x + poleWidth / 2,
                y: topY,
                width: flagWidth,
                height: flagHeight
            )
            context.fill(
                Path(TimelineMarkerKindCuePolicy.pennantPath(
                    for: marker.contentKind,
                    in: pennantRect
                )),
                with: .color(color)
            )
            if let dotRect = TimelineMarkerKindCuePolicy.memoDotRect(
                for: marker.contentKind,
                belowPennant: pennantRect,
                diameter: max(2, min(4, flagHeight * 0.6))
            ), dotRect.maxY <= bandRect.maxY {
                context.fill(Path(ellipseIn: dotRect), with: .color(color))
            }
        }
    }

    private func drawClipSegments(
        _ clipOverlays: [SubtitleGlobalCanvasClipOverlay],
        in rect: CGRect,
        usesLightCanvas: Bool,
        context: GraphicsContext
    ) {
        guard !clipOverlays.isEmpty, rect.width > 0, rect.height > 0 else { return }
        let hue = editorInterfaceSettings.palette.globalCanvasClipAccent
        context.fill(
            Path(rect.insetBy(dx: 0, dy: 1)),
            with: .color(hue.opacity(usesLightCanvas ? 0.08 : 0.12))
        )
        for clipOverlay in clipOverlays {
            let startX = rect.minX + rect.width * CGFloat(clipOverlay.startFraction)
            let endX = rect.minX + rect.width * CGFloat(clipOverlay.endFraction)
            let width = max(1, endX - startX)
            let overlayRect = CGRect(
                x: startX,
                y: rect.minY + 2,
                width: min(width, max(1, rect.maxX - startX)),
                height: max(1, rect.height - 4)
            )
            context.fill(
                Path(overlayRect),
                with: .color(hue.opacity(
                    clipOverlay.isSelected
                        ? (usesLightCanvas ? 0.48 : 0.58)
                        : (usesLightCanvas ? 0.18 : 0.24)
                ))
            )
            if overlayRect.width > 1 {
                context.stroke(
                    Path(overlayRect),
                    with: .color(hue.opacity(clipOverlay.isSelected ? 0.92 : 0.50)),
                    lineWidth: clipOverlay.isSelected ? 1.5 : 1
                )
            }
        }
    }

    private func drawTimelineFillers(
        _ fillers: [TaptionTimelineFillerClip],
        in rect: CGRect,
        totalFrames: Int,
        context: GraphicsContext
    ) {
        guard totalFrames > 0, rect.width > 0, rect.height > 0 else { return }
        let transform = TimelineFrameXTransform(
            contentWidth: rect.width,
            totalFrames: totalFrames
        )
        for filler in fillers {
            let startX = rect.minX + transform.contentX(
                forFrame: filler.startFrame
            )
            let endX = rect.minX + transform.contentX(
                forFrame: filler.endFrame
            )
            let fillerRect = CGRect(
                x: startX,
                y: rect.minY + 2,
                width: max(1, min(rect.maxX, endX) - startX),
                height: max(1, rect.height - 4)
            )
            context.fill(Path(fillerRect), with: .color(.black))
            context.stroke(
                Path(fillerRect),
                with: .color(.white.opacity(0.42)),
                lineWidth: 1
            )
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

}

private struct SubtitleGlobalCanvasViewportOverlay: UIViewRepresentable {
    let totalFrames: Int
    let viewportStartFrame: Int
    let viewportEndFrame: Int
    let playheadFrame: Int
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
            totalFrames: totalFrames,
            viewportStartFrame: viewportStartFrame,
            viewportEndFrame: viewportEndFrame,
            playheadFrame: playheadFrame,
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
    private let viewportMinimumWidthIndicatorLayer = CAShapeLayer()
    private let viewportLayer = CAShapeLayer()
    private let playheadLayer = CAShapeLayer()
    private var totalFrames = 1
    private var viewportStartFrame = 0
    private var viewportEndFrame = 1
    private var playheadFrame = 0
    private var showsPlayhead = false
    private var isPinchInteractionActive = false
    private var appliedPinchScaleX: CGFloat = 1
    private var lastFrameSyncDiagnosticAt: Double?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        viewportMinimumWidthIndicatorLayer.fillColor = nil
        viewportMinimumWidthIndicatorLayer.lineCap = .butt
        viewportLayer.fillColor = nil
        viewportLayer.lineCap = .butt
        viewportLayer.lineJoin = .miter
        playheadLayer.fillColor = nil
        playheadLayer.lineWidth =
            SubtitleGlobalCanvasFrameGeometry.playheadLineWidth
        for shapeLayer in [
            viewportMinimumWidthIndicatorLayer,
            viewportLayer,
            playheadLayer
        ] {
            shapeLayer.actions = [
                "path": NSNull(),
                "position": NSNull(),
                "bounds": NSNull(),
                "lineWidth": NSNull(),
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
        totalFrames: Int,
        viewportStartFrame: Int,
        viewportEndFrame: Int,
        playheadFrame: Int,
        showsPlayhead: Bool,
        isPinchInteractionActive: Bool,
        viewportColor: UIColor,
        playheadColor: UIColor
    ) {
        if !TimelinePinchSurfaceCoordinator.shared.isAcceptingPinchInput {
            let resolvedTotalFrames = max(1, totalFrames)
            self.totalFrames = resolvedTotalFrames
            self.viewportStartFrame = FrameClockSync.clampedFrame(
                viewportStartFrame,
                totalFrames: resolvedTotalFrames
            )
            self.viewportEndFrame = max(
                self.viewportStartFrame,
                FrameClockSync.clampedFrame(
                    viewportEndFrame,
                    totalFrames: resolvedTotalFrames
                )
            )
            self.playheadFrame = FrameClockSync.clampedFrame(
                playheadFrame,
                totalFrames: resolvedTotalFrames
            )
            self.showsPlayhead = showsPlayhead
            self.isPinchInteractionActive = isPinchInteractionActive
            if !isPinchInteractionActive {
                appliedPinchScaleX = 1
            }
        }
        viewportMinimumWidthIndicatorLayer.strokeColor = viewportColor.cgColor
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
        // A live pinch previews a scale before the model commits it. The
        // projection policy is defined on unit ranges, so the published frames
        // are converted out and straight back through the shared transform; at
        // scale 1 this is an exact identity, so a resting overview never leaves
        // the frame domain.
        let scaleX = isPinchInteractionActive ? appliedPinchScaleX : 1
        let projectedRange =
            TimelinePinchGlobalViewportProjectionPolicy.projectedRange(
                baseStart: SubtitleGlobalCanvasFrameGeometry.unitPosition(
                    forFrame: viewportStartFrame,
                    totalFrames: totalFrames
                ),
                baseEnd: SubtitleGlobalCanvasFrameGeometry.unitPosition(
                    forFrame: viewportEndFrame,
                    totalFrames: totalFrames
                ),
                anchor: SubtitleGlobalCanvasFrameGeometry.unitPosition(
                    forFrame: playheadFrame,
                    totalFrames: totalFrames
                ),
                scaleX: scaleX
            )
        let projectedStartFrame = SubtitleGlobalCanvasFrameGeometry.frame(
            atUnitPosition: projectedRange.start,
            totalFrames: totalFrames
        )
        let projectedEndFrame = max(
            projectedStartFrame,
            SubtitleGlobalCanvasFrameGeometry.frame(
                atUnitPosition: projectedRange.end,
                totalFrames: totalFrames
            )
        )
        let box = SubtitleGlobalCanvasFrameGeometry.viewportBox(
            startFrame: projectedStartFrame,
            endFrame: projectedEndFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )
        let viewportRect = box.pathRect
        let ownsTransaction = !TimelinePinchSurfaceCoordinator.shared
            .isApplyingCoordinatedLayerTransaction
        if ownsTransaction {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
        }
        let endpointStrokeWidth = min(
            SubtitleGlobalCanvasFrameGeometry.viewportBoxLineWidth,
            max(0, box.baseMaxX - box.baseMinX)
        )
        viewportLayer.frame = bounds
        viewportLayer.lineWidth = endpointStrokeWidth
        if endpointStrokeWidth > 0 {
            if viewportRect.width > 0 {
                viewportLayer.path = UIBezierPath(rect: viewportRect).cgPath
            } else {
                let path = UIBezierPath()
                path.move(to: CGPoint(x: viewportRect.midX, y: viewportRect.minY))
                path.addLine(to: CGPoint(x: viewportRect.midX, y: viewportRect.maxY))
                viewportLayer.path = path.cgPath
            }
        } else {
            viewportLayer.path = nil
        }
        viewportMinimumWidthIndicatorLayer.frame = bounds
        if box.isMinimumWidthClamped {
            let indicatorWidth = min(
                SubtitleGlobalCanvasFrameGeometry.minimumViewportBoxWidth,
                bounds.width
            )
            let indicatorHalfWidth = indicatorWidth / 2
            let indicatorCenterX = min(
                max(
                    bounds.minX + indicatorHalfWidth,
                    (box.baseMinX + box.baseMaxX) / 2
                ),
                bounds.maxX - indicatorHalfWidth
            )
            let indicatorPath = UIBezierPath()
            indicatorPath.move(
                to: CGPoint(x: indicatorCenterX, y: viewportRect.minY)
            )
            indicatorPath.addLine(
                to: CGPoint(x: indicatorCenterX, y: viewportRect.maxY)
            )
            viewportMinimumWidthIndicatorLayer.lineWidth = indicatorWidth
            viewportMinimumWidthIndicatorLayer.path = indicatorPath.cgPath
            viewportMinimumWidthIndicatorLayer.isHidden = false
        } else {
            viewportMinimumWidthIndicatorLayer.path = nil
            viewportMinimumWidthIndicatorLayer.isHidden = true
        }
        playheadLayer.frame = bounds
        playheadLayer.isHidden = !showsPlayhead
        var drawnPlayheadX: CGFloat?
        if showsPlayhead, viewportRect.height > 0 {
            // Contract 15-2: the red line is positioned by the playhead frame
            // alone. It must not inherit the box's minimum-width clamp or its
            // inward stroke alignment.
            let playheadX = SubtitleGlobalCanvasFrameGeometry.playheadX(
                playheadFrame: playheadFrame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            )
            drawnPlayheadX = playheadX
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
        logFrameSyncDiagnosticIfNeeded(
            box: box,
            projectedStartFrame: projectedStartFrame,
            projectedEndFrame: projectedEndFrame,
            drawnPlayheadX: drawnPlayheadX
        )
    }

    /// Contract 15 verification. Both painted surfaces are round-tripped back
    /// into the frame domain and compared with the frames the snapshot
    /// published, so a future regression that reintroduces fraction arithmetic
    /// shows up as a non-zero delta instead of an invisible sub-second slip.
    private func logFrameSyncDiagnosticIfNeeded(
        box: SubtitleGlobalCanvasFrameGeometry.ViewportBox,
        projectedStartFrame: Int,
        projectedEndFrame: Int,
        drawnPlayheadX: CGFloat?
    ) {
        let playheadDelta = drawnPlayheadX.map {
            SubtitleGlobalCanvasFrameGeometry.playheadDeltaFrames(
                drawnX: $0,
                playheadFrame: playheadFrame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            )
        } ?? 0
        let boxDelta = SubtitleGlobalCanvasFrameGeometry.viewportBoxDeltaFrames(
            box: box,
            startFrame: projectedStartFrame,
            endFrame: projectedEndFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )
        let isViolation = playheadDelta != 0 || boxDelta != 0
        let now = CACurrentMediaTime()
        guard SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
            isViolation: isViolation,
            now: now,
            lastLoggedAt: lastFrameSyncDiagnosticAt
        ) else {
            return
        }
        lastFrameSyncDiagnosticAt = now
        AutomationLogger.shared.log(
            "global_canvas_frame_sync",
            fields: [
                "surface_role": .string("global_canvas_viewport"),
                "total_frames": .int(totalFrames),
                "truth_frame": .int(playheadFrame),
                "global_playhead_frame": .int(
                    drawnPlayheadX.map {
                        SubtitleGlobalCanvasFrameGeometry.frame(
                            atCanvasX: $0 - bounds.minX,
                            canvasWidth: bounds.width,
                            totalFrames: totalFrames
                        )
                    } ?? playheadFrame
                ),
                "global_playhead_delta": .int(playheadDelta),
                "global_viewport_box_start_frame": .int(
                    SubtitleGlobalCanvasFrameGeometry.frame(
                        atCanvasX: box.paintedMinX - bounds.minX,
                        canvasWidth: bounds.width,
                        totalFrames: totalFrames
                    )
                ),
                "global_viewport_box_end_frame": .int(
                    SubtitleGlobalCanvasFrameGeometry.frame(
                        atCanvasX: box.paintedMaxX - bounds.minX,
                        canvasWidth: bounds.width,
                        totalFrames: totalFrames
                    )
                ),
                "viewport_window_start_frame": .int(projectedStartFrame),
                "viewport_window_end_frame": .int(projectedEndFrame),
                "global_viewport_box_delta": .int(boxDelta),
                "box_min_width_clamped": .bool(box.isMinimumWidthClamped),
                "playhead_visible": .bool(drawnPlayheadX != nil),
                "pinch_active": .bool(isPinchInteractionActive),
                "canvas_width": .double(Double(bounds.width)),
                "status": .string(isViolation ? "contract_15_violation" : "ok")
            ]
        )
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
