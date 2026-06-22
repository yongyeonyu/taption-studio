import Combine
import SwiftUI
import UIKit
import QuartzCore

struct TimelineViewportLayout: Equatable, Sendable {
    let viewportWidth: CGFloat
    let contentWidth: CGFloat
    let contentOffsetX: CGFloat
    let playheadContentX: CGFloat
    let playheadScreenX: CGFloat
    let isPlayheadVisible: Bool

    static func make(
        viewportWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState = TimelineViewportState(),
        followsPlaybackCentered: Bool = false
    ) -> TimelineViewportLayout {
        make(
            viewportWidth: viewportWidth,
            playheadFrame: Double(currentFrame),
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: followsPlaybackCentered
        )
    }

    static func make(
        viewportWidth: CGFloat,
        playheadFrame: Double,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState = TimelineViewportState(),
        followsPlaybackCentered: Bool = false
    ) -> TimelineViewportLayout {
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedTotalFrames = max(1, totalFrames)
        let contentWidth = zoomState.contentWidth(fitting: resolvedViewportWidth)
        let finiteFrame = playheadFrame.isFinite ? playheadFrame : 0
        let clampedFrame = min(max(0, finiteFrame), Double(resolvedTotalFrames))
        let playheadContentX = contentWidth * CGFloat(clampedFrame) / CGFloat(resolvedTotalFrames)

        if zoomState.isFitToView {
            return TimelineViewportLayout(
                viewportWidth: resolvedViewportWidth,
                contentWidth: contentWidth,
                contentOffsetX: 0,
                playheadContentX: playheadContentX,
                // Playhead must never leave the visible viewport, even if upstream math drifts.
                // Keep it clamped to [0, viewportWidth] for hard safety.
                playheadScreenX: min(max(0, playheadContentX), resolvedViewportWidth),
                isPlayheadVisible: true
            )
        }

        let contentOffsetX: CGFloat
        if followsPlaybackCentered {
            contentOffsetX = TimelineViewportState.centeredPlaybackContentOffset(
                viewportWidth: resolvedViewportWidth,
                contentWidth: contentWidth,
                playheadContentX: playheadContentX
            )
        } else {
            contentOffsetX = TimelineViewportState.resolvedContentOffset(
                viewportWidth: resolvedViewportWidth,
                contentWidth: contentWidth,
                requestedContentOffsetX: viewportState.contentOffsetX,
                playheadContentX: playheadContentX,
                keepsPlayheadVisible: true
            )
        }
        // Keep playhead rendering anchored in the visible viewport.
        // This prevents accidental escape from the current screen during drag/zoom/pan races.
        let rawPlayheadScreenX = playheadContentX + contentOffsetX
        let playheadScreenX = rawPlayheadScreenX
        return TimelineViewportLayout(
            viewportWidth: resolvedViewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            playheadScreenX: playheadScreenX,
            isPlayheadVisible: rawPlayheadScreenX >= 0 && rawPlayheadScreenX <= resolvedViewportWidth
        )
    }

    func xPosition(frame: Int, totalFrames: Int) -> CGFloat {
        let resolvedTotalFrames = max(1, totalFrames)
        return contentWidth * CGFloat(FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)) / CGFloat(resolvedTotalFrames)
    }

    func viewportX(frame: Int, totalFrames: Int) -> CGFloat {
        xPosition(frame: frame, totalFrames: totalFrames) + contentOffsetX
    }

    func frame(atViewportX viewportX: CGFloat, totalFrames: Int) -> Int {
        let resolvedTotalFrames = max(1, totalFrames)
        let contentX = max(0, min(contentWidth, viewportX - contentOffsetX))
        let frame = Int((contentX / max(contentWidth, 1) * CGFloat(resolvedTotalFrames)).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: resolvedTotalFrames)
    }

    func visibleTimeRange(duration: TimeInterval) -> ClosedRange<TimeInterval> {
        let safeDuration = max(0, duration)
        guard safeDuration > 0, contentWidth > 0 else {
            return 0...0
        }
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let start = safeDuration * Double(visibleLeft / contentWidth)
        let end = safeDuration * Double(visibleRight / contentWidth)
        return start...end
    }

    func visibleFrameRange(totalFrames: Int) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        guard contentWidth > 0 else {
            return 0...resolvedTotalFrames
        }
        let visibleLeft = -contentOffsetX
        let visibleRight = visibleLeft + viewportWidth
        let lowerFrame = Int(floor(CGFloat(resolvedTotalFrames) * visibleLeft / contentWidth))
        let upperFrame = Int(ceil(CGFloat(resolvedTotalFrames) * visibleRight / contentWidth))
        let lower = FrameClockSync.clampedFrame(lowerFrame, totalFrames: resolvedTotalFrames)
        let upper = FrameClockSync.clampedFrame(upperFrame, totalFrames: resolvedTotalFrames)
        return lower...upper
    }
}

enum TimelineViewportScrubPriority {
    case simultaneous
    case highPriority
}

