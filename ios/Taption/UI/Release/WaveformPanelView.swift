import SwiftUI
import Combine

struct WaveformPanelView: View {
    let cache: WaveformLowResolutionCache
    let loadState: WaveformLoadState
    let speechRegionLoadState: WaveformSpeechRegionLoadState
    let speechRegionDisplayProgress: Double
    let speechRanges: [WaveformSpeechRange]
    let isPlayheadSnapped: Bool
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let timelineDuration: TimeInterval
    let isPlaying: Bool
    let followsPlaybackCentered: Bool
    let playheadVisualState: PlayheadVisualState
    let onRequestFrameJump: () -> Void
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onUserNavigationStarted: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubToFrame: ((Int, Bool) -> Void)?
    let activeSubtitleText: String
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    var verticalScale: CGFloat = 1
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        BorderPanel(title: AppUIStrings.timelinePanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let totalFrames = max(timelineTotalFrames, 1)
                let rulerHeight = TimelineWaveformPlayheadMetrics.scaledRulerHeight(verticalScale: verticalScale)
                let rulerDividerHeight = TimelineWaveformPlayheadMetrics.rulerDividerHeight
                let waveformPanelHeight = max(1, proxy.size.height - rulerHeight - rulerDividerHeight)
                let waveformPlayheadCenterY = TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
                    canvasHeight: waveformPanelHeight,
                    lineEndY: nil,
                    verticalScale: verticalScale
                ) + rulerHeight + rulerDividerHeight

                TimelineViewportCanvas(
                    videoState: videoState,
                    totalFrames: totalFrames,
                    zoomState: $zoomState,
                    viewportState: $viewportState,
                    followsPlaybackCentered: followsPlaybackCentered,
                    circleY: waveformPlayheadCenterY,
                    allowsPan: false,
                    allowsPinch: false,
                    playheadVisualState: playheadVisualState,
                    isPlayheadSnapped: isPlayheadSnapped,
                    scrubGesturePriority: .highPriority,
                    onUserNavigationStarted: onUserNavigationStarted,
                    onScrubFrame: onScrubToFrame,
                    onPlayheadScrubActivityChanged: onPlayheadScrubActivityChanged,
                    onPlayheadLongPress: onRequestFrameJump,
                    activeSubtitleText: activeSubtitleText,
                    diagnosticSurfaceRole: "waveform_panel",
                    playTimePublisher: playTimePublisher
                ) { layout, size in
                    VStack(alignment: .leading, spacing: 0) {
                        rulerLayer(
                            layout: layout,
                            totalFrames: totalFrames,
                            rulerHeight: rulerHeight,
                            dividerHeight: rulerDividerHeight
                        )
                        waveformLayer(
                            layout: layout,
                            totalFrames: totalFrames,
                            waveformHeight: waveformPanelHeight
                        )
                    }
                    .frame(width: layout.contentWidth, height: size.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
        }
        .overlay(alignment: .topLeading) {
            AccessibilitySentinel(
                label: AppUIStrings.timelinePanelTitle,
                value: "\(cache.descriptor.sourcePeakCount) peaks | \(cache.levels.count) cache levels | waveform \(loadState.accessibilityValue) | \(TimelinePlayerSync.accessibilityValue(for: videoState))",
                identifier: "panel.timeline"
            )
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
    }

    private func rulerLayer(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        rulerHeight: CGFloat,
        dividerHeight: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TimelineRulerView(
                videoState: videoState,
                totalFrames: totalFrames,
                layout: layout
            )
            .frame(width: layout.viewportWidth, height: rulerHeight)
            DividerLine()
                .frame(height: dividerHeight)
        }
        .frame(width: layout.viewportWidth, height: rulerHeight + dividerHeight, alignment: .leading)
        // 삭제 금지: zoom/pan 중에도 ruler header는 visible viewport에 고정되어야 한다.
        // 이 보정을 지우면 확대 시 ruler가 content offset에 밀려 사라져 보인다.
        .offset(x: -layout.contentOffsetX)
        .frame(width: layout.contentWidth, height: rulerHeight + dividerHeight, alignment: .leading)
    }

    private func waveformLayer(
        layout: TimelineViewportLayout,
        totalFrames: Int,
        waveformHeight: CGFloat
    ) -> some View {
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.clear)
            if cache.isEmpty {
                if loadState.isLoading {
                    Text(AppUIStrings.loadingWaveformMessage)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.faintText)
                        .frame(width: layout.viewportWidth, height: waveformHeight)
                        .offset(x: -layout.contentOffsetX)
                } else if loadState.usesFallbackTimeline {
                    WaveformFallbackTimelineView(
                        totalFrames: totalFrames,
                        fps: videoState.fps,
                        layout: layout
                    )
                    .frame(width: layout.viewportWidth, height: waveformHeight)
                } else {
                    Text(AppUIStrings.emptyWaveformMessage)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.faintText)
                        .frame(width: layout.viewportWidth, height: waveformHeight)
                        .offset(x: -layout.contentOffsetX)
                }
            } else {
                // *****************************************************************
                // * WARNING: NEVER CHANGE waveformDuration to timelineDuration!  *
                // * Using timelineDuration here will cause the waveform to stretch *
                // * and drift out of sync with audio playback when subtitle segments*
                // * extend beyond the video duration. Always use the true audio   *
                // * duration (cache.descriptor.duration) here.                    *
                // *****************************************************************
                DetailedWaveformView(
                    cache: cache,
                    speechRanges: speechRanges,
                    visibleRange: layout.visibleTimeRange(duration: timelineDuration),
                    waveformDuration: cache.descriptor.duration
                )
                .frame(width: layout.viewportWidth, height: waveformHeight)
                .offset(x: -layout.contentOffsetX)
            }
        }
        .frame(width: layout.contentWidth, height: waveformHeight, alignment: .topLeading)
    }
}
