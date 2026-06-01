import SwiftUI
import UIKit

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
        let resolvedViewportWidth = max(1, viewportWidth)
        let resolvedTotalFrames = max(1, totalFrames)
        let contentWidth = zoomState.contentWidth(fitting: resolvedViewportWidth)
        let clampedFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: resolvedTotalFrames)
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
        let playheadScreenX = min(max(0, rawPlayheadScreenX), resolvedViewportWidth)
        return TimelineViewportLayout(
            viewportWidth: resolvedViewportWidth,
            contentWidth: contentWidth,
            contentOffsetX: contentOffsetX,
            playheadContentX: playheadContentX,
            playheadScreenX: playheadScreenX,
            isPlayheadVisible: playheadScreenX >= 0 && playheadScreenX <= resolvedViewportWidth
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
        let visibleLeft = max(0, min(contentWidth, -contentOffsetX))
        let visibleRight = max(visibleLeft, min(contentWidth, visibleLeft + viewportWidth))
        let start = safeDuration * Double(visibleLeft / contentWidth)
        let end = safeDuration * Double(visibleRight / contentWidth)
        return start...end
    }

    func visibleFrameRange(totalFrames: Int) -> ClosedRange<Int> {
        let resolvedTotalFrames = max(1, totalFrames)
        guard contentWidth > 0 else {
            return 0...resolvedTotalFrames
        }
        let visibleLeft = max(0, min(contentWidth, -contentOffsetX))
        let visibleRight = max(visibleLeft, min(contentWidth, visibleLeft + viewportWidth))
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
    let scrubGesturePriority: TimelineViewportScrubPriority
    let selectionFocusFrame: Int?
    let selectionFocusToken: String?
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onPlayheadScrubActivityChanged: ((Bool) -> Void)?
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
        scrubGesturePriority: TimelineViewportScrubPriority = .simultaneous,
        selectionFocusFrame: Int? = nil,
        selectionFocusToken: String? = nil,
        onUserNavigationStarted: @escaping () -> Void = {},
        onScrubFrame: ((Int, Bool) -> Void)? = nil,
        onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)? = nil,
        onPlayheadScrubActivityChanged: ((Bool) -> Void)? = nil,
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
        self.scrubGesturePriority = scrubGesturePriority
        self.selectionFocusFrame = selectionFocusFrame
        self.selectionFocusToken = selectionFocusToken
        self.onUserNavigationStarted = onUserNavigationStarted
        self.onScrubFrame = onScrubFrame
        self.onScrubFrameWithLayout = onScrubFrameWithLayout
        self.onPlayheadScrubActivityChanged = onPlayheadScrubActivityChanged
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let layout = TimelineViewportLayout.make(
                viewportWidth: proxy.size.width,
                currentFrame: videoState.currentFrame,
                totalFrames: totalFrames,
                zoomState: zoomState,
                viewportState: viewportState,
                followsPlaybackCentered: followsPlaybackCentered
            )

            ZStack(alignment: .topLeading) {
                content(layout, proxy.size)
                    .frame(width: layout.contentWidth, height: proxy.size.height)
                    .offset(x: layout.contentOffsetX)

                if videoState.totalFrames > 0 {
                    TimelineViewportPlayheadView(
                        xPosition: layout.playheadScreenX,
                        circleY: circleY,
                        showsMarker: showsPlayheadMarker,
                        showsLine: showsPlayheadLine,
                        lineEndY: playheadLineEndY,
                        visualState: isPlayheadScrubbing ? .moving : playheadVisualState,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .zIndex(100)
                }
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
                    onScrubSelectionChanged: { isPlayheadScrubbing = $0 }
                )
            )
            .onChange(of: isPlayheadScrubbing) { _, isActive in
                onPlayheadScrubActivityChanged?(isActive)
            }
            .onChange(of: videoState.currentFrame) { _, _ in
                syncPlaybackCenterIfNeeded(layout)
            }
            .onChange(of: followsPlaybackCentered) { _, _ in
                syncPlaybackCenterIfNeeded(layout)
            }
            .onChange(of: selectionFocusToken) { _, _ in
                syncSelectionCenterIfNeeded(layout)
            }
            .onChange(of: zoomState.scale) { _, _ in
                if zoomState.isFitToView {
                    viewportState.resetToFit()
                } else if syncSelectionCenterIfNeeded(layout) {
                    return
                } else {
                    syncPlaybackCenterIfNeeded(layout)
                }
            }
            .onAppear {
                if !syncSelectionCenterIfNeeded(layout) {
                    syncPlaybackCenterIfNeeded(layout)
                }
            }
            .onDisappear {
                if isPlayheadScrubbing {
                    onPlayheadScrubActivityChanged?(false)
                }
            }
        }
    }

    @discardableResult
    private func syncSelectionCenterIfNeeded(_ layout: TimelineViewportLayout) -> Bool {
        guard let selectionFocusFrame,
              selectionFocusToken != nil,
              !followsPlaybackCentered,
              !zoomState.isFitToView else {
            return false
        }
        viewportState.centerOnContentX(
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            contentX: layout.xPosition(frame: selectionFocusFrame, totalFrames: totalFrames)
        )
        return true
    }

    private func syncPlaybackCenterIfNeeded(_ layout: TimelineViewportLayout) {
        guard followsPlaybackCentered, !zoomState.isFitToView else {
            return
        }
        viewportState.followPlayheadCentered(
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth,
            playheadContentX: layout.playheadContentX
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

    func body(content: Content) -> some View {
        if onScrubFrame != nil || onScrubFrameWithLayout != nil {
            switch priority {
            case .simultaneous:
                content.simultaneousGesture(scrubGesture(
                    onScrubFrame: onScrubFrame,
                    onScrubFrameWithLayout: onScrubFrameWithLayout
                ))
            case .highPriority:
                // Keep waveform/ruler scrubbing owned by the visible viewport surface
                // even when decorative subviews or UIKit-backed layers are present.
                content.overlay {
                    TimelineViewportScrubTouchOverlay(
                        layout: layout,
                        totalFrames: totalFrames,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubFrame,
                        onScrubFrameWithLayout: onScrubFrameWithLayout,
                        onScrubSelectionChanged: onScrubSelectionChanged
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
            .onChanged { value in
                onScrubSelectionChanged(true)
                onUserNavigationStarted()
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                onScrubFrameWithLayout?(layout, targetFrame, false)
                onScrubFrame?(targetFrame, false)
            }
            .onEnded { value in
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                onScrubFrameWithLayout?(layout, targetFrame, true)
                onScrubFrame?(targetFrame, true)
                onScrubSelectionChanged(false)
            }
    }
}

private struct TimelineViewportScrubTouchOverlay: UIViewRepresentable {
    let layout: TimelineViewportLayout
    let totalFrames: Int
    let onUserNavigationStarted: () -> Void
    let onScrubFrame: ((Int, Bool) -> Void)?
    let onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
    let onScrubSelectionChanged: (Bool) -> Void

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
        context.coordinator.onUserNavigationStarted = onUserNavigationStarted
        context.coordinator.onScrubFrame = onScrubFrame
        context.coordinator.onScrubFrameWithLayout = onScrubFrameWithLayout
        context.coordinator.onScrubSelectionChanged = onScrubSelectionChanged
        let isEnabled = onScrubFrame != nil || onScrubFrameWithLayout != nil
        uiView.isUserInteractionEnabled = isEnabled
        uiView.backgroundColor = .clear
    }

    final class Coordinator {
        var layout = TimelineViewportLayout(
            viewportWidth: 1,
            contentWidth: 1,
            contentOffsetX: 0,
            playheadContentX: 0,
            playheadScreenX: 0,
            isPlayheadVisible: true
        )
        var totalFrames = 1
        var onUserNavigationStarted: () -> Void = {}
        var onScrubFrame: ((Int, Bool) -> Void)?
        var onScrubFrameWithLayout: ((TimelineViewportLayout, Int, Bool) -> Void)?
        var onScrubSelectionChanged: (Bool) -> Void = { _ in }
        private var hasActiveTouch = false

        func handleTouch(phase: TouchView.TouchPhase, location: CGPoint) {
            guard onScrubFrame != nil || onScrubFrameWithLayout != nil else {
                return
            }
            let targetFrame = layout.frame(atViewportX: location.x, totalFrames: totalFrames)
            switch phase {
            case .began:
                hasActiveTouch = true
                onScrubSelectionChanged(true)
                onUserNavigationStarted()
                onScrubFrameWithLayout?(layout, targetFrame, false)
                onScrubFrame?(targetFrame, false)
            case .moved:
                guard hasActiveTouch else { return }
                onScrubFrameWithLayout?(layout, targetFrame, false)
                onScrubFrame?(targetFrame, false)
            case .ended:
                guard hasActiveTouch else { return }
                onScrubFrameWithLayout?(layout, targetFrame, true)
                onScrubFrame?(targetFrame, true)
                onScrubSelectionChanged(false)
                hasActiveTouch = false
            case .cancelled:
                guard hasActiveTouch else { return }
                onScrubSelectionChanged(false)
                hasActiveTouch = false
            }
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
            guard let point = touches.first?.location(in: self) else { return }
            onTouchPhaseChanged?(.moved, point)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let point = touches.first?.location(in: self) else { return }
            onTouchPhaseChanged?(.ended, point)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            let point = touches.first?.location(in: self) ?? .zero
            onTouchPhaseChanged?(.cancelled, point)
        }
    }
}

private struct TimelineViewportPlayheadView: View {
    let xPosition: CGFloat
    let circleY: CGFloat
    let showsMarker: Bool
    let showsLine: Bool
    let lineEndY: CGFloat?
    let visualState: PlayheadVisualState
    let whiteModeEnabled: Bool

    var body: some View {
        GeometryReader { proxy in
            let clampedXPosition = min(max(0, xPosition), max(0, proxy.size.width))
            let markerY = max(6, min(proxy.size.height - 6, circleY))
            let resolvedLineEndY = max(
                1,
                min(proxy.size.height, lineEndY ?? max(1, proxy.size.height))
            )
            let accent = Color.playheadAccent(
                for: visualState,
                whiteModeEnabled: whiteModeEnabled
            )
            let isWaveformPlayhead = showsMarker && lineEndY == nil
            let markerRadius = CGFloat(PlayheadVisualState.subtitleTrackMarkerDiameter / 2)
            let resolvedHandleHeight = isWaveformPlayhead
                ? TimelineWaveformPlayheadMetrics.waveformHandleHeight(
                    canvasHeight: proxy.size.height,
                    lineEndY: lineEndY
                )
                : CGFloat(PlayheadVisualState.subtitleTrackHandleVisibleHeight)
            let markerTopY = max(0, markerY - markerRadius)
            let resolvedLineTopY = isWaveformPlayhead
                ? TimelineWaveformPlayheadMetrics.waveformLineTopY(
                    canvasHeight: proxy.size.height,
                    lineEndY: lineEndY
                )
                : min(
                    resolvedLineEndY,
                    markerTopY + CGFloat(PlayheadVisualState.subtitleTrackHandleVisibleHeight)
                )
            let resolvedLineHeight = isWaveformPlayhead
                ? resolvedHandleHeight
                : max(0, resolvedLineEndY - resolvedLineTopY)
            let handleWidth = CGFloat(PlayheadVisualState.playheadHandleWidth * PlayheadVisualState.waveformHandleVisibleWidthScale)
            let handleCornerRadius = handleWidth / 2
            let resolvedHandleTopY = isWaveformPlayhead
                ? resolvedLineTopY
                : markerTopY

            ZStack(alignment: .topLeading) {
                if showsLine {
                    Rectangle()
                        .fill(accent.opacity(0.72))
                        .frame(width: 1, height: resolvedLineHeight)
                        // Clamp before rendering so the playhead never escapes the active screen bounds.
                        .position(x: clampedXPosition, y: resolvedLineTopY + resolvedLineHeight / 2)
                }
                if showsMarker {
                    RoundedRectangle(
                        cornerRadius: handleCornerRadius,
                        style: .continuous
                    )
                        .fill(accent)
                        .frame(width: handleWidth, height: resolvedHandleHeight)
                        .overlay(
                            RoundedRectangle(
                                cornerRadius: handleCornerRadius,
                                style: .continuous
                            )
                            .stroke(Color.white.opacity(0.8), lineWidth: 1)
                        )
                        .shadow(color: accent.opacity(0.22), radius: 2, y: 1)
                        .position(x: clampedXPosition, y: resolvedHandleTopY + resolvedHandleHeight / 2)
                }
            }
        }
        .allowsHitTesting(false)
    }
}