enum TimelineViewportRenderIsolationPolicy {
    static func contentLayout(
        viewportWidth: CGFloat,
        currentFrame: Int,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        followsPlaybackCentered: Bool
    ) -> TimelineViewportLayout {
        TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            currentFrame: currentFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: followsPlaybackCentered
        )
    }

    static func motionLayout(
        viewportWidth: CGFloat,
        renderFrame: Double,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        followsPlaybackCentered: Bool
    ) -> TimelineViewportLayout {
        TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            playheadFrame: renderFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: followsPlaybackCentered
        )
    }
}

@MainActor
private final class TimelinePlaybackRenderClockTargetProxy: NSObject {
    weak var target: TimelinePlaybackRenderClock?

    init(target: TimelinePlaybackRenderClock) {
        self.target = target
    }

    @objc func displayLinkDidTick(_ displayLink: CADisplayLink) {
        target?.displayLinkDidTick(displayLink)
    }
}

@MainActor
private final class TimelinePlaybackRenderClock: ObservableObject {
    @Published private var interpolatedTime: TimeInterval = 0

    private var displayLink: CADisplayLink?
    private var targetProxy: TimelinePlaybackRenderClockTargetProxy?
    private var preferredDisplayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var anchorTime: TimeInterval = 0
    private var anchorUptime: CFTimeInterval = 0
    private var duration: TimeInterval = 0
    private var fps: Double = 30
    private var hasAnchor = false
    private var emitsHitchDiagnostics = true
    private var lastSyncSignature: SyncSignature?
    private let maximumPredictionLead: TimeInterval = 0.25
    private var lastDisplayLinkTimestamp: CFTimeInterval?
    private var lastHitchLogUptime: CFTimeInterval = 0
    private let hitchLogInterval: CFTimeInterval = 1.0

    private struct SyncSignature: Equatable {
        let anchorTimeMicros: Int64
        let durationMicros: Int64
        let fpsMilliframe: Int64
        let totalFrames: Int
        let isPlaying: Bool

        init(anchorTime: TimeInterval, duration: TimeInterval, fps: Double, totalFrames: Int, isPlaying: Bool) {
            anchorTimeMicros = Int64((anchorTime * 1_000_000).rounded())
            durationMicros = Int64((duration * 1_000_000).rounded())
            fpsMilliframe = Int64((FrameClockSync.normalizeFPS(fps) * 1_000).rounded())
            self.totalFrames = totalFrames
            self.isPlaying = isPlaying
        }
    }

