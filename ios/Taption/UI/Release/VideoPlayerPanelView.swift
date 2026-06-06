import SwiftUI
import Combine

struct VideoPlayerPanelView: View {
    let player: AVPlayer?
    let videoState: VideoPresentationState
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let activeSubtitleText: String
    let subtitleStyleSettings: SubtitleStyleSettings
    var activeSubtitleSegment: SubtitleSegment? = nil
    var isPremiumActive: Bool = false
    let shouldInterceptEditingDismiss: Bool
    let onDismissEditingTouch: () -> Void
    let onTogglePlayback: () -> Void
    let onSeekZero: () -> Void
    let onRequestFrameJump: () -> Void
    let onRequestVideoInfo: () -> Void
    @State private var transientCenterOverlaySymbolName: String?
    @State private var transientCenterOverlayVisible = false
    @State private var transientCenterOverlayScale: CGFloat = 0.82
    @State private var centerOverlaySequence = 0
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var volume: Float = 1.0
    @State private var isVolumeInteracting = false

    var body: some View {
        BorderPanel(title: AppUIStrings.videoPanelTitle, showsTitle: false, drawsBorder: false) {
            GeometryReader { proxy in
                let compact = proxy.size.width < 520
                let chromeStyle = editorInterfaceSettings.palette
                let videoContentRect = SubtitleOverlayPresentationMetrics.aspectFitRect(
                    contentSize: videoState.resolution,
                    in: CGRect(origin: .zero, size: proxy.size)
                )

                ZStack {
                    Rectangle()
                        .fill(chromeStyle.panelBackgroundAlt)
                    if let player {
                        LightweightVideoPlayerView(player: player)
                            .clipped()
                    } else if isVideoLoaded {
                        Text(AppUIStrings.videoReadyMessage)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(chromeStyle.secondaryText)
                    } else {
                        Text(AppUIStrings.emptyVideoMessage)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(chromeStyle.secondaryText)
                    }

                    if !activeSubtitleText.isEmpty,
                       videoContentRect.width > 0,
                       videoContentRect.height > 0 {
                        let subtitleHorizontalInset = SubtitleOverlayPresentationMetrics.outerHorizontalInset(
                            containerWidth: videoContentRect.width,
                            containerHeight: videoContentRect.height
                        )
                        let subtitleBottomInset = SubtitleOverlayPresentationMetrics.bottomInset(
                            containerWidth: videoContentRect.width,
                            containerHeight: videoContentRect.height
                        )
                        VStack {
                            Spacer()
                            StyledSubtitleTextView(
                                text: activeSubtitleText,
                                settings: subtitleStyleSettings,
                                compact: compactOverlay,
                                speaker: activeSubtitleSegment?.speaker,
                                speakerLineAssignments: activeSubtitleSegment?.speakerLineAssignments,
                                isPremiumActive: isPremiumActive,
                                backgroundFitReferenceWidth: max(0, videoContentRect.width - (subtitleHorizontalInset * 2)),
                                presentationContainerWidth: videoContentRect.width,
                                presentationContainerHeight: videoContentRect.height
                            )
                                .padding(.horizontal, subtitleHorizontalInset)
                                .padding(.bottom, subtitleBottomInset)
                        }
                        .frame(width: videoContentRect.width, height: videoContentRect.height)
                        .position(x: videoContentRect.midX, y: videoContentRect.midY)
                        .clipped()
                        .allowsHitTesting(false)
                    }

                    if isVideoLoaded {
                        HStack {
                            Spacer()
                            VerticalVolumeSlider(player: player, volume: $volume, isInteracting: $isVolumeInteracting)
                                .opacity(isVolumeInteracting ? 1.0 : 0.5)
                                .animation(.easeInOut(duration: 0.2), value: isVolumeInteracting)
                                .padding(.trailing, compact ? 8 : 16)
                        }
                        .allowsHitTesting(true)
                    }
                }
                .onChange(of: volume) { _, newValue in
                    player?.volume = newValue
                }
                .onAppear {
                    if let player {
                        volume = player.volume
                    }
                }
                .onChange(of: player) { _, newPlayer in
                    if let newPlayer {
                        volume = newPlayer.volume
                    }
                }
                .overlay {
                    ZStack {
                        Button(action: handleCenterPlaybackToggle) {
                            Rectangle()
                                .fill(Color.white.opacity(0.001))
                                .frame(
                                    width: min(proxy.size.width * 0.56, compact ? 176 : 250),
                                    height: min(proxy.size.height * 0.52, compact ? 108 : 168)
                                )
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(!isVideoLoaded)
                        .accessibilityLabel(AppUIStrings.videoCenterPlaybackToggleTitle)
                        .accessibilityIdentifier("button.video.center_toggle")

                        if let symbolName = effectiveCenterOverlaySymbolName {
                            CenterPlaybackOverlayView(systemName: symbolName, compact: compact)
                                .opacity(effectiveCenterOverlayOpacity)
                                .scaleEffect(effectiveCenterOverlayScale)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                                .accessibilityIdentifier("overlay.video.center_playback")
                        }
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    VideoSourceStatusView(
                        videoState: videoState,
                        isVideoLoaded: isVideoLoaded,
                        compact: compact,
                        onRequestVideoInfo: onRequestVideoInfo
                    )
                    .frame(
                        width: min(max(proxy.size.width * 0.42, compact ? 120 : 148), compact ? 170 : 250),
                        alignment: .trailing
                    )
                    .padding(.trailing, compact ? 8 : 10)
                    .padding(.bottom, compact ? 8 : 10)
                }
                .overlay(alignment: .topLeading) {
                    Button(AppUIStrings.seekZeroTitle) {
                        onSeekZero()
                    }
                    .font(.system(size: 1))
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                    .disabled(!isVideoLoaded)
                    .accessibilityIdentifier("button.video.seek_zero")
                }
                .overlay {
                    VideoWidgetEditingDismissOverlay(
                        isActive: shouldInterceptEditingDismiss,
                        onDismiss: onDismissEditingTouch
                    )
                }
                .accessibilityIdentifier("panel.video_player")
            }
        }
    }

    private var compactOverlay: Bool {
        UIScreen.main.bounds.width < 760
    }

    private var forcedCenterOverlaySymbolName: String? {
        switch ProcessInfo.processInfo.environment["AISS_FORCE_VIDEO_PLAYBACK_TAP_OVERLAY"]?.lowercased() {
        case "play":
            "play.fill"
        case "pause":
            "pause.fill"
        default:
            nil
        }
    }

    private var effectiveCenterOverlaySymbolName: String? {
        forcedCenterOverlaySymbolName ?? transientCenterOverlaySymbolName
    }

    private var effectiveCenterOverlayOpacity: Double {
        forcedCenterOverlaySymbolName == nil ? (transientCenterOverlayVisible ? 1 : 0) : 1
    }

    private var effectiveCenterOverlayScale: CGFloat {
        forcedCenterOverlaySymbolName == nil ? transientCenterOverlayScale : 1
    }

    private func handleCenterPlaybackToggle() {
        guard isVideoLoaded else { return }
        showCenterPlaybackOverlay(symbolName: isPlaying ? "pause.fill" : "play.fill")
        onTogglePlayback()
    }

    private func showCenterPlaybackOverlay(symbolName: String) {
        centerOverlaySequence += 1
        let sequence = centerOverlaySequence
        transientCenterOverlaySymbolName = symbolName
        transientCenterOverlayVisible = false
        transientCenterOverlayScale = 0.82

        withAnimation(.easeOut(duration: 0.08)) {
            transientCenterOverlayVisible = true
        }
        withAnimation(.spring(response: 0.24, dampingFraction: 0.68)) {
            transientCenterOverlayScale = 1
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
            guard centerOverlaySequence == sequence else { return }
            withAnimation(.easeOut(duration: 0.24)) {
                transientCenterOverlayVisible = false
                transientCenterOverlayScale = 1.06
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.72) {
            guard centerOverlaySequence == sequence else { return }
            transientCenterOverlaySymbolName = nil
            transientCenterOverlayScale = 0.82
        }
    }
}

struct VideoWidgetEditingDismissOverlay: View {
    let isActive: Bool
    let onDismiss: () -> Void

    var body: some View {
        Rectangle()
            .fill(Color.white.opacity(0.001))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { _ in
                        onDismiss()
                    }
            )
            .allowsHitTesting(isActive)
            .accessibilityHidden(true)
    }
}

struct CenterPlaybackOverlayView: View {
    let systemName: String
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: compact ? 28 : 34, weight: .bold))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.94))
            .frame(width: compact ? 68 : 82, height: compact ? 68 : 82)
            .background(editorInterfaceSettings.palette.panelBackground.opacity(0.70))
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 18 : 22)
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: compact ? 18 : 22))
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 12, x: 0, y: 6)
    }
}

