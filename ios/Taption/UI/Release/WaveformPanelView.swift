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
                let waveformPlayheadCenterY = TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
                    canvasHeight: max(1, proxy.size.height),
                    lineEndY: nil,
                    verticalScale: verticalScale
                )

                ZStack(alignment: .topLeading) {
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
                        let rulerHeight = TimelineWaveformPlayheadMetrics.scaledRulerHeight(verticalScale: verticalScale)
                        let rulerDividerHeight = TimelineWaveformPlayheadMetrics.rulerDividerHeight
                        let waveformHeight = max(1, size.height - rulerHeight - rulerDividerHeight)
                        VStack(alignment: .leading, spacing: 0) {
                            VStack(alignment: .leading, spacing: 0) {
                                TimelineRulerView(
                                    videoState: videoState,
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                    .frame(width: layout.viewportWidth, height: rulerHeight)
                                DividerLine()
                            }
                            .frame(width: layout.viewportWidth, alignment: .leading)
                            // 삭제 금지: zoom/pan 중에도 ruler header는 visible viewport에 고정되어야 한다.
                            // 이 보정을 지우면 확대 시 ruler가 content offset에 밀려 사라져 보인다.
                            .offset(x: -layout.contentOffsetX)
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
                                speechRegionProgressBar
                            }
                        }
                        .contentShape(Rectangle())
                    }
                }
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

    @ViewBuilder
    private var speechRegionProgressBar: some View {
        if case .loading(_, let progress) = speechRegionLoadState {
            let resolvedProgress = max(progress, speechRegionDisplayProgress)
            let clampedProgress = max(0, min(1, resolvedProgress))
            let percent = Int((clampedProgress * 100).rounded())
            VStack(alignment: .leading, spacing: 4) {
                Text("\(AppUIStrings.settingsWaveformVADTitle) \(percent)%")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(editorInterfaceSettings.palette.border.opacity(0.42))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(editorInterfaceSettings.palette.accentPrimaryStroke)
                            .frame(width: max(3, proxy.size.width * clampedProgress))
                    }
                }
                .frame(height: 5)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(width: 178)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(editorInterfaceSettings.palette.panelBackground.opacity(0.9))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(editorInterfaceSettings.palette.border.opacity(0.9), lineWidth: 1)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            .padding(.trailing, 8)
            .padding(.bottom, 8)
            .animation(.linear(duration: 0.16), value: clampedProgress)
            .accessibilityLabel("\(AppUIStrings.settingsWaveformVADTitle) loading")
            .accessibilityValue("\(percent) percent")
        }
    }

}