    func configure(displayFPS: Int, emitsHitchDiagnostics: Bool = true) {
        preferredDisplayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.emitsHitchDiagnostics = emitsHitchDiagnostics
        displayLink?.preferredFramesPerSecond = preferredDisplayFPS
        if #available(iOS 15.0, *) {
            displayLink?.preferredFrameRateRange = frameRateRange
        }
    }

    func sync(videoState: VideoPresentationState, totalFrames: Int, isPlaying: Bool) {
        let resolvedFPS = FrameClockSync.normalizeFPS(videoState.normalizedFPS)
        let resolvedTotalFrames = max(1, totalFrames)
        let frameDuration = FrameClockSync.time(for: resolvedTotalFrames, fps: resolvedFPS)
        let resolvedDuration = max(0, max(videoState.duration, frameDuration))
        let resolvedAnchorTime = min(max(0, videoState.currentTime), resolvedDuration)
        let signature = SyncSignature(
            anchorTime: resolvedAnchorTime,
            duration: resolvedDuration,
            fps: resolvedFPS,
            totalFrames: resolvedTotalFrames,
            isPlaying: isPlaying
        )

        if hasAnchor, signature == lastSyncSignature {
            if isPlaying, resolvedTotalFrames > 0, resolvedDuration > 0 {
                start()
            } else {
                stopDisplayLink()
            }
            return
        }

        fps = resolvedFPS
        duration = resolvedDuration
        anchorTime = resolvedAnchorTime
        anchorUptime = CACurrentMediaTime()
        hasAnchor = true
        lastSyncSignature = signature
        updateInterpolatedTime(anchorTime)

        if isPlaying, resolvedTotalFrames > 0, duration > 0 {
            start()
        } else {
            stopDisplayLink()
        }
    }

    func stop() {
        stopDisplayLink()
        hasAnchor = false
        lastSyncSignature = nil
        lastDisplayLinkTimestamp = nil
        lastHitchLogUptime = 0
    }

    func renderFrame(fallbackFrame: Int, totalFrames: Int, isPlaying: Bool) -> Double {
        let resolvedTotalFrames = max(1, totalFrames)
        guard isPlaying, hasAnchor else {
            return Double(FrameClockSync.clampedFrame(fallbackFrame, totalFrames: resolvedTotalFrames))
        }
        let frame = interpolatedTime * fps
        guard frame.isFinite else {
            return Double(FrameClockSync.clampedFrame(fallbackFrame, totalFrames: resolvedTotalFrames))
        }
        return min(max(0, frame), Double(resolvedTotalFrames))
    }

    func displayLinkDidTick(_ displayLink: CADisplayLink) {
        guard hasAnchor else { return }
        recordDisplayLinkHitchIfNeeded(displayLink)
        let elapsed = max(0, displayLink.targetTimestamp - anchorUptime)
        let boundedElapsed = min(elapsed, maximumPredictionLead)
        let nextTime = min(duration, anchorTime + boundedElapsed)
        updateInterpolatedTime(nextTime)
    }

    private var frameRateRange: CAFrameRateRange {
        CAFrameRateRange(
            minimum: Float(PlaybackRefreshClock.minimumDisplayFPS),
            maximum: Float(preferredDisplayFPS),
            preferred: Float(preferredDisplayFPS)
        )
    }

    private func start() {
        guard displayLink == nil else { return }
        let proxy = TimelinePlaybackRenderClockTargetProxy(target: self)
        let link = CADisplayLink(target: proxy, selector: #selector(TimelinePlaybackRenderClockTargetProxy.displayLinkDidTick(_:)))
        link.preferredFramesPerSecond = preferredDisplayFPS
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = frameRateRange
        }
        link.add(to: .main, forMode: .common)
        targetProxy = proxy
        displayLink = link
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        targetProxy = nil
        lastDisplayLinkTimestamp = nil
    }

    private func updateInterpolatedTime(_ time: TimeInterval) {
        let clampedTime = min(max(0, time), duration)
        guard abs(interpolatedTime - clampedTime) > 0.000_1 else { return }
        interpolatedTime = clampedTime
    }

    private func recordDisplayLinkHitchIfNeeded(_ displayLink: CADisplayLink) {
        defer {
            lastDisplayLinkTimestamp = displayLink.timestamp
        }
        guard emitsHitchDiagnostics else { return }
        let expectedInterval = displayLink.duration > 0
            ? displayLink.duration
            : 1.0 / Double(max(1, preferredDisplayFPS))
        guard let lastDisplayLinkTimestamp,
              expectedInterval > 0 else { return }
        let actualInterval = displayLink.timestamp - lastDisplayLinkTimestamp
        let missedFrames = Int((actualInterval / expectedInterval).rounded()) - 1
        guard missedFrames > 0 else { return }
        let now = CACurrentMediaTime()
        guard now - lastHitchLogUptime >= hitchLogInterval else { return }
        lastHitchLogUptime = now
        AutomationLogger.shared.log(
            "timeline_playback_render_frame_drop",
            fields: [
                "render_backend": .string(TimelineRenderPerformanceTuning.timelineRenderBackend.rawValue),
                "display_fps": .int(preferredDisplayFPS),
                "display_hz": .int(PlaybackRefreshClock.supportedDisplayFPS()),
                "expected_ms": .double(roundMilliseconds(expectedInterval)),
                "actual_ms": .double(roundMilliseconds(actualInterval)),
                "frame_drop_ms": .double(roundMilliseconds(max(0, actualInterval - expectedInterval))),
                "missed_frames": .int(missedFrames),
                "anchor_frame": .int(Int((anchorTime * fps).rounded())),
                "predicted_frame": .int(Int((interpolatedTime * fps).rounded())),
                "status": .string("diagnostic")
            ]
        )
    }

    private func roundMilliseconds(_ value: TimeInterval) -> Double {
        ((value * 1000) * 100).rounded() / 100
    }
}

struct TimelineViewportCanvas<Content: View>: View {
    let videoState: VideoPresentationState
    let totalFrames: Int
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let followsPlaybackCentered: Bool
    let circleY: CGFloat
    let allowsPan: Bool
    let allowsPinch: Bool
    let showsPlayheadMarker: Bool
    let showsPlayheadLine: Bool
    let playheadLineEndY: CGFloat?
    let playheadVisualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let scrubGesturePriority: TimelineViewportScrubPriority
    let selectionFocusFrame: Int?
    let selectionFocusToken: String?
    let selectionFollowBehavior: TimelineSelectionFollowBehavior
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onPlayheadScrubActivityChanged: ((Bool) -> Void)?
    let onPlayheadLongPress: (() -> Void)?
    let activeSubtitleText: String
    let emitsPlaybackHitchDiagnostics: Bool
    let content: (TimelineViewportLayout, CGSize) -> Content