struct PlaybackPositionBadgeView: View {
    let timeText: String
    let frameText: String
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(timeText)
                .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.92))
                .lineLimit(1)
                .minimumScaleFactor(0.76)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("label.video.time")

            Text(frameText)
                .font(.system(size: fontSize, weight: .heavy, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("label.video.frame")
        }
        .padding(.horizontal, compact ? 6 : 8)
        .frame(width: compact ? 88 : 112, height: 34, alignment: .topLeading)
        .background(Color.black.opacity(0.5))
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.accentPrimaryOutline, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("label.video.position")
    }

    private var fontSize: CGFloat {
        compact ? 8 : 9
    }
}

struct VideoSourceStatusView: View {
    let videoState: VideoPresentationState
    let isVideoLoaded: Bool
    var compact = false
    let onRequestVideoInfo: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button(action: onRequestVideoInfo) {
            GeometryReader { proxy in
                let displayContent = VideoSourceStatusDisplayPolicy.content(
                    infoText: videoState.sourceInfoText,
                    sourceName: videoState.sourceName,
                    availableWidth: proxy.size.width
                )

                VStack(alignment: .trailing, spacing: displayContent.infoText == nil ? 0 : 2) {
                    if let infoText = displayContent.infoText {
                        Text(uiText(infoText))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .accessibilityIdentifier("label.video.info")
                    }

                    if !displayContent.sourceNameText.isEmpty {
                        Text(displayContent.sourceNameText)
                            .font(.system(size: 10, weight: .bold, design: .default))
                            .foregroundStyle(isVideoLoaded ? editorInterfaceSettings.palette.primaryText.opacity(0.94) : editorInterfaceSettings.palette.mutedText)
                            .lineLimit(1)
                            .minimumScaleFactor(displayContent.usesTruncatedSourceName ? 1 : 0.78)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .layoutPriority(1)
                            .accessibilityIdentifier("label.video.filename")
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(!isVideoLoaded)
        .frame(maxWidth: .infinity, minHeight: compact ? 30 : 36, alignment: .trailing)
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.videoInfoTitle))
        .accessibilityIdentifier("button.video.info")
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VerticalVolumeSlider: View {
    let player: AVPlayer?
    @Binding var volume: Float
    @Binding var isInteracting: Bool

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: volume == 0 ? "speaker.slash.fill" : (volume < 0.33 ? "speaker.1.fill" : (volume < 0.66 ? "speaker.2.fill" : "speaker.3.fill")))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
                .onTapGesture {
                    let newVolume: Float
                    if volume > 0 {
                        newVolume = 0
                    } else {
                        newVolume = 0.5
                    }
                    volume = newVolume
                    player?.volume = newVolume
                }

            // Slider Track
            GeometryReader { geom in
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 5)

                    Capsule()
                        .fill(Color.white)
                        .frame(width: 5, height: geom.size.height * CGFloat(volume))
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            isInteracting = true
                            let height = geom.size.height
                            guard height > 0 else { return }
                            let progress = 1.0 - (val.location.y / height)
                            let newVolume = Float(max(0.0, min(1.0, progress)))
                            volume = newVolume
                            player?.volume = newVolume
                        }
                        .onEnded { _ in
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                isInteracting = false
                            }
                        }
                )
            }
            .frame(width: 20, height: 90)
        }
        .padding(6)
        .background(Color.black.opacity(0.3))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