    @State private var isPlayheadScrubbing = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        videoState: VideoPresentationState,
        totalFrames: Int? = nil,
        zoomState: Binding<TimelineZoomState>,
        viewportState: Binding<TimelineViewportState>,
        followsPlaybackCentered: Bool,
        circleY: CGFloat,
        allowsPan: Bool = true,
        allowsPinch: Bool = true,
        showsPlayheadMarker: Bool = true,
        showsPlayheadLine: Bool = true,
        playheadLineEndY: CGFloat? = nil,
        playheadVisualState: PlayheadVisualState = .normal,
        isPlayheadSnapped: Bool = false,
        scrubGesturePriority: TimelineViewportScrubPriority = .simultaneous,
        selectionFocusFrame: Int? = nil,
        selectionFocusToken: String? = nil,
        selectionFollowBehavior: TimelineSelectionFollowBehavior = .center,
        onUserNavigationStarted: @escaping () -> Void = {},
        onScrubFrame: ((Int, Bool) -> Void)? = nil,
        onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)? = nil,
        onPlayheadScrubActivityChanged: ((Bool) -> Void)? = nil,
        onPlayheadLongPress: (() -> Void)? = nil,
        activeSubtitleText: String = "",
        emitsPlaybackHitchDiagnostics: Bool = true,
        @ViewBuilder content: @escaping (TimelineViewportLayout, CGSize) -> Content
    ) {
        self.videoState = videoState
        self.totalFrames = max(totalFrames ?? videoState.totalFrames, 1)
        self._zoomState = zoomState
        self._viewportState = viewportState
        self.followsPlaybackCentered = followsPlaybackCentered
        self.circleY = circleY
        self.allowsPan = allowsPan
        self.allowsPinch = allowsPinch
        self.showsPlayheadMarker = showsPlayheadMarker
        self.showsPlayheadLine = showsPlayheadLine
        self.playheadLineEndY = playheadLineEndY
        self.playheadVisualState = playheadVisualState
        self.isPlayheadSnapped = isPlayheadSnapped
        self.scrubGesturePriority = scrubGesturePriority
        self.selectionFocusFrame = selectionFocusFrame
        self.selectionFocusToken = selectionFocusToken
        self.selectionFollowBehavior = selectionFollowBehavior
        self.onUserNavigationStarted = onUserNavigationStarted
        self.onScrubFrame = onScrubFrame
        self.onScrubFrameWithLayout = onScrubFrameWithLayout
        self.onPlayheadScrubActivityChanged = onPlayheadScrubActivityChanged
        self.onPlayheadLongPress = onPlayheadLongPress
        self.activeSubtitleText = activeSubtitleText
        self.emitsPlaybackHitchDiagnostics = emitsPlaybackHitchDiagnostics
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = TimelineViewportRenderIsolationPolicy.contentLayout(
                viewportWidth: proxy.size.width,
                currentFrame: videoState.currentFrame,
                totalFrames: totalFrames,
                zoomState: zoomState,
                viewportState: viewportState,
                followsPlaybackCentered: followsPlaybackCentered
            )

            TimelineViewportRenderLayer(
                videoState: videoState,
                totalFrames: totalFrames,
                zoomState: zoomState,
                viewportState: viewportState,
                contentLayout: layout,
                size: proxy.size,
                followsPlaybackCentered: followsPlaybackCentered,
                isPlayheadScrubbing: isPlayheadScrubbing,
                circleY: circleY,
                showsPlayheadMarker: showsPlayheadMarker,
                showsPlayheadLine: showsPlayheadLine,
                playheadLineEndY: playheadLineEndY,
                playheadVisualState: playheadVisualState,
                isPlayheadSnapped: isPlayheadSnapped,
                whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled,
                activeSubtitleText: activeSubtitleText,
                emitsPlaybackHitchDiagnostics: emitsPlaybackHitchDiagnostics
            ) {
                content(layout, proxy.size)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
            .timelineViewportGestures(
                zoomState: $zoomState,
                viewportState: $viewportState,
                viewportWidth: proxy.size.width,
                contentWidth: layout.contentWidth,
                playheadContentX: layout.playheadContentX,
                allowsPan: allowsPan,
                allowsPinch: allowsPinch,
                onUserNavigationStarted: onUserNavigationStarted
            )
            .modifier(
                TimelineViewportScrubModifier(
                    layout: layout,
                    totalFrames: totalFrames,
                    priority: scrubGesturePriority,
                    onUserNavigationStarted: onUserNavigationStarted,
                    onScrubFrame: onScrubFrame,
                    onScrubFrameWithLayout: onScrubFrameWithLayout,
                    onScrubSelectionChanged: { isPlayheadScrubbing = $0 },
                    onPlayheadLongPress: onPlayheadLongPress,
                    playheadScreenX: layout.playheadScreenX
                )
            )
            .onChange(of: isPlayheadScrubbing) { _, isActive in
                if isActive, followsPlaybackCentered {
                    syncPlaybackCenterToCurrentFrame(layout)
                }
                onPlayheadScrubActivityChanged?(isActive)
            }
            .onChange(of: videoState.currentFrame) { _, _ in
                if !syncSelectionFocusIfNeeded(layout) {
                    syncContinuousPlaybackCenterIfNeeded(layout)
                }
            }
            .onChange(of: followsPlaybackCentered) { wasCentered, isCentered in
                if wasCentered, !isCentered {
                    syncPlaybackCenterToCurrentFrame(layout)
                } else if !syncSelectionFocusIfNeeded(layout) {
                    syncContinuousPlaybackCenterIfNeeded(layout)
                }
            }
            .onChange(of: selectionFocusToken) { _, _ in
                syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: selectionFocusFrame) { _, _ in
                syncSelectionFocusIfNeeded(layout)
            }
            .onChange(of: zoomState.scale) { _, _ in
                if zoomState.isFitToView {
                    viewportState.resetToFit()
                } else if syncSelectionFocusIfNeeded(layout) {
                    return
                } else {
                    syncContinuousPlaybackCenterIfNeeded(layout)
                }
            }
            .onAppear {
                if !syncSelectionFocusIfNeeded(layout) && !syncContinuousPlaybackCenterIfNeeded(layout) {
                    if videoState.totalFrames > 0 {
                        viewportState.centerOnFrame(
                            videoState.currentFrame,
                            totalFrames: totalFrames,
                            viewportWidth: layout.viewportWidth,
                            contentWidth: layout.contentWidth
                        )
                    }
                }
            }
            .onChange(of: videoState.sourceName) { _, newName in
                guard !newName.isEmpty else { return }
                viewportState.centerOnFrame(
                    videoState.currentFrame,
                    totalFrames: totalFrames,
                    viewportWidth: layout.viewportWidth,
                    contentWidth: layout.contentWidth
                )
            }
            .onDisappear {
                if isPlayheadScrubbing {
                    onPlayheadScrubActivityChanged?(false)
                }
            }
        }
    }

    @discardableResult
    private func syncSelectionFocusIfNeeded(_ layout: TimelineViewportLayout) -> Bool {
        guard let selectionFocusFrame,
              selectionFocusToken != nil,
              !followsPlaybackCentered,
              !zoomState.isFitToView else {
            return false
        }
        let contentX = layout.xPosition(frame: selectionFocusFrame, totalFrames: totalFrames)
        switch selectionFollowBehavior {
        case .center:
            viewportState.centerOnContentX(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                contentX: contentX
            )
        case let .keepVisible(edgeInset):
            viewportState.revealContentRange(
                viewportWidth: layout.viewportWidth,
                contentWidth: layout.contentWidth,
                startContentX: contentX,
                endContentX: contentX,
                edgeInset: edgeInset
            )
        }
        return true
    }

    @discardableResult
    private func syncContinuousPlaybackCenterIfNeeded(_ layout: TimelineViewportLayout) -> Bool {
        guard followsPlaybackCentered, !zoomState.isFitToView else {
            return false
        }
        guard !TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation else {
            return true
        }
        syncPlaybackCenterToCurrentFrame(layout)
        return true
    }

    private func syncPlaybackCenterToCurrentFrame(_ layout: TimelineViewportLayout) {
        guard !zoomState.isFitToView else { return }
        viewportState.followPlayheadCentered(
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            playheadContentX: layout.playheadContentX
        )
    }
}

private struct TimelineViewportRenderLayer<Content: View>: View {
    let videoState: VideoPresentationState
    let totalFrames: Int
    let zoomState: TimelineZoomState
    let viewportState: TimelineViewportState
    let contentLayout: TimelineViewportLayout
    let size: CGSize
    let followsPlaybackCentered: Bool
    let isPlayheadScrubbing: Bool
    let circleY: CGFloat
    let showsPlayheadMarker: Bool
    let showsPlayheadLine: Bool
    let playheadLineEndY: CGFloat?
    let playheadVisualState: PlayheadVisualState
    let isPlayheadSnapped: Bool
    let whiteModeEnabled: Bool
    let activeSubtitleText: String
    let emitsPlaybackHitchDiagnostics: Bool
    let content: Content

    @StateObject private var playbackRenderClock = TimelinePlaybackRenderClock()

    init(
        videoState: VideoPresentationState,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        contentLayout: TimelineViewportLayout,
        size: CGSize,
        followsPlaybackCentered: Bool,
        isPlayheadScrubbing: Bool,
        circleY: CGFloat,
        showsPlayheadMarker: Bool,
        showsPlayheadLine: Bool,
        playheadLineEndY: CGFloat?,
        playheadVisualState: PlayheadVisualState,
        isPlayheadSnapped: Bool,
        whiteModeEnabled: Bool,
        activeSubtitleText: String,
        emitsPlaybackHitchDiagnostics: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.videoState = videoState
        self.totalFrames = totalFrames
        self.zoomState = zoomState
        self.viewportState = viewportState
        self.contentLayout = contentLayout
        self.size = size
        self.followsPlaybackCentered = followsPlaybackCentered
        self.isPlayheadScrubbing = isPlayheadScrubbing
        self.circleY = circleY
        self.showsPlayheadMarker = showsPlayheadMarker
        self.showsPlayheadLine = showsPlayheadLine
        self.playheadLineEndY = playheadLineEndY
        self.playheadVisualState = playheadVisualState
        self.isPlayheadSnapped = isPlayheadSnapped
        self.whiteModeEnabled = whiteModeEnabled
        self.activeSubtitleText = activeSubtitleText
        self.emitsPlaybackHitchDiagnostics = emitsPlaybackHitchDiagnostics
        self.content = content()
    }

    var body: some View {
        let usesRenderClockIsolation = TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation
        let isInterpolatingPlayback = usesRenderClockIsolation && followsPlaybackCentered && !isPlayheadScrubbing
        let renderFrame = usesRenderClockIsolation
            ? playbackRenderClock.renderFrame(
                fallbackFrame: videoState.currentFrame,
                totalFrames: totalFrames,
                isPlaying: isInterpolatingPlayback
            )
            : Double(FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames))
        let motionLayout = TimelineViewportRenderIsolationPolicy.motionLayout(
            viewportWidth: size.width,
            renderFrame: renderFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: followsPlaybackCentered
        )

        ZStack(alignment: .topLeading) {
            content
                .frame(width: contentLayout.contentWidth, height: size.height)
                .transformEffect(
                    CGAffineTransform(translationX: motionLayout.contentOffsetX, y: 0)
                )

            if videoState.totalFrames > 0, motionLayout.isPlayheadVisible {
                TimelineViewportPlayheadView(
                    xPosition: motionLayout.playheadScreenX,
                    circleY: circleY,
                    showsMarker: showsPlayheadMarker,
                    showsLine: showsPlayheadLine,
                    lineEndY: playheadLineEndY,
                    visualState: isPlayheadScrubbing ? .moving : playheadVisualState,
                    isPlayheadSnapped: isPlayheadSnapped,
                    whiteModeEnabled: whiteModeEnabled,
                    videoState: videoState,
                    activeSubtitleText: activeSubtitleText
                )
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .zIndex(100)
            }
        }
        .transaction { transaction in
            if isInterpolatingPlayback {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .onAppear(perform: syncPlaybackRenderClock)
        .onChange(of: videoState.currentTime) { _, _ in syncPlaybackRenderClock() }
        .onChange(of: videoState.currentFrame) { _, _ in syncPlaybackRenderClock() }
        .onChange(of: videoState.sourceName) { _, _ in syncPlaybackRenderClock() }
        .onChange(of: followsPlaybackCentered) { _, _ in syncPlaybackRenderClock() }
        .onChange(of: isPlayheadScrubbing) { _, _ in syncPlaybackRenderClock() }
        .onDisappear {
            playbackRenderClock.stop()
        }
    }

    private func syncPlaybackRenderClock() {
        guard TimelineRenderPerformanceTuning.usesPlaybackRenderClockIsolation else {
            playbackRenderClock.stop()
            return
        }
        playbackRenderClock.configure(
            displayFPS: min(
                PlaybackRefreshClock.supportedDisplayFPS(),
                TimelineRenderPerformanceTuning.playbackRenderFPSCap
            ),
            emitsHitchDiagnostics: emitsPlaybackHitchDiagnostics
        )
        playbackRenderClock.sync(
            videoState: videoState,
            totalFrames: totalFrames,
            isPlaying: followsPlaybackCentered && !isPlayheadScrubbing
        )
    }
}

private struct TimelineViewportScrubModifier: ViewModifier {
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let priority: TimelineViewportScrubPriority
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onScrubSelectionChanged: (Bool) -> Void
    let onPlayheadLongPress: (() -> Void)?
    let playheadScreenX: CGFloat

    @State private var isGestureScrubActive = false
    @GestureState private var isGestureTouchActive = false

    func body(content: Content) -> some View {
        if onScrubFrame != nil || onScrubFrameWithLayout != nil {
            switch priority {
            case .simultaneous:
                content.simultaneousGesture(scrubGesture(
                    onScrubFrame: onScrubFrame,
                    onScrubFrameWithLayout: onScrubFrameWithLayout
                ))
                .onChange(of: isGestureTouchActive) { _, isActive in
                    if !isActive {
                        endGestureScrubIfNeeded()
                    }
                }
                .onDisappear {
                    endGestureScrubIfNeeded()
                }
            case .highPriority:
                // Keep waveform/ruler scrubbing owned by the visible viewport surface
                // even when decorative subviews or UIKit-backed layers are present.
                content.overlay {
                    TimelineViewportScrubTouchOverlay(
                        layout: layout,
                        totalFrames: totalFrames,
                        playheadScreenX: playheadScreenX,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubFrame,
                        onScrubFrameWithLayout: onScrubFrameWithLayout,
                        onScrubSelectionChanged: onScrubSelectionChanged,
                        onPlayheadLongPress: onPlayheadLongPress
                    )
                }
            }
        } else {
            content
        }
    }

    private func scrubGesture(
        onScrubFrame: ((Int, Bool) -> Void)?,
        onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    ) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($isGestureTouchActive) { _, state, _ in
                state = true
            }
            .onChanged { value in
                if !isGestureScrubActive {
                    isGestureScrubActive = true
                    onScrubSelectionChanged(true)
                    onUserNavigationStarted()
                }
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                onScrubFrameWithLayout?(layout, targetFrame, false)
                onScrubFrame?(targetFrame, false)
            }
            .onEnded { value in
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                onScrubFrameWithLayout?(layout, targetFrame, true)
                onScrubFrame?(targetFrame, true)
                endGestureScrubIfNeeded()
            }
    }

    private func endGestureScrubIfNeeded() {
        guard isGestureScrubActive else { return }
        isGestureScrubActive = false
        onScrubSelectionChanged(false)
    }
}

private struct TimelineViewportScrubTouchOverlay: UIViewRepresentable {
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let playheadScreenX: CGFloat
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onScrubSelectionChanged: (Bool) -> Void
    let onPlayheadLongPress: (() -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.onTouchPhaseChanged = { phase, location in
            context.coordinator.handleTouch(
                phase: phase,
                location: location
            )
        }
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        context.coordinator.layout = layout
        context.coordinator.totalFrames = totalFrames
        context.coordinator.playheadScreenX = playheadScreenX
        context.coordinator.onUserNavigationStarted = onUserNavigationStarted
        context.coordinator.onScrubFrame = onScrubFrame
        context.coordinator.onScrubFrameWithLayout = onScrubFrameWithLayout
        context.coordinator.onScrubSelectionChanged = onScrubSelectionChanged
        context.coordinator.onPlayheadLongPress = onPlayheadLongPress
        let isEnabled = onScrubFrame != nil || onScrubFrameWithLayout != nil
        uiView.isUserInteractionEnabled = isEnabled
        uiView.backgroundColor = .clear
    }

    static func dismantleUIView(_ uiView: TouchView, coordinator: Coordinator) {
        coordinator.tearDown()
        uiView.onTouchPhaseChanged = nil
    }

    final class Coordinator {
        private static let playheadLongPressDuration: TimeInterval = 0.5
        private static let playheadLongPressXTolerance: CGFloat = 26
        private static let playheadLongPressCancelDistance: CGFloat = 8

        var layout = TimelineViewportLayout(
            viewportWidth: 1,
            contentWidth: 1,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )
        var totalFrames = 1
        var playheadScreenX: CGFloat = 0
        var onUserNavigationStarted: () -> Void = {}
        var onScrubFrame: ((Int, Bool) -> Void)?
        var onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
        var onScrubSelectionChanged: (Bool) -> Void = { _ in }
        var onPlayheadLongPress: (() -> Void)?
        private var hasActiveTouch = false
        private var isScrubbing = false
        private var awaitingPlayheadLongPress = false
        private var didTriggerPlayheadLongPress = false
        private var longPressOrigin: CGPoint?
        private var longPressWorkItem: DispatchWorkItem?
        private var isAwaitingAxisArbitration = false
        private var arbitrationStartPoint: CGPoint?

        func tearDown() {
            if hasActiveTouch {
                onScrubSelectionChanged(false)
            }
            cancelPendingPlayheadLongPress()
            hasActiveTouch = false
            isScrubbing = false
            awaitingPlayheadLongPress = false
            didTriggerPlayheadLongPress = false
            longPressOrigin = nil
            isAwaitingAxisArbitration = false
            arbitrationStartPoint = nil
            onUserNavigationStarted = {}
            onScrubFrame = nil
            onScrubFrameWithLayout = nil
            onScrubSelectionChanged = { _ in }
            onPlayheadLongPress = nil
        }

        func handleTouch(phase: TouchView.TouchPhase, location: CGPoint) {
            guard onScrubFrame != nil || onScrubFrameWithLayout != nil else {
                return
            }
            let targetFrame = layout.frame(atViewportX: location.x, totalFrames: totalFrames)
            switch phase {
            case .began:
                hasActiveTouch = true
                isScrubbing = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = shouldStartPlayheadLongPress(at: location)
                longPressOrigin = location

                let touchOnPlayhead = abs(location.x - playheadScreenX) <= Self.playheadLongPressXTolerance
                if touchOnPlayhead {
                    isAwaitingAxisArbitration = true
                    arbitrationStartPoint = location
                } else {
                    isAwaitingAxisArbitration = false
                    arbitrationStartPoint = nil
                }

                onScrubSelectionChanged(true)
                if awaitingPlayheadLongPress && onPlayheadLongPress != nil {
                    schedulePlayheadLongPress()
                } else if !isAwaitingAxisArbitration {
                    beginScrub(targetFrame)
                }
            case .moved:
                guard hasActiveTouch else { return }

                if isAwaitingAxisArbitration, let startPoint = arbitrationStartPoint {
                    let dx = location.x - startPoint.x
                    let dy = location.y - startPoint.y
                    let distance = hypot(dx, dy)
                    if distance >= TimelineTrackpadGesturePolicy.playheadAxisArbitrationThreshold {
                        if abs(dx) > abs(dy) * TimelineTrackpadGesturePolicy.playheadAxisDominanceRatio {
                            isAwaitingAxisArbitration = false
                            arbitrationStartPoint = nil
                            if awaitingPlayheadLongPress {
                                cancelPendingPlayheadLongPress()
                            }
                            beginScrub(targetFrame)
                        } else if dy > abs(dx) * TimelineTrackpadGesturePolicy.playheadAxisDominanceRatio {
                            isAwaitingAxisArbitration = false
                            arbitrationStartPoint = nil
                            cancelPendingPlayheadLongPress()
                        } else {
                            if abs(dx) > abs(dy) {
                                isAwaitingAxisArbitration = false
                                arbitrationStartPoint = nil
                                beginScrub(targetFrame)
                            } else {
                                isAwaitingAxisArbitration = false
                                arbitrationStartPoint = nil
                                cancelPendingPlayheadLongPress()
                            }
                        }
                    } else {
                        return
                    }
                }

                if awaitingPlayheadLongPress {
                    guard let origin = longPressOrigin else {
                        cancelPendingPlayheadLongPress()
                        beginScrub(targetFrame)
                        return
                    }
                    if abs(location.x - origin.x) <= Self.playheadLongPressCancelDistance {
                        return
                    }
                    cancelPendingPlayheadLongPress()
                    beginScrub(targetFrame)
                }
                if isScrubbing {
                    onScrubFrameWithLayout?(layout, targetFrame, false)
                    onScrubFrame?(targetFrame, false)
                }
            case .ended:
                guard hasActiveTouch else { return }
                let wasTapped = isAwaitingAxisArbitration
                isAwaitingAxisArbitration = false
                arbitrationStartPoint = nil
                if awaitingPlayheadLongPress {
                    cancelPendingPlayheadLongPress()
                    if !didTriggerPlayheadLongPress {
                        onScrubFrameWithLayout?(layout, targetFrame, true)
                        onScrubFrame?(targetFrame, true)
                    }
                } else if isScrubbing {
                    onScrubFrameWithLayout?(layout, targetFrame, true)
                    onScrubFrame?(targetFrame, true)
                } else if wasTapped {
                    onScrubFrameWithLayout?(layout, targetFrame, true)
                    onScrubFrame?(targetFrame, true)
                }
                onScrubSelectionChanged(false)
                isScrubbing = false
                hasActiveTouch = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = false
                longPressOrigin = nil
            case .cancelled:
                guard hasActiveTouch else { return }
                isAwaitingAxisArbitration = false
                arbitrationStartPoint = nil
                onScrubSelectionChanged(false)
                hasActiveTouch = false
                cancelPendingPlayheadLongPress()
                isScrubbing = false
                didTriggerPlayheadLongPress = false
                awaitingPlayheadLongPress = false
                longPressOrigin = nil
            }
        }

        private func schedulePlayheadLongPress() {
            let workItem = DispatchWorkItem { [weak self] in
                guard let self, let onPlayheadLongPress = self.onPlayheadLongPress else { return }
                guard self.awaitingPlayheadLongPress,
                      self.hasActiveTouch,
                      !self.didTriggerPlayheadLongPress else {
                    return
                }
                self.didTriggerPlayheadLongPress = true
                self.onScrubSelectionChanged(false)
                onPlayheadLongPress()
            }
            longPressWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.playheadLongPressDuration, execute: workItem)
        }

        private func cancelPendingPlayheadLongPress() {
            longPressWorkItem?.cancel()
            longPressWorkItem = nil
        }

        private func beginScrub(_ targetFrame: Int) {
            awaitingPlayheadLongPress = false
            isScrubbing = true
            onUserNavigationStarted()
            onScrubFrameWithLayout?(layout, targetFrame, false)
            onScrubFrame?(targetFrame, false)
        }

        private func shouldStartPlayheadLongPress(at location: CGPoint) -> Bool {
            guard onPlayheadLongPress != nil else { return false }
            return abs(location.x - playheadScreenX) <= Self.playheadLongPressXTolerance
        }
    }

    final class TouchView: UIView {
        enum TouchPhase {
            case began
            case moved
            case ended
            case cancelled
        }

        var onTouchPhaseChanged: ((TouchPhase, CGPoint) -> Void)?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let point = touches.first?.location(in: self) else { return }
            onTouchPhaseChanged?(.began, point)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let touch = touches.first else { return }
            let coalescedTouches = event?.coalescedTouches(for: touch) ?? [touch]
            for coalescedTouch in coalescedTouches {
                onTouchPhaseChanged?(.moved, coalescedTouch.location(in: self))
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let point = touches.first?.location(in: self) else { return }
            onTouchPhaseChanged?(.ended, point)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            let point = touches.first?.location(in: self) ?? .zero
            onTouchPhaseChanged?(.cancelled, point)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window == nil {
                onTouchPhaseChanged?(.cancelled, .zero)
            }
        }
    }
}

// Decoupled TimelineViewportPlayheadView is now defined in TimelinePlayheadView.swift
