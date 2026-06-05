import AVFoundation
import Combine
import SwiftUI
import QuartzCore
import UIKit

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

private struct VideoWidgetEditingDismissOverlay: View {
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

private struct CenterPlaybackOverlayView: View {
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

private struct PlaybackPositionBadgeView: View {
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

private struct VideoSourceStatusView: View {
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

struct VideoInfoDetailPopupView: View {
    let videoState: VideoPresentationState
    let onDismiss: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 16) {
                Text(uiText(AppUIStrings.videoInfoTitle))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                VStack(alignment: .leading, spacing: 10) {
                    ForEach(videoState.videoInfoDetailSections) { section in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(uiText(section.title))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                .padding(.bottom, 6)
                            VStack(spacing: 0) {
                                ForEach(Array(stride(from: 0, to: section.rows.count, by: 2)), id: \.self) { rowIndex in
                                    HStack(alignment: .top, spacing: 18) {
                                        videoInfoCell(section.rows[rowIndex])
                                        if rowIndex + 1 < section.rows.count {
                                            videoInfoCell(section.rows[rowIndex + 1])
                                        } else {
                                            Spacer(minLength: 0)
                                                .frame(maxWidth: .infinity)
                                        }
                                    }
                                    .padding(.vertical, 9)
                                    .overlay(alignment: .bottom) {
                                        Rectangle()
                                            .fill(editorInterfaceSettings.palette.divider.opacity(rowIndex + 2 >= section.rows.count ? 0 : 1))
                                            .frame(height: 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 620, alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.popupBorder.opacity(0.6), lineWidth: 1))
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 10)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.video.info")
            .padding(.horizontal, 16)
        }
    }

    private func videoInfoCell(_ row: VideoInfoDetailRow) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(uiText(row.title))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .lineLimit(1)

            Text(uiText(row.value))
                .font(.system(size: 12, weight: .bold, design: valueFontDesign(for: row)))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.92))
                .lineLimit(allowsWrappedValue(for: row) ? 2 : 1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("label.video.info.\(row.id)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func valueFontDesign(for row: VideoInfoDetailRow) -> Font.Design {
        ["file", "camera", "codec", "audio", "audio_format", "hdr"].contains(row.id) ? .default : .monospaced
    }

    private func allowsWrappedValue(for row: VideoInfoDetailRow) -> Bool {
        // 삭제 금지: video info values should wrap to two lines at most so the popup stays compact.
        true
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}

struct VideoFrameJumpPopupView: View {
    @State private var draft: VideoFrameJumpDraftState

    let onPreview: (Int) -> Void
    let onCancel: (Int) -> Void
    let onCommit: (Int) -> Void

    init(
        draft: VideoFrameJumpDraftState,
        onPreview: @escaping (Int) -> Void,
        onCancel: @escaping (Int) -> Void,
        onCommit: @escaping (Int) -> Void
    ) {
        _draft = State(initialValue: draft)
        self.onPreview = onPreview
        self.onCancel = onCancel
        self.onCommit = onCommit
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.58)
                .ignoresSafeArea()
                .onTapGesture {
                    onCancel(draft.originalFrame)
                }

            VStack(alignment: .leading, spacing: 14) {
                Text(AppUIStrings.frameJumpTitle)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(Color.white)

                Text(AppUIStrings.frameJumpRangeTitle(draft.frameRangeText))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.62))

                HStack(spacing: 10) {
                    RepeatingFrameStepButton(title: "<", delta: -1) { delta in
                        mutateDraft { draft in
                            draft.step(delta)
                        }
                    }
                    FrameJumpValueDisplayView(draft: draft)

                    RepeatingFrameStepButton(title: ">", delta: 1) { delta in
                        mutateDraft { draft in
                            draft.step(delta)
                        }
                    }
                }

                Text("\(draft.timeText) | F \(draft.displayFrame) / \(draft.totalFrames)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color.cyan.opacity(0.92))
                    .accessibilityIdentifier("label.video.frame_jump_preview")

                FrameJumpNumericPadView(
                    onDigit: { digit in
                        mutateDraft { $0.enterDigit(digit) }
                    },
                    onClear: {
                        mutateDraft { $0.clear() }
                    },
                    onDelete: {
                        mutateDraft { $0.backspace() }
                    }
                )

                HStack(spacing: 10) {
                    Spacer()
                    Button(AppUIStrings.frameJumpOKTitle) {
                        if let frame = draft.committedFrame {
                            onCommit(frame)
                        }
                    }
                    .buttonStyle(FrameJumpActionButtonStyle(accented: true))
                    .disabled(!draft.canCommit)
                    .accessibilityIdentifier("button.video.frame_jump.ok")
                }
            }
            .padding(18)
            .frame(width: 360)
            .background(Color.black.opacity(0.96))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.cyan.opacity(0.34), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("popup.video.frame_jump")
        }
    }

    private func mutateDraft(_ mutation: (inout VideoFrameJumpDraftState) -> Void) {
        let previousFrame = draft.committedFrame
        mutation(&draft)
        guard let previewFrame = draft.committedFrame,
              previewFrame != previousFrame else {
            return
        }
        onPreview(previewFrame)
    }
}

private struct FrameJumpValueDisplayView: View {
    let draft: VideoFrameJumpDraftState

    var body: some View {
        let displayText = draft.frameText.isEmpty
            ? AppUIStrings.frameJumpInputPlaceholder
            : draft.frameText
        let foreground = draft.frameText.isEmpty
            ? Color.white.opacity(0.42)
            : Color.white
        let background = draft.isPrimedForReplacement
            ? Color.cyan.opacity(0.18)
            : Color.white.opacity(0.045)
        let strokeColor = draft.isPrimedForReplacement
            ? Color.cyan.opacity(0.9)
            : Color.cyan.opacity(0.42)

        return Text(displayText)
            .font(.system(size: 24, weight: .bold, design: .monospaced))
            .foregroundStyle(foreground)
            .frame(width: 168, height: 44)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(strokeColor, lineWidth: 1)
            )
            .accessibilityLabel(AppUIStrings.frameJumpTitle)
            .accessibilityValue(displayText)
            .accessibilityIdentifier("label.video.frame_jump_input")
    }
}

private struct FrameJumpNumericPadView: View {
    let onDigit: (Int) -> Void
    let onClear: () -> Void
    let onDelete: () -> Void

    private let rows = [
        [7, 8, 9],
        [4, 5, 6],
        [1, 2, 3]
    ]

    var body: some View {
        VStack(spacing: 8) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(row, id: \.self) { digit in
                        FrameJumpNumericPadButton(
                            title: "\(digit)",
                            accessibilityID: "button.video.frame_jump.digit.\(digit)",
                            action: {
                                onDigit(digit)
                            }
                        )
                    }
                }
            }

            HStack(spacing: 8) {
                FrameJumpNumericPadButton(
                    title: AppUIStrings.frameJumpClearTitle,
                    accessibilityID: "button.video.frame_jump.clear",
                    compactLabel: true,
                    action: onClear
                )
                FrameJumpNumericPadButton(
                    title: "0",
                    accessibilityID: "button.video.frame_jump.digit.0",
                    action: {
                        onDigit(0)
                    }
                )
                FrameJumpNumericPadButton(
                    title: "⌫",
                    accessibilityID: "button.video.frame_jump.delete",
                    action: onDelete
                )
            }
        }
    }
}

private struct FrameJumpNumericPadButton: View {
    let title: String
    let accessibilityID: String
    var compactLabel = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: compactLabel ? 13 : 20, weight: .bold, design: compactLabel ? .default : .monospaced))
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Color.white.opacity(0.05))
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.18), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }
}

private struct RepeatingFrameStepButton: View {
    let title: String
    let delta: Int
    let onStep: (Int) -> Void

    @State private var repeatTimer: Timer?
    @State private var isPressed = false

    var body: some View {
        Text(title)
            .font(.system(size: 18, weight: .heavy, design: .monospaced))
            .foregroundStyle(Color.white)
            .frame(width: 46, height: 44)
            .background(Color.white.opacity(isPressed ? 0.12 : 0.045))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(0.22), lineWidth: 1))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        beginRepeatIfNeeded()
                    }
                    .onEnded { _ in
                        endRepeat()
                    }
            )
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(title)
            .accessibilityIdentifier(delta < 0 ? "button.video.frame_jump.decrement" : "button.video.frame_jump.increment")
            .onDisappear(perform: endRepeat)
    }

    private func beginRepeatIfNeeded() {
        guard !isPressed else { return }
        isPressed = true
        onStep(delta)
        repeatTimer?.invalidate()
        repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { _ in
            onStep(delta)
        }
    }

    private func endRepeat() {
        isPressed = false
        repeatTimer?.invalidate()
        repeatTimer = nil
    }
}

private struct FrameJumpActionButtonStyle: ButtonStyle {
    var accented = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(accented ? Color.black : Color.white.opacity(0.92))
            .frame(width: 82, height: 36)
            .background(accented ? Color.cyan.opacity(configuration.isPressed ? 0.72 : 0.92) : Color.white.opacity(configuration.isPressed ? 0.12 : 0.04))
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(Color.white.opacity(accented ? 0.08 : 0.22), lineWidth: 1))
    }
}

struct WaveformPanelView: View {
    let cache: WaveformLowResolutionCache
    let loadState: WaveformLoadState
    let speechRanges: [WaveformSpeechRange]
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let timelineDuration: TimeInterval
    let isPlaying: Bool
    let playheadVisualState: PlayheadVisualState
    let onRequestFrameJump: () -> Void
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onUserNavigationStarted: () -> Void
    let onPlayheadScrubActivityChanged: (Bool) -> Void
    let onScrubToFrame: ((Int, Bool) -> Void)?
    let activeSubtitleText: String
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        BorderPanel(title: AppUIStrings.timelinePanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let totalFrames = max(timelineTotalFrames, 1)
                let waveformPlayheadCenterY = TimelineWaveformPlayheadMetrics.waveformHandleCenterY(
                    canvasHeight: max(1, proxy.size.height),
                    lineEndY: nil
                )

                ZStack(alignment: .topLeading) {
                    TimelineViewportCanvas(
                        videoState: videoState,
                        totalFrames: totalFrames,
                        zoomState: $zoomState,
                        viewportState: $viewportState,
                        followsPlaybackCentered: isPlaying,
                        circleY: waveformPlayheadCenterY,
                        allowsPan: false,
                        allowsPinch: false,
                        playheadVisualState: playheadVisualState,
                        scrubGesturePriority: .highPriority,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubToFrame,
                        onPlayheadScrubActivityChanged: onPlayheadScrubActivityChanged,
                        onPlayheadLongPress: onRequestFrameJump,
                        activeSubtitleText: activeSubtitleText
                    ) { layout, size in
                        let rulerHeight = TimelineWaveformPlayheadMetrics.rulerHeight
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
                                    DetailedWaveformView(
                                        cache: cache,
                                        speechRanges: speechRanges,
                                        visibleRange: layout.visibleTimeRange(duration: timelineDuration),
                                        waveformDuration: timelineDuration
                                    )
                                        .frame(width: layout.viewportWidth, height: waveformHeight)
                                        .offset(x: -layout.contentOffsetX)
                                }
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

}

struct SubtitleSegmentsPanelView: View {
    fileprivate static let subtitlePlayheadLineEndY: CGFloat = 126

    let subtitles: [SubtitleSegment]
    let videoState: VideoPresentationState
    let timelineTotalFrames: Int
    let isVideoLoaded: Bool
    let isPremiumActive: Bool
    let isBetaMode: Bool
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let selectionFocusToken: String?
    let navigationFocusFrame: Int?
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let editingSubtitleID: UUID?
    let splitPreview: SubtitleSegmentSplitPreview?
    let subtitleSplitDraft: SubtitleSplitDraftState?
    let silencePlayheadAddDraft: SilencePlayheadAddDraftState?
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?
    let subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?
    let playheadVisualState: PlayheadVisualState
    let showsPlayheadLine: Bool
    let voiceScriptState: VoiceScriptAuthoringState
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginSubtitleTextEditing: (UUID) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onTimelineTextFocusChanged: (UUID, Bool) -> Void
    let onRequestSubtitleSplit: (UUID, Int) -> Void
    let onCancelSubtitleSplit: () -> Void
    let onSubtitleSplitCursorChanged: (Int) -> Void
    let onConfirmSubtitleSplit: (String, String) -> Void
    let onCancelSilencePlayheadAdd: () -> Void
    let onConfirmSilencePlayheadAdd: (SilencePlayheadAddDirection) -> Void
    let onCancelSubtitleMergeProposal: () -> Void
    let onConfirmSubtitleMerge: () -> Void
    let onConfirmSubtitleOverwrite: () -> Void
    let onConfirmDeleteSubtitleMergeProposal: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onConfirmSubtitleSelectionMerge: () -> Void
    let onConfirmSubtitleSelectionOverwrite: () -> Void
    let onConfirmDeleteSubtitleSelection: () -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onAssignNextSpeaker: (UUID) -> Void
    let onScrubToFrame: (Int, Bool) -> Void
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onSelectPreviousVoiceScriptSegment: () -> Void
    let onSelectNextVoiceScriptSegment: () -> Void
    let onRestartVoiceScriptRecording: () -> Void
    let onToggleVoiceScriptRecording: () -> Void
    let onFocusViewportCenterFrame: (Int, Bool) -> Void
    let onTrackpadTouchShouldDismissEditing: () -> Bool
    let onTrackpadDoubleTap: () -> Void
    let onTrackpadTwoFingerSliceTriggered: () -> Void
    let onTrackpadTwoFingerSliceVisualOffsetChanged: (CGFloat) -> Void
    let onTrackpadPlayheadScrubToFrame: (Int, Bool) -> Void
    let onTrackpadPlayheadMovementModeChanged: (Bool) -> Void
    let forceTrackpadPlayheadMovementMode: Bool
    let onUserNavigationStarted: () -> Void
    let isVoiceInputPanelVisible: Bool
    let isVoiceInputBoundaryPanelVisible: Bool
    let voiceInputBoundaryDraft: VoiceInputBoundaryDraftState
    let voiceInputMenuState: VoiceInputMenuState
    let voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?
    let voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?
    let onOpenVideoFromVoicePanel: () -> Void
    let onMarkVoiceInputBoundaryStart: () -> Void
    let onStartVoiceInputLiveVADPanel: () -> Void
    let onStartVoiceInputLiveVADCapture: () -> Void
    let onStopVoiceInputLiveVADCapture: () -> Void
    let onStartVoiceScriptAuthoringFromPanel: () -> Void
    let onCreateTemporaryVoiceInputSegment: () -> Void
    let onStartVoiceInputSpeechSession: () -> Void
    let onStopVoiceInputSpeechSession: () -> Void
    let onConfirmVoiceInputSpeechSession: () -> Void
    let onCancelVoiceInputPanels: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        BorderPanel(title: AppUIStrings.subtitleSegmentsPanelTitle, showsTitle: false) {
            GeometryReader { proxy in
                let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
                let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
                let metrics = SubtitleSegmentsPanelLayoutMetrics.resolve(
                    for: proxy.size.height,
                    trackHeightOverride: segmentBlockHeight + 6,
                    isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
                )
                VStack(spacing: 0) {
                    SubtitleFrameTrackView(
                        subtitles: subtitles,
                        videoState: videoState,
                        totalFrames: timelineTotalFrames,
                        activeSubtitleID: activeSubtitleID,
                        selectedSubtitleID: selectedSubtitleID,
                        baseOverlappingSubtitleIDs: overlappingSubtitleIDs,
                        unsavedSubtitleChanges: unsavedSubtitleChanges,
                        selectionFocusToken: selectionFocusToken,
                        navigationFocusFrame: navigationFocusFrame,
                        isPlaying: isPlaying,
                        editingSubtitleID: editingSubtitleID,
                        splitPreview: splitPreview,
                        silencePlayheadAddDraft: silencePlayheadAddDraft,
                        subtitleMergeProposal: subtitleMergeProposal,
                        subtitleSelectionActionState: subtitleSelectionActionState,
                        subtitleSelectionMoveState: subtitleSelectionMoveState,
                        playheadVisualState: playheadVisualState,
                        showsPlayheadLine: showsPlayheadLine,
                        interactionState: touchWidgetPopupInteractionState,
                        trackHeight: metrics.trackHeight,
                        zoomState: $zoomState,
                        viewportState: $viewportState,
                        onTouchSelectSubtitleSegment: onTouchSelectSubtitleSegment,
                        onSelectSubtitleSegment: onSelectSubtitleSegment,
                        onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                        onRequestSilencePlayheadAdd: onRequestSilencePlayheadAdd,
                        keyboardNavigationController: keyboardNavigationController,
                        onBeginSubtitleTextEditing: onBeginSubtitleTextEditing,
                        onEditSubtitleText: onEditSubtitleText,
                        onTimelineTextFocusChanged: onTimelineTextFocusChanged,
                        onRequestSubtitleSplit: onRequestSubtitleSplit,
                        onCancelSilencePlayheadAdd: onCancelSilencePlayheadAdd,
                        onConfirmSilencePlayheadAdd: onConfirmSilencePlayheadAdd,
                        onBeginSubtitleBoundaryDrag: onBeginSubtitleBoundaryDrag,
                        onFinishSubtitleBoundaryDrag: onFinishSubtitleBoundaryDrag,
                        onCancelSubtitleBoundaryDrag: onCancelSubtitleBoundaryDrag,
                        onRequestSubtitleMergeProposal: onRequestSubtitleMergeProposal,
                        onCancelSubtitleSelectionMove: onCancelSubtitleSelectionMove,
                        onCancelSubtitleSelectionAction: onCancelSubtitleSelectionAction,
                        onBeginSubtitleSelectionMove: onBeginSubtitleSelectionMove,
                        onUpdateSubtitleSelectionMove: onUpdateSubtitleSelectionMove,
                        onFinishSubtitleSelectionMove: onFinishSubtitleSelectionMove,
                        onBeginSubtitleSegmentMove: onBeginSubtitleSegmentMove,
                        onFinishSubtitleSegmentMove: onFinishSubtitleSegmentMove,
                        onAssignNextSpeaker: onAssignNextSpeaker,
                        onRequestSubtitleSelectionActionFromDrag: onRequestSubtitleSelectionActionFromDrag,
                        onUserNavigationStarted: onUserNavigationStarted
                    )
                    .frame(height: metrics.trackHeight)
                    .overlay {
                        if subtitleSplitDraft != nil {
                            EditorTapDismissOverlay(onDismiss: onCancelSubtitleSplit)
                        }
                    }

                    SubtitleGlobalCanvasView(
                        subtitles: subtitles,
                        overlappingSubtitleIDs: overlappingSubtitleIDs,
                        videoState: videoState,
                        totalFrames: timelineTotalFrames,
                        navigationFocusFrame: navigationFocusFrame,
                        zoomState: zoomState,
                        viewportState: $viewportState,
                        followsPlaybackCentered: isPlaying,
                        onUserNavigationStarted: onUserNavigationStarted,
                        onScrubFrame: onScrubToFrame
                    )
                    .frame(height: metrics.globalCanvasHeight)
                    .overlay {
                        if isSliceDraftPresented {
                            EditorTapDismissOverlay(onDismiss: cancelPendingSliceDraft)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        AccessibilitySentinel(
                            label: "Global canvas",
                            value: overlappingSubtitleIDs.isEmpty ? "overlap 0" : "overlap \(overlappingSubtitleIDs.count)",
                            identifier: "panel.global_canvas"
                        )
                    }



                    touchWidgetArea(
                        trackpadHeight: metrics.trackpadHeight,
                        totalWidth: proxy.size.width,
                        isVoiceInputPanelVisible: isVoiceInputPanelVisible,
                        isVoiceInputBoundaryPanelVisible: isVoiceInputBoundaryPanelVisible,
                        voiceInputBoundaryDraft: voiceInputBoundaryDraft,
                        voiceInputMenuState: voiceInputMenuState,
                        voiceInputLiveVADSessionState: voiceInputLiveVADSessionState,
                        voiceInputSpeechSessionState: voiceInputSpeechSessionState,
                        onOpenVideoFromVoicePanel: onOpenVideoFromVoicePanel,
                        onMarkVoiceInputBoundaryStart: onMarkVoiceInputBoundaryStart,
                        onStartVoiceInputLiveVADPanel: onStartVoiceInputLiveVADPanel,
                        onStartVoiceInputLiveVADCapture: onStartVoiceInputLiveVADCapture,
                        onStopVoiceInputLiveVADCapture: onStopVoiceInputLiveVADCapture,
                        onStartVoiceScriptAuthoringFromPanel: onStartVoiceScriptAuthoringFromPanel,
                        onCreateTemporaryVoiceInputSegment: onCreateTemporaryVoiceInputSegment,
                        onStartVoiceInputSpeechSession: onStartVoiceInputSpeechSession,
                        onStopVoiceInputSpeechSession: onStopVoiceInputSpeechSession,
                        onCancelVoiceInputPanels: onCancelVoiceInputPanels
                    )
                }
            }
        }
        .overlay(alignment: .top) {
            // 삭제 금지: 자막 세그먼트 바로 위에 보이는 불필요한 상단 실선을 가린다.
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
        .overlay(alignment: .topLeading) {
            AccessibilitySentinel(
                label: AppUIStrings.subtitleSegmentsPanelTitle,
                value: TimelinePlayerSync.accessibilityValue(for: videoState),
                identifier: "panel.subtitle_track"
            )
        }
        .overlay(alignment: .bottom) {
            // 삭제 금지: 터치 위젯 상단 형광선과 겹쳐 보이는 회색 이중선 제거.
            // 자막 세그먼트 패널 하단 테두리는 가리고, 터치 위젯 상단 라인만 남긴다.
            Rectangle()
                .fill(editorInterfaceSettings.palette.panelBackground)
                .frame(height: 1)
        }
    }

    private var touchWidgetPopupInteractionState: TouchWidgetPopupInteractionState {
        isTouchWidgetPopupPresented ? .popupPresented : .idle
    }

    private var isTouchWidgetPopupPresented: Bool {
        subtitleSplitDraft != nil
            || silencePlayheadAddDraft != nil
            || subtitleMergeProposal != nil
            || subtitleSelectionActionState != nil
            || isVoiceInputPanelVisible
            || isVoiceInputBoundaryPanelVisible
    }

    private var isSliceDraftPresented: Bool {
        subtitleSplitDraft != nil || silencePlayheadAddDraft != nil
    }

    private func segmentToolButtons(viewportWidth: CGFloat) -> some View {
        HStack(spacing: 10) {
            SegmentToolButton(
                systemName: "plus",
                accessibilityID: "button.trackpad.zoom_in",
                accessibilityLabel: "Zoom subtitle segments in"
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_in") {
                    zoomState.zoomIn()
                }
            }
            SegmentToolButton(
                systemName: "minus",
                accessibilityID: "button.trackpad.zoom_out",
                accessibilityLabel: "Zoom subtitle segments out"
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "zoom_out") {
                    zoomState.zoomOut()
                }
            }
            SegmentToolButton(
                systemName: "triangle",
                accessibilityID: "button.trackpad.one_frame_scale",
                accessibilityLabel: "Show one-frame scale",
                iconAccentColor: zoomToolIconColor(for: .oneFrameScale)
            ) {
                updateZoom(viewportWidth: viewportWidth, tool: "one_frame_scale") {
                    zoomState.zoomToOneFrameRulerScale(
                        totalFrames: timelineTotalFrames,
                        viewportWidth: viewportWidth
                    )
                }
            }
            SegmentToolButton(
                systemName: "rectangle",
                accessibilityID: "button.trackpad.fit_timeline",
                accessibilityLabel: "Fit timeline"
            ) {
                onUserNavigationStarted()
                zoomState.fitToView()
                viewportState.resetToFit()
                logTrackpadToolInteraction("fit_timeline")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("toolbar.trackpad.zoom")
    }

    private func zoomToolIconColor(for tool: TrackpadZoomToolGlyphColorPolicy.Tool) -> Color? {
        guard let rgb = TrackpadZoomToolGlyphColorPolicy.glyphRGB(for: tool) else { return nil }
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    private func updateZoom(viewportWidth: CGFloat, tool: String, update: () -> Void) {
        onUserNavigationStarted()
        let oldViewport = TimelineViewportLayout.make(
            viewportWidth: viewportWidth,
            currentFrame: videoState.currentFrame,
            totalFrames: timelineTotalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            followsPlaybackCentered: false
        )
        update()
        alignViewportToPlayhead(
            viewportWidth: viewportWidth,
            oldContentWidth: oldViewport.contentWidth,
            oldPlayheadContentX: oldViewport.playheadContentX,
            oldPlayheadScreenX: oldViewport.playheadScreenX
        )
        logTrackpadToolInteraction(tool)
    }

    private func touchWidgetArea(
        trackpadHeight: CGFloat,
        totalWidth: CGFloat,
        isVoiceInputPanelVisible: Bool,
        isVoiceInputBoundaryPanelVisible: Bool,
        voiceInputBoundaryDraft: VoiceInputBoundaryDraftState,
        voiceInputMenuState: VoiceInputMenuState,
        voiceInputLiveVADSessionState: VoiceInputLiveVADSessionState?,
        voiceInputSpeechSessionState: VoiceSegmentSpeechInputSessionState?,
        onOpenVideoFromVoicePanel: @escaping () -> Void,
        onMarkVoiceInputBoundaryStart: @escaping () -> Void,
        onStartVoiceInputLiveVADPanel: @escaping () -> Void,
        onStartVoiceInputLiveVADCapture: @escaping () -> Void,
        onStopVoiceInputLiveVADCapture: @escaping () -> Void,
        onStartVoiceScriptAuthoringFromPanel: @escaping () -> Void,
        onCreateTemporaryVoiceInputSegment: @escaping () -> Void,
        onStartVoiceInputSpeechSession: @escaping () -> Void,
        onStopVoiceInputSpeechSession: @escaping () -> Void,
        onCancelVoiceInputPanels: @escaping () -> Void
    ) -> some View {
        let layout = TimelineTrackpadSurfaceLayout(
            totalSize: CGSize(width: totalWidth, height: trackpadHeight)
        )
        let isPlaybackWidgetAtTop = editorInterfaceSettings.playbackWidgetPosition == .topOfTouchpad
        let bottomBorderExtension = TimelineTrackpadSurfaceLayout.bottomBorderExtension(
            isPlaybackWidgetAtTop: isPlaybackWidgetAtTop
        )
        let voiceSurfaceState = TimelineTrackpadVoiceSurfaceState.resolve(
            voiceScriptIsActive: voiceScriptState.isActive,
            hasVoiceScriptRecordingSegment: voiceScriptState.recordingSegmentID != nil,
            speechSessionPhase: voiceInputSpeechSessionState?.phase,
            hasVoiceSpeechSession: voiceInputSpeechSessionState != nil,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible,
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
        )
        let speechPanelWidth = TimelineTrackpadControlColumnPolicy.speechPanelWidth(
            specialAreaWidth: layout.specialAreaFrame.width,
            mainTrackpadWidth: layout.mainTrackpadSize.width
        )
        let showsControlColumnOnLeft = TimelineTrackpadControlColumnPolicy.showsControlColumnOnLeft(
            toolColumnSide: editorInterfaceSettings.trackpadToolColumnSide
        )

        let trackpadMainArea = ZStack(alignment: .topTrailing) {
            TimelineTrackpadView(
                videoState: videoState,
                totalFrames: timelineTotalFrames,
                followsPlaybackCentered: isPlaying,
                viewportWidthOverride: totalWidth,
                showsBorder: false,
                zoomState: $zoomState,
                viewportState: $viewportState,
                interactionState: touchWidgetPopupInteractionState,
                forcePlayheadMovementMode: forceTrackpadPlayheadMovementMode,
                onTouchShouldDismissEditing: onTrackpadTouchShouldDismissEditing,
                onTrackpadFocusFrameChanged: onFocusViewportCenterFrame,
                onTrackpadDoubleTap: onTrackpadDoubleTap,
                onTwoFingerSliceTriggered: onTrackpadTwoFingerSliceTriggered,
                onTwoFingerSliceVisualOffsetChanged: onTrackpadTwoFingerSliceVisualOffsetChanged,
                onPlayheadDragFrame: onTrackpadPlayheadScrubToFrame,
                onPlayheadMovementModeChanged: onTrackpadPlayheadMovementModeChanged,
                onUserNavigationStarted: onUserNavigationStarted
            )

            if voiceSurfaceState.showsSpeechPanel, let voiceInputSpeechSessionState {
                // CORE UX: keep the special touch column visible and move the voice menu
                // left into the main touch widget area. 삭제 금지 - voice panel must not
                // replace the special button column again.
                Color.black.opacity(0.001)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onCancelVoiceInputPanels)

                VoiceInputSpeechPanelView(
                    session: voiceInputSpeechSessionState,
                    onStartListening: onStartVoiceInputSpeechSession,
                    onConfirm: onConfirmVoiceInputSpeechSession,
                    layoutStyle: .touchWidgetCompact
                )
                .frame(
                    width: speechPanelWidth,
                    height: max(1, trackpadHeight - 2),
                    alignment: .topLeading
                )
                .clipped()
                .padding(.vertical, 1)
                .padding(.trailing, 4)
            }
        }
        .frame(width: layout.mainTrackpadSize.width, height: trackpadHeight)

        let trackpadZoomToolbar = segmentToolButtons(viewportWidth: totalWidth)
            .frame(width: layout.zoomToolbarFrame.width, alignment: .trailing)
            .allowsHitTesting(!isTouchWidgetPopupPresented)
        let trackpadSpecialArea =
            ZStack(alignment: .topLeading) {
                TrackpadSpecialTouchAreaView(
                    isVideoLoaded: isVideoLoaded,
                    isPlaying: isPlaying,
                    isSelectedSubtitleLoopPlaybackActive: isSelectedSubtitleLoopPlaybackActive,
                    isBetaMode: isBetaMode,
                    mode: voiceSurfaceState.specialMode,
                    showsRecordPremiumBadge: !isPremiumActive,
                    isEnabled: voiceSurfaceState.specialAreaRemainsEnabled,
                    onTogglePlayback: togglePlaybackFromSpecialArea,
                    onToggleSelectedSubtitleLoopPlayback: toggleSelectedSubtitleLoopPlaybackFromSpecialArea,
                    onScriptPrevious: {
                        onSelectPreviousVoiceScriptSegment()
                        logTrackpadSpecialAction("script_previous")
                    },
                    onScriptNext: {
                        onSelectNextVoiceScriptSegment()
                        logTrackpadSpecialAction("script_next")
                    },
                    onScriptRestart: {
                        onRestartVoiceScriptRecording()
                        logTrackpadSpecialAction("script_restart")
                    },
                    onScriptRecordToggle: {
                        onToggleVoiceScriptRecording()
                        logTrackpadSpecialAction("script_record_toggle")
                    }
                )
                /*
                 Legacy voice popup routes disabled for now.
                 Keep these branches for later restoration, but do not run them.
                 if let voiceInputLiveVADSessionState {
                     VoiceInputLiveVADPanelView(...)
                 } else {
                     VoiceInputBoundaryPanelView(...)
                 }
                 */
            }
            .frame(width: layout.specialAreaFrame.width, height: layout.specialAreaFrame.height)

        let trackpadControlColumn = VStack(alignment: .trailing, spacing: TimelineTrackpadSurfaceLayout.controlColumnSpacing) {
            trackpadZoomToolbar
            trackpadSpecialArea
            Spacer(minLength: 0)
        }
        .padding(.top, TimelineTrackpadSurfaceLayout.controlColumnTopInset)
        .frame(width: layout.controlColumnFrame.width, height: trackpadHeight, alignment: .top)
        .background(editorInterfaceSettings.palette.touchWidgetBase)

        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                if showsControlColumnOnLeft {
                    trackpadControlColumn
                    trackpadMainArea
                } else {
                    trackpadMainArea
                    trackpadControlColumn
                }
            }

            if TouchWidgetDraftDismissPolicy.showsSilenceDraftDismissOverlay(
                hasSilencePlayheadAddDraft: silencePlayheadAddDraft != nil
            ) {
                EditorTapDismissOverlay(onDismiss: onCancelSilencePlayheadAdd)
            }

            TouchWidgetEditPopupLayer(
                subtitleSplitDraft: subtitleSplitDraft,
                subtitleMergeProposal: subtitleMergeProposal,
                subtitleSelectionActionState: subtitleSelectionActionState,
                onCancelSubtitleSplit: onCancelSubtitleSplit,
                onSubtitleSplitCursorChanged: onSubtitleSplitCursorChanged,
                onConfirmSubtitleSplit: onConfirmSubtitleSplit,
                onCancelSubtitleMergeProposal: onCancelSubtitleMergeProposal,
                onConfirmSubtitleMerge: onConfirmSubtitleMerge,
                onConfirmSubtitleOverwrite: onConfirmSubtitleOverwrite,
                onConfirmDeleteSubtitleMergeProposal: onConfirmDeleteSubtitleMergeProposal,
                onCancelSubtitleSelectionAction: onCancelSubtitleSelectionAction,
                onConfirmSubtitleSelectionMerge: onConfirmSubtitleSelectionMerge,
                onConfirmSubtitleSelectionOverwrite: onConfirmSubtitleSelectionOverwrite,
                onConfirmDeleteSubtitleSelection: onConfirmDeleteSubtitleSelection
            )
        }
        .frame(height: trackpadHeight)
        .overlay(alignment: .topLeading) {
            Rectangle()
                .stroke(editorInterfaceSettings.palette.touchWidgetBorder, lineWidth: 1)
                .frame(width: totalWidth, height: trackpadHeight + bottomBorderExtension)
                .allowsHitTesting(false)
        }
    }

    private func cancelPendingSliceDraft() {
        switch TouchWidgetDraftDismissPolicy.dismissTarget(
            hasSilencePlayheadAddDraft: silencePlayheadAddDraft != nil,
            hasSubtitleSplitDraft: subtitleSplitDraft != nil
        ) {
        case .silenceDraft:
            onCancelSilencePlayheadAdd()
        case .subtitleSplitDraft:
            onCancelSubtitleSplit()
        case .none:
            break
        }
    }

    private func alignViewportToPlayhead(
        viewportWidth: CGFloat,
        oldContentWidth: CGFloat,
        oldPlayheadContentX: CGFloat,
        oldPlayheadScreenX: CGFloat
    ) {
        guard !zoomState.isFitToView else {
            viewportState.resetToFit()
            return
        }
        viewportState.centerOnScaledContentX(
            viewportWidth: viewportWidth,
            oldContentWidth: oldContentWidth,
            newContentWidth: zoomState.contentWidth(fitting: viewportWidth),
            contentX: oldPlayheadContentX,
            contentScreenX: oldPlayheadScreenX
        )
    }

    private func logTrackpadToolInteraction(_ tool: String) {
        AutomationLogger.shared.log(
            "trackpad_zoom_tool_used",
            fields: [
                "tool": .string(tool),
                "scale": .double(zoomState.scale),
                "fit_to_view": .bool(zoomState.isFitToView),
                "status": .string("ok")
            ]
        )
    }

    private func togglePlaybackFromSpecialArea() {
        let action = isPlaying ? "pause" : "play"
        onTogglePlayback()
        logTrackpadSpecialAction(action)
    }

    private func toggleSelectedSubtitleLoopPlaybackFromSpecialArea() {
        onToggleSelectedSubtitleLoopPlayback()
        logTrackpadSpecialAction(
            isSelectedSubtitleLoopPlaybackActive
                ? "segment_loop_stop"
                : "segment_loop_start"
        )
    }

    private func logTrackpadSpecialAction(_ action: String) {
        let control = action.hasPrefix("script_") ? "script_controls" : "playback_toggle"
        AutomationLogger.shared.log(
            "trackpad_special_action_used",
            fields: [
                "action": .string(action),
                "control": .string(control),
                "status": .string("ok")
            ]
        )
    }
}


struct SubtitleSegmentsPanelLayoutMetrics: Equatable {
    static let trackpadToolTopInset: CGFloat = 5

    let trackHeight: CGFloat
    let globalCanvasHeight: CGFloat
    let trackpadHeight: CGFloat

    static func resolve(
        for height: CGFloat,
        trackHeightOverride: CGFloat? = nil,
        isPlaybackWidgetAtTop: Bool = false
    ) -> SubtitleSegmentsPanelLayoutMetrics {
        let panelHeight = height
        let desiredGlobalHeight = min(44, max(30, panelHeight * 0.10))
        let trackHeight = trackHeightOverride ?? min(max(82, panelHeight * 0.25), max(1, panelHeight - desiredGlobalHeight))
        let globalCanvasHeight = min(desiredGlobalHeight, max(1, panelHeight - trackHeight))
        let trackpadHeight = max(0, panelHeight - trackHeight - globalCanvasHeight)

        return SubtitleSegmentsPanelLayoutMetrics(
            trackHeight: trackHeight,
            globalCanvasHeight: globalCanvasHeight,
            trackpadHeight: trackpadHeight
        )
    }
}

private struct AccessibilitySentinel: View {
    let label: String
    var value: String?
    let identifier: String

    var body: some View {
        Text(label)
            .font(.system(size: 1, weight: .regular))
            .foregroundStyle(Color.white.opacity(0.01))
            .lineLimit(1)
            .frame(width: 1, height: 1)
            .clipped()
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(value ?? "")
            .accessibilityIdentifier(identifier)
    }
}

private struct TimelineRulerView: View {
    private struct SecondMarkRenderData: Identifiable {
        let second: Int
        let frame: Int
        let x: CGFloat
        let showsLabel: Bool

        var id: Int { second }
    }

    let videoState: VideoPresentationState
    let totalFrames: Int
    let layout: TimelineViewportLayout
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        GeometryReader { proxy in
            let totalFrames = max(totalFrames, 1)
            let fps = videoState.normalizedFPS
            let width = max(proxy.size.width, 1)
            let visibleFrameRange = layout.visibleFrameRange(totalFrames: totalFrames)
            let startFrame = FrameClockSync.clampedFrame(visibleFrameRange.lowerBound, totalFrames: totalFrames)
            let endFrame = max(startFrame + 1, FrameClockSync.clampedFrame(visibleFrameRange.upperBound, totalFrames: totalFrames))
            let rulerRange = startFrame...endFrame
            let frameTickFrames = TimelineRulerTickPolicy.frameTickFrames(
                visibleFrameRange: rulerRange,
                totalFrames: totalFrames,
                fps: fps,
                width: width
            )
            let secondMarks = TimelineRulerTickPolicy.secondMarks(
                visibleFrameRange: rulerRange,
                fps: fps,
                width: width
            )
            let labelSecondStep = TimelineRulerTickPolicy.labelSecondStep(
                visibleFrameRange: rulerRange,
                fps: fps,
                width: width
            )
            let firstVisibleSecond = secondMarks.first ?? 0
            let lastVisibleSecond = secondMarks.last ?? firstVisibleSecond
            let frameTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    for: frameTickFrames,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            let secondMarkRenderData: [SecondMarkRenderData] = secondMarks.map { second in
                let frame = TimelineRulerTickPolicy.secondMarkFrame(
                    second: second,
                    fps: fps,
                    totalFrames: totalFrames
                )
                let x = clampedViewportX(
                    frame: frame,
                    totalFrames: totalFrames,
                    visibleStartFrame: startFrame,
                    visibleEndFrame: endFrame,
                    width: width
                )
                return SecondMarkRenderData(
                    second: second,
                    frame: frame,
                    x: x,
                    showsLabel: TimelineRulerTickPolicy.shouldShowSecondLabel(
                        second: second,
                        firstVisibleSecond: firstVisibleSecond,
                        lastVisibleSecond: lastVisibleSecond,
                        labelStep: labelSecondStep
                    )
                )
            }
            let labelCandidates = secondMarkRenderData
                .filter(\.showsLabel)
                .map { TimelineRulerTickPolicy.SecondLabelCandidate(second: $0.second, x: $0.x) }
            let resolvedSecondLabels = TimelineRulerTickPolicy.resolvedSecondLabels(
                candidates: labelCandidates
            )
            let secondTickPixelPositions: [CGFloat] = {
                let pixels = uniquePixelPositions(
                    forXValues: secondMarkRenderData.map(\.x),
                    width: width
                )
                return pixels.isEmpty ? [0, width] : pixels
            }()
            ZStack(alignment: .topLeading) {
                Rectangle().fill(editorInterfaceSettings.palette.panelBackground)
                Canvas(rendersAsynchronously: true) { context, size in
                    var frameTickPath = Path()
                    for x in frameTickPixelPositions {
                        frameTickPath.move(to: CGPoint(x: x, y: 33))
                        frameTickPath.addLine(to: CGPoint(x: x, y: 43))
                    }
                    context.stroke(
                        frameTickPath,
                        with: .color(editorInterfaceSettings.palette.mutedText.opacity(0.76)),
                        lineWidth: 1
                    )

                    var secondTickPath = Path()
                    for x in secondTickPixelPositions {
                        secondTickPath.move(to: CGPoint(x: x, y: 18.5))
                        secondTickPath.addLine(to: CGPoint(x: x, y: 43.5))
                    }
                    context.stroke(
                        secondTickPath,
                        with: .color(editorInterfaceSettings.palette.primaryText.opacity(0.92)),
                        lineWidth: 1
                    )
                }
                .allowsHitTesting(false)

                ForEach(secondMarkRenderData) { mark in
                    if resolvedSecondLabels.contains(mark.second) {
                        Text(FrameClockSync.clockText(frame: mark.frame, fps: fps))
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.94))
                            .fixedSize()
                            .position(x: max(22, min(width - 22, mark.x)), y: 12)
                    }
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

    private func uniquePixelPositions(
        for frames: [Int],
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> [CGFloat] {
        // `frameTickFrames` / `secondMarks` are ascending, so we can de-dupe
        // adjacent rounded pixels without a Set/sort pass.
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(frames.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for frame in frames {
            let x = resolvedViewportX(
                frame: frame,
                totalFrames: totalFrames,
                visibleStartFrame: visibleStartFrame,
                visibleEndFrame: visibleEndFrame,
                width: width
            )
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private func uniquePixelPositions(
        forXValues xValues: [CGFloat],
        width: CGFloat
    ) -> [CGFloat] {
        var pixels: [CGFloat] = []
        pixels.reserveCapacity(xValues.count)
        var lastPixel: Int?
        let minPixel = -1
        let maxPixel = Int(width.rounded(.up)) + 1

        for x in xValues {
            guard x.isFinite else { continue }
            let pixel = Int(x.rounded())
            guard pixel >= minPixel && pixel <= maxPixel else { continue }
            guard lastPixel != pixel else { continue }
            pixels.append(CGFloat(pixel))
            lastPixel = pixel
        }

        return pixels
    }

    private func clampedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> CGFloat {
        let x = resolvedViewportX(
            frame: frame,
            totalFrames: totalFrames,
            visibleStartFrame: visibleStartFrame,
            visibleEndFrame: visibleEndFrame,
            width: width
        )
        guard x.isFinite else { return width / 2 }
        return min(width - 1, max(1, x))
    }

    private func resolvedViewportX(
        frame: Int,
        totalFrames: Int,
        visibleStartFrame: Int,
        visibleEndFrame: Int,
        width: CGFloat
    ) -> CGFloat {
        let rawX = layout.viewportX(frame: frame, totalFrames: totalFrames)
        if rawX.isFinite {
            return rawX
        }
        let clampedFrame = min(visibleEndFrame, max(visibleStartFrame, frame))
        let visibleSpan = max(1, visibleEndFrame - visibleStartFrame)
        let ratio = CGFloat(clampedFrame - visibleStartFrame) / CGFloat(visibleSpan)
        return width * ratio
    }
}

@MainActor
private final class TimelineDragPreviewClock: ObservableObject {
    private var displayLink: CADisplayLink?
    private var pendingBoundaryFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var pendingSegmentMoveFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    private var displayFPS = PlaybackRefreshClock.fallbackDisplayFPS
    private var isInteractionActive = false
    private var onBoundaryFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?
    private var onSegmentMoveFrameRanges: (([UUID: SubtitleBoundaryFrameRange]) -> Void)?

    func configure(
        displayFPS: Int,
        onBoundaryFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void,
        onSegmentMoveFrameRanges: @escaping ([UUID: SubtitleBoundaryFrameRange]) -> Void
    ) {
        self.displayFPS = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        self.onBoundaryFrameRanges = onBoundaryFrameRanges
        self.onSegmentMoveFrameRanges = onSegmentMoveFrameRanges
        updateDisplayLinkFrameRate()
    }

    func beginInteraction() {
        isInteractionActive = true
        startIfNeeded()
    }

    func endInteraction() {
        isInteractionActive = false
        stopIfIdle()
    }

    func scheduleBoundaryFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard pendingBoundaryFrameRanges != ranges else { return }
        pendingBoundaryFrameRanges = ranges
        startIfNeeded()
    }

    func scheduleSegmentMoveFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard pendingSegmentMoveFrameRanges != ranges else { return }
        pendingSegmentMoveFrameRanges = ranges
        startIfNeeded()
    }

    func clearBoundaryFrameRanges() {
        pendingBoundaryFrameRanges = nil
        stopIfIdle()
    }

    func clearSegmentMoveFrameRanges() {
        pendingSegmentMoveFrameRanges = nil
        stopIfIdle()
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        pendingBoundaryFrameRanges = nil
        pendingSegmentMoveFrameRanges = nil
        isInteractionActive = false
    }

    private func startIfNeeded() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(displayLinkDidTick))
        if #available(iOS 15.0, *) {
            let fps = Float(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        } else {
            link.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func updateDisplayLinkFrameRate() {
        guard let displayLink else { return }
        if #available(iOS 15.0, *) {
            let fps = Float(PlaybackRefreshClock.normalizedDisplayFPS(displayFPS))
            displayLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: fps, preferred: fps)
        } else {
            displayLink.preferredFramesPerSecond = PlaybackRefreshClock.normalizedDisplayFPS(displayFPS)
        }
    }

    private func stopIfIdle() {
        guard !isInteractionActive,
              pendingBoundaryFrameRanges == nil,
              pendingSegmentMoveFrameRanges == nil else { return }
        displayLink?.invalidate()
        displayLink = nil
    }

    @objc private func displayLinkDidTick() {
        if let ranges = pendingBoundaryFrameRanges {
            pendingBoundaryFrameRanges = nil
            onBoundaryFrameRanges?(ranges)
        }
        if let ranges = pendingSegmentMoveFrameRanges {
            pendingSegmentMoveFrameRanges = nil
            onSegmentMoveFrameRanges?(ranges)
        }
        stopIfIdle()
    }
}

private struct SubtitleFrameTrackView: View {
    let subtitles: [SubtitleSegment]
    let videoState: VideoPresentationState
    let totalFrames: Int
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let baseOverlappingSubtitleIDs: Set<UUID>
    let unsavedSubtitleChanges: SubtitleUnsavedChangeSet
    let selectionFocusToken: String?
    let navigationFocusFrame: Int?
    let isPlaying: Bool
    let editingSubtitleID: UUID?
    let splitPreview: SubtitleSegmentSplitPreview?
    let silencePlayheadAddDraft: SilencePlayheadAddDraftState?
    let subtitleMergeProposal: SubtitleSegmentMergeProposal?
    let subtitleSelectionActionState: SubtitleSegmentSelectionActionState?
    let subtitleSelectionMoveState: SubtitleSegmentSelectionActionState?
    let playheadVisualState: PlayheadVisualState
    let showsPlayheadLine: Bool
    let interactionState: TouchWidgetPopupInteractionState
    let trackHeight: CGFloat
    @Binding var zoomState: TimelineZoomState
    @Binding var viewportState: TimelineViewportState
    let onTouchSelectSubtitleSegment: (UUID) -> Void
    let onSelectSubtitleSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let onRequestSilencePlayheadAdd: (SubtitleSegment, Int) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginSubtitleTextEditing: (UUID) -> Void
    let onEditSubtitleText: (UUID, String) -> Void
    let onTimelineTextFocusChanged: (UUID, Bool) -> Void
    let onRequestSubtitleSplit: (UUID, Int) -> Void
    let onCancelSilencePlayheadAdd: () -> Void
    let onConfirmSilencePlayheadAdd: (SilencePlayheadAddDirection) -> Void
    let onBeginSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior) -> Void
    let onFinishSubtitleBoundaryDrag: (UUID, SubtitleBoundaryEdge, SubtitleBoundaryDragBehavior, Int) -> Void
    let onCancelSubtitleBoundaryDrag: () -> Void
    let onRequestSubtitleMergeProposal: (SubtitleSegmentMergeProposal) -> Void
    let onCancelSubtitleSelectionMove: () -> Void
    let onCancelSubtitleSelectionAction: () -> Void
    let onBeginSubtitleSelectionMove: (SubtitleSegmentSelectionActionState) -> Void
    let onUpdateSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onFinishSubtitleSelectionMove: (SubtitleSegmentSelectionActionState, Int) -> Void
    let onBeginSubtitleSegmentMove: (UUID) -> Void
    let onFinishSubtitleSegmentMove: (UUID, Int) -> Void
    let onAssignNextSpeaker: (UUID) -> Void
    let onRequestSubtitleSelectionActionFromDrag: (SubtitleSegmentSelectionActionState) -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let onUserNavigationStarted: () -> Void
    @State private var activeBoundaryDragKey: String?
    @State private var activeBoundaryMergePreview: SubtitleSegmentMergeProposal?
    @State private var activeBoundarySnapFeedback: SubtitleBoundarySnapFeedback?
    @State private var boundaryDragFrameSmoother = SubtitleDragFrameSmoother()
    @State private var boundaryDragOriginalSubtitles: [SubtitleSegment]?
    @State private var boundaryDragPreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    @State private var activeSegmentMoveDragKey: String?
    @State private var segmentMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State private var segmentMoveOriginalSubtitles: [SubtitleSegment]?
    @State private var segmentMovePreviewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    @State private var activeSelectionMoveDragKey: String?
    @State private var selectionMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State private var selectionMoveOriginalSubtitles: [SubtitleSegment]?
    // CORE UX FEATURE: zoom level must not disable magnetic snap + stop when
    // body-dragging subtitle segments. Keep this frame-based pause lock alive
    // for segment move and selection move paths even when boundary arrows hide.
    // 삭제 금지: zoom-independent magnetic attach behavior depends on this.
    @State private var segmentMovePauseLock = SubtitleMagneticPauseLock()
    // 삭제 금지: 긴 터치로 생성되는 이동 제어 상태.
    // 이 상태는 멀티 선택 이동의 핵심 플로우이므로 유지한다.
    @State private var activeSegmentLongPressSelectionAction: SubtitleSegmentSelectionActionState?
    @State private var activeSegmentDragSelectionAction: SubtitleSegmentSelectionActionState?
    @State private var dragSelectionAnchorSegmentID: UUID?
    @State private var dragSelectionLastTargetFrame: Int?
    @State private var isDragSelectionActive = false
    @StateObject private var dragPreviewClock = TimelineDragPreviewClock()
    @State private var activeBoundaryDragFrame: Int?
    // CORE UX FEATURE: keep magnet-stop state for this drag so merge candidates remain
    // visible and user-confirmable when a subtitle boundary is snapping.
    @State private var boundaryMergePauseSignature: String?
    @State private var boundaryMergePauseFrame: Int?
    @State private var boundaryMergePauseUntil: Date?
    // Keep the pause lock alive while the cursor is hugging the snapped attach point
    // so the magnetic stop is perceptible and doesn't drop out immediately.
    // CORE UX: do not remove without explicit product confirmation.
    @State private var cachedSelectionResolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext?
    @State private var cachedSelectionResolutionSignature: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionInvalidationSignature?
    @State private var cachedSelectionResolutionRefreshToken: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionRefreshToken?

    private struct VisibleBlockLayout: Identifiable {
        let id: UUID
        let block: SegmentTimelineBlock
        let startX: CGFloat
        let endX: CGFloat
        let width: CGFloat
        let visualX: CGFloat
        let visualWidth: CGFloat
        let arrowInset: CGFloat
        let arrowStackOffset: CGFloat
        let arrowStackShift: CGFloat
        let showsStartDiamond: Bool
        let showsEndDiamond: Bool
    }

    private var subtitleTrackInteractionState: TouchWidgetPopupInteractionState {
        interactionState
    }

    var body: some View {
        let fps = videoState.normalizedFPS
        let displaySubtitles = SubtitleSegmentSplitPreview.rows(
            from: subtitles,
            preview: splitPreview,
            fps: fps
        )
        let totalFrames = max(totalFrames, inferredTotalFrames(for: displaySubtitles, fps: fps), 1)
        let forcedSelectionMoveState = forceSegmentSelectionMovePreview
            ? forcedSelectionMoveState(in: displaySubtitles, fps: fps)
            : nil
        let forcedSelectionMovePreviewFrameRanges = forcedSelectionMoveState.map {
            forcedSelectionMoveFrameRanges(
                for: $0,
                in: displaySubtitles,
                fps: fps,
                totalFrames: totalFrames
            )
        }
        let displayFrameRanges = boundaryDragPreviewFrameRanges
            ?? segmentMovePreviewFrameRanges
            ?? forcedSelectionMovePreviewFrameRanges
        let blockCollection = timelineBlocks(
            for: displaySubtitles,
            totalFrames: totalFrames,
            fps: fps,
            frameRanges: displayFrameRanges
        )
        let blocks = blockCollection.blocks
        let attachedDiamondHandleKeys = SubtitleBoundaryAdjustment.attachedBoundaryHandleKeys(
            from: displaySubtitles,
            fps: fps,
            frameRanges: displayFrameRanges
        )
        let focusedCenterFrame = focusedCenterFrame(
            in: blockCollection.blocksByID,
            totalFrames: totalFrames
        )

        let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
        let segmentTopY = (trackHeight / 2) - (segmentBlockHeight / 2)

        TimelineViewportCanvas(
            videoState: videoState,
            totalFrames: totalFrames,
            zoomState: $zoomState,
            viewportState: $viewportState,
            followsPlaybackCentered: isPlaying,
            circleY: CGFloat(PlayheadVisualState.subtitleTrackRestingY),
            allowsPan: false,
            allowsPinch: false,
            showsPlayheadMarker: false,
            showsPlayheadLine: showsPlayheadLine,
            playheadLineEndY: segmentTopY,
            playheadVisualState: playheadVisualState,
            selectionFocusFrame: isPlaying ? nil : focusedCenterFrame,
            selectionFocusToken: isPlaying ? nil : selectionFocusToken,
            onUserNavigationStarted: onUserNavigationStarted
        ) { layout, size in
            let segmentBlockHeight = EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
            let segmentCenterY: CGFloat = size.height / 2
            let segmentTopY = segmentCenterY - segmentBlockHeight / 2
            let segmentBottomY = segmentCenterY + segmentBlockHeight / 2
            let diamondHandlePresentation = DiamondHandlePresentationPolicy.resolve(
                position: editorInterfaceSettings.diamondHandlePosition
            )
            let showsDiamondHandlesAbove = diamondHandlePresentation.showsAbove
            let showsDiamondHandlesBelow = diamondHandlePresentation.showsBelow
            let topDiamondGuideHeight = max(1, segmentTopY)
            let topDiamondGuideCenterY = topDiamondGuideHeight / 2
            let bottomDiamondGuideHeight = max(1, size.height - segmentBottomY)
            let bottomDiamondGuideCenterY = segmentBottomY + bottomDiamondGuideHeight / 2
            let arrowSize = CGSize(
                width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                height: BoundaryHandleInteractionTuning.arrowVisibleHeight
            )
            let diamondSize: CGFloat = 18
            let pinnedIDs = pinnedSegmentIDs()
            let visibleBlocks = visibleTimelineBlocks(
                blocks,
                blockLookup: blockCollection.blocksByID,
                pinnedIDs: pinnedIDs,
                layout: layout,
                totalFrames: totalFrames
            )
            let visibleBlockLayouts = visibleBlocks.map { block in
                let startX = layout.xPosition(frame: block.startFrame, totalFrames: totalFrames)
                let endX = layout.xPosition(frame: block.endFrame, totalFrames: totalFrames)
                let showsStartDiamond = attachedDiamondHandleKeys.contains(
                    SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .start)
                )
                let showsEndDiamond = attachedDiamondHandleKeys.contains(
                    SubtitleBoundaryHandleKey(segmentID: block.segment.id, edge: .end)
                )
                let chromeLayout = SegmentTimelineBlockChromeLayoutPolicy.resolve(
                    startX: startX,
                    endX: endX,
                    arrowWidth: arrowSize.width,
                    diamondSize: diamondSize
                )
                return VisibleBlockLayout(
                    id: block.id,
                    block: block,
                    startX: startX,
                    endX: endX,
                    width: chromeLayout.width,
                    visualX: chromeLayout.visualX,
                    visualWidth: chromeLayout.visualWidth,
                    arrowInset: chromeLayout.arrowInset,
                    arrowStackOffset: chromeLayout.arrowStackOffset,
                    arrowStackShift: chromeLayout.arrowStackShift,
                    showsStartDiamond: showsStartDiamond,
                    showsEndDiamond: showsEndDiamond
                )
            }
            let visibleRealBlockLayouts = visibleBlockLayouts.filter { !$0.block.segment.isGap }
            let visibleRealBlocks = visibleRealBlockLayouts.map(\.block)
            let visibleTimeRange = layout.visibleTimeRange(duration: videoState.durationFrameTime)
            let visibleDurationSeconds = max(0, visibleTimeRange.upperBound - visibleTimeRange.lowerBound)
            let showsSegmentBoundaryArrows = visibleDurationSeconds <= BoundaryHandleInteractionTuning.maxVisibleDurationForArrows
            let renderedSnapFeedback = activeBoundarySnapFeedback ?? forcedBoundarySnapFeedback(
                in: visibleRealBlocks,
                totalFrames: totalFrames
            ) ?? forcedSelectionMoveState.flatMap { selection in
                forcedSelectionMovePreviewFrameRanges.flatMap { previewFrameRanges in
                    SubtitleBoundarySnapFeedback.resolveSelectionMove(
                        from: displaySubtitles,
                        selection: selection,
                        previewFrameRanges: previewFrameRanges
                    )
                }
            }
            let forcedLongPressSelectionState = forceSegmentLongPressMergePreview
                ? forcedSegmentSelectionAction(in: visibleRealBlocks, fps: fps)
                : nil
            let sourceFrameRangesForPreviewComparison: [UUID: SubtitleBoundaryFrameRange] = {
                guard boundaryDragPreviewFrameRanges != nil else { return [:] }
                return SubtitleBoundaryAdjustment.frameRanges(
                    from: displaySubtitles,
                    fps: videoState.normalizedFPS
                )
            }()
            let renderedBoundaryDragAdjustedSegmentIDs = changedSegmentIDs(
                sourceFrameRanges: sourceFrameRangesForPreviewComparison,
                previewFrameRanges: boundaryDragPreviewFrameRanges,
            )
            let renderedOverlapSegmentIDs: Set<UUID> = {
                var visibleRealIDs: Set<UUID> = []
                visibleRealIDs.reserveCapacity(visibleRealBlocks.count)
                for block in visibleRealBlocks {
                    visibleRealIDs.insert(block.segment.id)
                }
                let shouldReuseBaseOverlaps =
                    splitPreview == nil &&
                    boundaryDragPreviewFrameRanges == nil &&
                    segmentMovePreviewFrameRanges == nil &&
                    forcedSelectionMovePreviewFrameRanges == nil
                if shouldReuseBaseOverlaps {
                    return baseOverlappingSubtitleIDs.intersection(visibleRealIDs)
                }
                return overlappingIDsForBlocks(
                    visibleBlockLayouts.map(\.block),
                    fps: videoState.normalizedFPS,
                    constrainedTo: boundaryDragPreviewFrameRanges == nil ? nil : renderedBoundaryDragAdjustedSegmentIDs
                )
            }()
            let renderedBoundaryDragAdjustedSegmentIDsForDisplay = boundaryDragPreviewFrameRanges == nil
                ? Set<UUID>()
                : renderedBoundaryDragAdjustedSegmentIDs
            let renderedLongPressSelectionIDs = Set(
                activeSegmentLongPressSelectionAction?.selectedSegmentIDs
                    ?? subtitleSelectionActionState?.selectedSegmentIDs
                    ?? subtitleSelectionMoveState?.selectedSegmentIDs
                    ?? forcedSelectionMoveState?.selectedSegmentIDs
                    ?? forcedLongPressSelectionState?.selectedSegmentIDs
                    ?? activeSegmentDragSelectionAction?.selectedSegmentIDs
                    ?? []
            )
            // CORE UX FEATURE: keep merge-candidate highlight visible during drag and while the merge popup is open.
            // Do not remove without explicit product sign-off.
            let renderedMergePreviewCandidateSegmentIDs = Set(
                (activeBoundaryMergePreview?.coveredSegmentIDs ?? []) +
                (subtitleMergeProposal?.coveredSegmentIDs ?? [])
            )
            let renderedSnapFeedbackFrame: Int? = {
                return renderedSnapFeedback?.snapFrame ?? activeBoundaryDragFrame
            }()
            let selectionResolutionContext = cachedSelectionResolutionContext
                ?? SubtitleSegmentSelectionActionState.ResolutionContext(
                    from: subtitles,
                    fps: videoState.normalizedFPS
                )

            let cancelSegmentSelectionGesture = SpatialTapGesture(count: 1)
                .onEnded { value in
                    guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                    let segmentHit = segmentForLocation(
                        value.location,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    )
                    guard segmentHit?.isOnSegment != true else { return }
                    clearTrackSegmentSelectionDrag()
                    clearSegmentLongPressMerge()
                    onCancelSubtitleSelectionAction()
                    onCancelSubtitleSelectionMove()
                }

            let segmentSweepSelectionGesture = DragGesture(
                minimumDistance: 8,
                coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
            )
            .onChanged { value in
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else { return }
                let segmentCenterYRange = (
                    lower: segmentCenterY - segmentBlockHeight / 2 - 2,
                    upper: segmentCenterY + segmentBlockHeight / 2 + 2
                )
                guard value.location.y >= segmentCenterYRange.lower && value.location.y <= segmentCenterYRange.upper else { return }
                let targetFrame = layout.frame(atViewportX: value.location.x, totalFrames: totalFrames)
                let clampedTargetFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
                if !isDragSelectionActive {
                    guard let anchorSegmentID = segmentIDForLocation(
                        value.startLocation,
                        in: visibleRealBlocks,
                        layout: layout,
                        totalFrames: totalFrames,
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight
                    ) else {
                        return
                    }
                    onCancelSubtitleSelectionMove()
                    let selection = resolveTrackSegmentSelectionState(
                        anchorSegmentID: anchorSegmentID,
                        targetFrame: clampedTargetFrame,
                        resolutionContext: selectionResolutionContext
                    )
                    guard let selection else { return }
                    let transaction = Transaction(animation: nil)
                    updateSegmentDragSelection(selection, animated: false)
                    onTouchSelectSubtitleSegment(selection.anchorSegmentID)
                    isDragSelectionActive = true
                    withTransaction(transaction) {
                        dragSelectionAnchorSegmentID = anchorSegmentID
                        dragSelectionLastTargetFrame = clampedTargetFrame
                    }
                    return
                }
                guard let anchorSegmentID = dragSelectionAnchorSegmentID else { return }
                guard dragSelectionLastTargetFrame != clampedTargetFrame else { return }
                dragSelectionLastTargetFrame = clampedTargetFrame
                let selection = resolveTrackSegmentSelectionState(
                    anchorSegmentID: anchorSegmentID,
                    targetFrame: clampedTargetFrame,
                    resolutionContext: selectionResolutionContext
                )
                guard let selection else {
                    clearTrackSegmentSelectionDrag()
                    return
                }
                updateSegmentDragSelection(selection, animated: false)
            }
            .onEnded { _ in
                guard subtitleTrackInteractionState.allowsSubtitleTrackGestures else {
                    clearTrackSegmentSelectionDrag()
                    return
                }
                defer {
                    if let selection = activeSegmentDragSelectionAction,
                       selection.selectionCount >= 2 {
                        onRequestSubtitleSelectionActionFromDrag(selection)
                    }
                    clearTrackSegmentSelectionDrag()
                }
                guard activeSegmentDragSelectionAction?.selectionCount ?? 0 >= 2 else { return }
            }
            let visibleRenderBlocks: [SegmentTimelineRenderBlock] = visibleBlockLayouts.map { blockLayout in
                let resolvedWidth = max(2, abs(blockLayout.endX - blockLayout.startX))
                let resolvedX = min(blockLayout.startX, blockLayout.endX)
                return SegmentTimelineRenderBlock(
                    id: blockLayout.id,
                    segment: blockLayout.block.segment,
                    rect: CGRect(
                        x: resolvedX,
                        y: segmentCenterY - segmentBlockHeight / 2,
                        width: resolvedWidth,
                        height: segmentBlockHeight
                    )
                )
            }
            ZStack(alignment: .topLeading) {
                Rectangle().fill(Color.clear)
                SubtitleSegmentTrackCanvasLayer(
                    renderBlocks: visibleRenderBlocks,
                    activeSubtitleID: activeSubtitleID,
                    selectedSubtitleID: selectedSubtitleID,
                    editingSubtitleID: editingSubtitleID,
                    overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                    boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                    longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                    mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                )
                .frame(width: layout.contentWidth, height: size.height)
                ForEach(visibleBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let isSelectionMoveParticipant = subtitleSelectionMoveState?.selectedSegmentIDs.contains(block.segment.id) == true
                    let isLongPressSelectionMoveParticipant = activeSegmentLongPressSelectionAction?.selectedSegmentIDs.contains(
                        block.segment.id
                    ) == true
                SegmentTimelineBlockView(
                        block: block,
                        isActive: block.segment.id == activeSubtitleID || block.segment.id == selectedSubtitleID,
                        isSelected: block.segment.id == selectedSubtitleID,
                        isTextEditing: block.segment.id == editingSubtitleID,
                        hasUnsavedTextChange: unsavedSubtitleChanges.hasTextChange(for: block.segment.id),
                        isLongPressSelected: renderedLongPressSelectionIDs.contains(block.segment.id),
                        isOverlappingSegment: renderedOverlapSegmentIDs.contains(block.segment.id),
                        isBoundaryDragAdjustedSegment: renderedBoundaryDragAdjustedSegmentIDsForDisplay.contains(block.segment.id),
                        onTouchSelectSegment: onTouchSelectSubtitleSegment,
                        onSelectSegment: { segmentID, preferredFrame in
                            // 삭제 금지: 긴 터치 기반 선택 이동 중에는 선택 상태가 바뀌어도 이동 유지를 위해
                            // 이동 모드를 임의로 취소하지 않는다.
                            if isSelectionMoveParticipant != true && isLongPressSelectionMoveParticipant != true {
                                onCancelSubtitleSelectionMove()
                            }
                            onSelectSubtitleSegment(segmentID, preferredFrame)
                        },
                        onAddSubtitleFromSilenceSegment: onAddSubtitleFromSilenceSegment,
                        keyboardNavigationController: keyboardNavigationController,
                        onBeginTextEditing: onBeginSubtitleTextEditing,
                        onEditText: onEditSubtitleText,
                        onTextFocusChanged: onTimelineTextFocusChanged,
                        displayWidth: blockLayout.visualWidth,
                        contentWidth: layout.contentWidth,
                        contentStartX: blockLayout.visualX,
                        contentTopY: segmentCenterY - segmentBlockHeight / 2,
                        totalFrames: totalFrames,
                        drawsCanvasChrome: false,
                        isInteractionLocked: !subtitleTrackInteractionState.allowsSubtitleTrackGestures,
                        showsPlayheadTail: showsPlayheadLine,
                        playheadContentX: layout.playheadContentX,
                        playheadVisualState: playheadVisualState,
                        // CORE UX: long-press move mode keeps subtitle anchored while dragging.
                        allowsBodyDrag: isSelectionMoveParticipant || isLongPressSelectionMoveParticipant,
                        usesLiveMovePreview: isSelectionMoveParticipant || isLongPressSelectionMoveParticipant,
                        allowsLongPressMerge: subtitleSelectionMoveState == nil,
                        onBeginLongPressMerge: {
                            beginSegmentLongPressMerge(segmentID: block.segment.id)
                        },
                        onUpdateLongPressMerge: { translationX, targetFrame in
                            updateSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                resolutionContext: selectionResolutionContext
                            )
                        },
                        onFinishLongPressMerge: { translationX, targetFrame in
                            finishSegmentLongPressMerge(
                                segmentID: block.segment.id,
                                translationX: translationX,
                                targetFrame: targetFrame,
                                resolutionContext: selectionResolutionContext
                            )
                        },
                        onCancelLongPressMerge: {
                            cancelSegmentLongPressMerge(segmentID: block.segment.id)
                        },
                        onBeginSegmentMove: {
                            // 삭제 금지: Long-press 멀티선택 이동 경로를 기존처럼 복원한다.
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                beginSelectionMove(selection)
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                beginSelectionMove(selection)
                            } else {
                                beginSegmentMove(segmentID: block.segment.id)
                            }
                        },
                        onUpdateSegmentMove: { targetStartFrame in
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                let previewStartFrame = updateSelectionMove(selection, targetStartFrame: targetStartFrame)
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, selection.endFrame - selection.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                let previewStartFrame = updateSelectionMove(
                                    selection,
                                    targetStartFrame: targetStartFrame
                                )
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, selection.endFrame - selection.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            } else {
                                let previewStartFrame = updateSegmentMove(segmentID: block.segment.id, targetStartFrame: targetStartFrame)
                                revealMovingSegment(
                                    targetStartFrame: previewStartFrame,
                                    durationFrames: max(1, blockLayout.block.endFrame - blockLayout.block.startFrame),
                                    totalFrames: totalFrames,
                                    layout: layout
                                )
                                return previewStartFrame
                            }
                        },
                        onFinishSegmentMove: { targetStartFrame in
                            if let selection = subtitleSelectionMoveState, isSelectionMoveParticipant {
                                finishSelectionMove(selection, targetStartFrame: targetStartFrame)
                            } else if let selection = activeSegmentLongPressSelectionAction, isLongPressSelectionMoveParticipant {
                                finishSelectionMove(selection, targetStartFrame: targetStartFrame)
                            } else {
                                finishSegmentMove(segmentID: block.segment.id, targetStartFrame: targetStartFrame)
                            }
                        },
                        onAssignNextSpeaker: {
                            onAssignNextSpeaker(block.segment.id)
                        }
                    )
                    .frame(width: blockLayout.visualWidth, height: segmentBlockHeight)
                    .position(x: blockLayout.visualX + blockLayout.visualWidth / 2, y: segmentCenterY)
                }
                ForEach(visibleBlockLayouts) { blockLayout in
                    SegmentTimelineChromeOverlayView(
                        segment: blockLayout.block.segment,
                        activeSubtitleID: activeSubtitleID,
                        selectedSubtitleID: selectedSubtitleID,
                        editingSubtitleID: editingSubtitleID,
                        overlappingSubtitleIDs: renderedOverlapSegmentIDs,
                        boundaryDragAdjustedSegmentIDs: renderedBoundaryDragAdjustedSegmentIDsForDisplay,
                        longPressSelectedSegmentIDs: renderedLongPressSelectionIDs,
                        mergePreviewCandidateSegmentIDs: renderedMergePreviewCandidateSegmentIDs
                    )
                    .frame(
                        width: blockLayout.block.segment.isGap ? blockLayout.width : blockLayout.visualWidth,
                        height: segmentBlockHeight
                    )
                    .position(
                        x: blockLayout.block.segment.isGap
                            ? blockLayout.startX + blockLayout.width / 2
                            : blockLayout.visualX + blockLayout.visualWidth / 2,
                        y: segmentCenterY
                    )
                }
                if let snapFeedbackFrame = renderedSnapFeedbackFrame {
                    SubtitleBoundarySnapFeedbackView(
                        xPosition: layout.xPosition(frame: snapFeedbackFrame, totalFrames: totalFrames),
                        topY: segmentCenterY - segmentBlockHeight / 2,
                        bottomY: segmentCenterY + segmentBlockHeight / 2
                    )
                    .zIndex(14)
                }
                ForEach(visibleRealBlockLayouts) { blockLayout in
                    let block = blockLayout.block
                    let isStartPlayheadSnap = isPlayheadSnapFeedback(
                        renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .start
                    )
                    let isEndPlayheadSnap = isPlayheadSnapFeedback(
                        renderedSnapFeedback,
                        segmentID: block.segment.id,
                        edge: .end
                    )
                    let visiblePlayheadTailX = PlayheadVisualState.subtitleTrackSegmentTailGlobalX(
                        playheadContentX: layout.playheadContentX,
                        segmentStartX: blockLayout.visualX,
                        segmentWidth: blockLayout.visualWidth
                    )
                    let startSnapBoundaryX = isStartPlayheadSnap
                        ? (visiblePlayheadTailX ?? blockLayout.startX)
                        : blockLayout.startX
                    let endSnapBoundaryX = isEndPlayheadSnap
                        ? (visiblePlayheadTailX ?? blockLayout.endX)
                        : blockLayout.endX
                    let startDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: startSnapBoundaryX,
                        edge: .start,
                        isSnappedToPlayhead: isStartPlayheadSnap
                    )
                    let endDiamondCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.diamondCenterX(
                        boundaryX: endSnapBoundaryX,
                        edge: .end,
                        isSnappedToPlayhead: isEndPlayheadSnap
                    )
                    let startArrowCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                        boundaryX: startSnapBoundaryX,
                        edge: .start,
                        inset: blockLayout.arrowInset,
                        arrowWidth: arrowSize.width,
                        stackShift: blockLayout.arrowStackShift,
                        isSnappedToPlayhead: isStartPlayheadSnap
                    )
                    let startArrowVisualCenterY = segmentCenterY - blockLayout.arrowStackOffset
                    let startArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: startArrowVisualCenterY,
                        isStacked: blockLayout.arrowStackOffset > 0
                    )
                    let endArrowCenterX = SubtitleBoundaryHandleSnapAnchorPolicy.arrowCenterX(
                        boundaryX: endSnapBoundaryX,
                        edge: .end,
                        inset: blockLayout.arrowInset,
                        arrowWidth: arrowSize.width,
                        stackShift: blockLayout.arrowStackShift,
                        isSnappedToPlayhead: isEndPlayheadSnap
                    )
                    let endArrowVisualCenterY = segmentCenterY + blockLayout.arrowStackOffset
                    let endArrowTouchLayout = SubtitleBoundaryArrowTouchLayoutPolicy.resolve(
                        segmentCenterY: segmentCenterY,
                        segmentBlockHeight: segmentBlockHeight,
                        visualCenterY: endArrowVisualCenterY,
                        isStacked: blockLayout.arrowStackOffset > 0
                    )
                    if blockLayout.showsStartDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: blockLayout.startX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: blockLayout.startX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: startDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: blockLayout.startX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .start,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                                originX: blockLayout.startX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: startDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                    }

                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: block.segment.id == editingSubtitleID
                    ) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .start,
                        isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .start),
                        isErrorSegment: baseOverlappingSubtitleIDs.contains(block.segment.id),
                        originX: blockLayout.startX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: startArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: startArrowTouchLayout.visualOffsetY,
                        onBeginDrag: {
                            beginBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge)
                        },
                        onSelectSegment: {
                            onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame in
                            updateBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge, targetFrame: targetFrame)
                        },
                        onDragEnded: { targetFrame in
                            finishBoundaryDrag(segmentID: block.segment.id, edge: .start, behavior: .singleEdge, targetFrame: targetFrame)
                        }
                    )
                        .position(
                            x: startArrowCenterX,
                            y: startArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                    if blockLayout.showsEndDiamond {
                        if showsDiamondHandlesAbove {
                            DiamondGuideLineView()
                                .frame(height: topDiamondGuideHeight)
                                .position(x: blockLayout.endX, y: topDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: blockLayout.endX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentTopY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                        if showsDiamondHandlesBelow {
                            DiamondGuideLineView()
                                .frame(height: bottomDiamondGuideHeight)
                                .position(x: blockLayout.endX, y: bottomDiamondGuideCenterY)
                            DiamondHandleView(
                                segmentID: block.segment.id,
                                edge: .end,
                                isSelectedSegment: block.segment.id == selectedSubtitleID,
                                isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                                originX: blockLayout.endX,
                                contentWidth: layout.contentWidth,
                                totalFrames: totalFrames,
                                onBeginDrag: {
                                    beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary)
                                },
                                onDragChanged: { targetFrame in
                                    updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                },
                                onDragEnded: { targetFrame in
                                    finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .pairedBoundary, targetFrame: targetFrame)
                                }
                            )
                            .position(x: endDiamondCenterX, y: segmentBottomY)
                            .zIndex(block.segment.id == selectedSubtitleID ? 27 : 26)
                        }
                    }
                    if SubtitleSegmentEditingPresentationPolicy.showsBoundaryArrows(
                        arrowsVisible: showsSegmentBoundaryArrows,
                        isEditing: block.segment.id == editingSubtitleID
                    ) {
                    SubtitleBoundaryArrowHandleView(
                        segmentID: block.segment.id,
                        edge: .end,
                        isMergePreviewActive: isMergePreviewActive(segmentID: block.segment.id, edge: .end),
                        isErrorSegment: baseOverlappingSubtitleIDs.contains(block.segment.id),
                        originX: blockLayout.endX,
                        contentWidth: layout.contentWidth,
                        totalFrames: totalFrames,
                        touchTargetHeight: endArrowTouchLayout.touchTargetHeight,
                        visualOffsetY: endArrowTouchLayout.visualOffsetY,
                        onBeginDrag: {
                            beginBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge)
                        },
                        onSelectSegment: {
                            onTouchSelectSubtitleSegment(block.segment.id)
                        },
                        onDragChanged: { targetFrame in
                            updateBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge, targetFrame: targetFrame)
                        },
                        onDragEnded: { targetFrame in
                            finishBoundaryDrag(segmentID: block.segment.id, edge: .end, behavior: .singleEdge, targetFrame: targetFrame)
                        }
                    )
                        .position(
                            x: endArrowCenterX,
                            y: endArrowTouchLayout.touchTargetCenterY
                        )
                        .zIndex(24)
                    }
                }
                if let silencePlayheadAddDraft {
                    SilencePlayheadInlineArrowView(
                        draft: silencePlayheadAddDraft,
                        xPosition: layout.xPosition(
                            frame: silencePlayheadAddDraft.playheadFrame,
                            totalFrames: totalFrames
                        ),
                        restingY: CGFloat(PlayheadVisualState.subtitleTrackRestingY),
                        contentWidth: layout.contentWidth,
                        onCancel: onCancelSilencePlayheadAdd,
                        onAdd: onConfirmSilencePlayheadAdd
                    )
                    .frame(width: layout.contentWidth, height: size.height)
                    .zIndex(34)
                }
            }
            .coordinateSpace(name: TimelineBoundaryDragCoordinateSpace.name)
            .transaction { transaction in
                transaction.disablesAnimations = true
                transaction.animation = nil
            }
            .onAppear {
                configureDragPreviewClock()
                refreshSelectionResolutionContext(force: true)
            }
            .onChange(of: selectionResolutionRefreshToken) { _, _ in
                refreshSelectionResolutionContext()
            }
            .onDisappear {
                    dragPreviewClock.stop()
            }
            .simultaneousGesture(segmentSweepSelectionGesture)
            .simultaneousGesture(cancelSegmentSelectionGesture)
        }
    }

    private func inferredTotalFrames(for subtitles: [SubtitleSegment], fps: Double) -> Int {
        FrameClockSync.maxUpperFrame(for: subtitles, fps: fps)
    }

    private func focusedCenterFrame(
        in blockByID: [UUID: SegmentTimelineBlock],
        totalFrames: Int
    ) -> Int? {
        guard selectionFocusToken != nil else { return nil }
        if let navigationFocusFrame {
            return FrameClockSync.clampedFrame(navigationFocusFrame, totalFrames: totalFrames)
        }
        let focusedSegmentID = selectedSubtitleID ?? activeSubtitleID
        return focusedSegmentID.flatMap { focusID in
            guard let block = blockByID[focusID], !block.segment.isGap else { return nil }
            return block.centerFrame
        }
    }

    private func overlappingIDsForBlocks(
        _ blocks: [SegmentTimelineBlock],
        fps: Double,
        constrainedTo constrainedIDs: Set<UUID>? = nil
    ) -> Set<UUID> {
        guard !blocks.isEmpty else { return [] }
        if let constrainedIDs, constrainedIDs.isEmpty {
            return []
        }

        var subtitleSegments: [SubtitleSegment] = []
        subtitleSegments.reserveCapacity(blocks.count)
        for block in blocks {
            let segment = block.segment
            guard !segment.isGap else { continue }
            if let constrainedIDs, !constrainedIDs.contains(segment.id) {
                continue
            }
            subtitleSegments.append(segment)
        }
        guard subtitleSegments.count >= 2 else { return [] }
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: subtitleSegments, fps: fps)
        guard let constrainedIDs else {
            return overlapping
        }
        return overlapping.intersection(constrainedIDs)
    }

    private func changedSegmentIDs(
        sourceFrameRanges: [UUID: SubtitleBoundaryFrameRange],
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?,
    ) -> Set<UUID> {
        guard let previewFrameRanges else {
            return []
        }
        return Set(previewFrameRanges.compactMap { segmentID, previewRange in
            guard let sourceRange = sourceFrameRanges[segmentID] else { return nil }
            return sourceRange == previewRange ? nil : segmentID
        })
    }

    private func resolveTrackSegmentSelectionState(
        anchorSegmentID: UUID,
        targetFrame: Int,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchorRange = resolutionContext.frameRanges[anchorSegmentID] else {
            return nil
        }
        let translationX = targetFrame == anchorRange.startFrame
            ? 0
            : (targetFrame < anchorRange.startFrame ? -1 : 1)
        return SubtitleSegmentSelectionActionState.resolve(
            using: resolutionContext,
            anchorSegmentID: anchorSegmentID,
            translationX: CGFloat(translationX),
            targetFrame: targetFrame
        )
    }

    private func segmentIDForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> UUID? {
        guard let segmentHit = segmentForLocation(
            location,
            in: blocks,
            layout: layout,
            totalFrames: totalFrames,
            segmentCenterY: segmentCenterY,
            segmentBlockHeight: segmentBlockHeight
        ) else {
            return nil
        }
        return segmentHit.segment.id
    }

    private func segmentForLocation(
        _ location: CGPoint,
        in blocks: [SegmentTimelineBlock],
        layout: TimelineViewportLayout,
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat
    ) -> (segment: SegmentTimelineBlock, isOnSegment: Bool)? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard location.y >= segmentCenterYRange.lower && location.y <= segmentCenterYRange.upper else {
            return nil
        }
        let clampedX = min(max(location.x, 0), max(layout.viewportWidth, 1))
        let targetFrame = layout.frame(atViewportX: clampedX, totalFrames: max(totalFrames, 1))
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        let blockIndexLookup = TimelineSubtitleSegmentTouchSelectionPolicy.segmentIndexForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame }
        )
        guard let blockLookup = blockIndexLookup else { return nil }

        return (segment: blocks[blockLookup.index], isOnSegment: blockLookup.isInside)
    }

    private func segmentIDForFrame(
        _ targetFrame: Int,
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int,
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        locationY: CGFloat
    ) -> UUID? {
        let segmentCenterYRange = (
            lower: segmentCenterY - segmentBlockHeight / 2,
            upper: segmentCenterY + segmentBlockHeight / 2
        )
        guard locationY >= segmentCenterYRange.lower && locationY <= segmentCenterYRange.upper else { return nil }
        let clampedFrame = FrameClockSync.clampedFrame(targetFrame, totalFrames: max(totalFrames, 1))
        return TimelineSubtitleSegmentTouchSelectionPolicy.segmentIDForFrame(
            clampedFrame,
            blockCount: blocks.count,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame },
            centerFrameAt: { blocks[$0].centerFrame },
            idAt: { blocks[$0].segment.id }
        )
    }

    private func updateSegmentDragSelection(_ selection: SubtitleSegmentSelectionActionState?, animated: Bool) {
        guard activeSegmentDragSelectionAction != selection else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = !animated
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = selection
        }
    }

    private func clearTrackSegmentSelectionDrag() {
        guard activeSegmentDragSelectionAction != nil
            || dragSelectionAnchorSegmentID != nil
            || dragSelectionLastTargetFrame != nil
            || isDragSelectionActive else {
            return
        }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentDragSelectionAction = nil
            dragSelectionAnchorSegmentID = nil
            dragSelectionLastTargetFrame = nil
            isDragSelectionActive = false
        }
    }

    private func pinnedSegmentIDs() -> Set<UUID> {
        var ids = Set([activeSubtitleID, selectedSubtitleID, editingSubtitleID].compactMap { $0 })
        if let id = dragSegmentID(from: activeBoundaryDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSegmentMoveDragKey) {
            ids.insert(id)
        }
        if let id = dragSegmentID(from: activeSelectionMoveDragKey) {
            ids.insert(id)
        }
        if let subtitleSelectionMoveState {
            ids.formUnion(subtitleSelectionMoveState.selectedSegmentIDs)
        }
        return ids
    }

    private func dragSegmentID(from key: String?) -> UUID? {
        guard let key, key.count >= 36 else { return nil }
        return UUID(uuidString: String(key.prefix(36)))
    }

    private func visibleTimelineBlocks(
        _ blocks: [SegmentTimelineBlock],
        blockLookup: [UUID: SegmentTimelineBlock],
        pinnedIDs: Set<UUID>,
        layout: TimelineViewportLayout,
        totalFrames: Int
    ) -> [SegmentTimelineBlock] {
        guard !blocks.isEmpty else { return [] }
        let renderFrameRange = SubtitleSegmentRenderWindow.frameRange(
            for: layout,
            totalFrames: totalFrames
        )
        let visibleRange = SubtitleSegmentRenderWindow.visibleBlockIndexRange(
            count: blocks.count,
            lowerBoundFrame: renderFrameRange.lowerBound,
            upperBoundFrame: renderFrameRange.upperBound,
            startFrameAt: { blocks[$0].startFrame },
            endFrameAt: { blocks[$0].endFrame }
        )
        var visible: [SegmentTimelineBlock] = []
        if let visibleRange {
            visible.reserveCapacity(visibleRange.count)
            visible.append(contentsOf: blocks[visibleRange])
        }

        guard !pinnedIDs.isEmpty else {
            return visible
        }

        var visibleIDs = Set<UUID>()
        visibleIDs.reserveCapacity(visible.count)
        for block in visible {
            visibleIDs.insert(block.segment.id)
        }

        for pinnedID in pinnedIDs where !visibleIDs.contains(pinnedID) {
            if let pinnedBlock = blockLookup[pinnedID] {
                insertPinnedBlock(
                    pinnedBlock,
                    into: &visible,
                    visibleIDs: &visibleIDs
                )
            }
        }

        return visible
    }

    private func frameSpan(of ranges: [ClosedRange<Int>]) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.lowerBound)
            maxFrame = max(maxFrame, range.upperBound)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    private func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)]
    ) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.startFrame)
            maxFrame = max(maxFrame, range.endFrame)
        }

        if minFrame == Int.max {
            return (0, 0)
        }

        return (minFrame, maxFrame)
    }

    private func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !ranges.isEmpty else {
            return `default`
        }

        return frameSpan(of: ranges)
    }

    private func forcedSelectionMoveState(
        in subtitles: [SubtitleSegment],
        fps: Double
    ) -> SubtitleSegmentSelectionActionState? {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard realSubtitles.count >= 3 else { return nil }
        let selected = Array(realSubtitles.prefix(2))
        let third = realSubtitles[2]
        let selectionRanges = selected.map { FrameClockSync.segmentFrameRange(for: $0, fps: fps) }
        let selectionSpan = frameSpan(of: selectionRanges)
        let selectionStart = selectionSpan.min
        let selectionEnd = selectionSpan.max
        return SubtitleSegmentSelectionActionState(
            anchorSegmentID: selected[0].id,
            selectedSegmentIDs: selected.map(\.id),
            targetSegmentID: third.id,
            direction: .next,
            startFrame: selectionStart,
            endFrame: selectionEnd
        )
    }

    private func forcedSelectionMoveFrameRanges(
        for selection: SubtitleSegmentSelectionActionState,
        in subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        let realSubtitles = subtitles.filter { !$0.isGap }.sorted {
            if $0.start == $1.start { return $0.index < $1.index }
            return $0.start < $1.start
        }
        guard let targetSegmentID = selection.targetSegmentID,
              let targetSegment = realSubtitles.first(where: { $0.id == targetSegmentID }) else {
            return SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        }
        let targetRange = FrameClockSync.segmentFrameRange(for: targetSegment, fps: fps)
        let selectionDuration = max(1, selection.endFrame - selection.startFrame)
        let movedStartFrame = max(0, targetRange.lowerBound - selectionDuration)
        return SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: realSubtitles,
            selection: selection,
            targetStartFrame: movedStartFrame,
            fps: fps,
            totalFrames: totalFrames
        )
    }

    private func isMergePreviewActive(segmentID: UUID, edge: SubtitleBoundaryEdge) -> Bool {
        guard let preview = activeBoundaryMergePreview,
              preview.draggedSegmentID == segmentID else {
            return false
        }
        switch (preview.target, edge) {
        case (.previous, .start), (.next, .end):
            return true
        default:
            return false
        }
    }

    private var forceSegmentLongPressMergePreview: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_POPUP"] == "1" ||
            ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_LONG_PRESS_MERGE_PREVIEW"] == "1"
    }

    private var forceSegmentSelectionMovePreview: Bool {
        ProcessInfo.processInfo.environment["AISS_FORCE_SEGMENT_SELECTION_MOVE"] == "1"
    }

    private func revealMovingSegment(
        targetStartFrame: Int,
        durationFrames: Int,
        totalFrames: Int,
        layout: TimelineViewportLayout
    ) {
        guard !zoomState.isFitToView else { return }
        let safeTotalFrames = max(totalFrames, 1)
        let safeDurationFrames = max(1, durationFrames)
        let previewCenterFrame = FrameClockSync.clampedFrame(
            targetStartFrame + safeDurationFrames / 2,
            totalFrames: safeTotalFrames
        )
        viewportState.centerOnFrame(
            previewCenterFrame,
            totalFrames: safeTotalFrames,
            viewportWidth: layout.viewportWidth,
            contentWidth: layout.contentWidth
        )
    }

    private func timelineBlocks(
        for subtitles: [SubtitleSegment],
        totalFrames: Int,
        fps: Double,
        frameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> SegmentTimelineBlockCollection {
        let sortedSubtitles: [SubtitleSegment]
        if subtitles.count <= 1 || subtitles.indices.dropFirst().allSatisfy({
            let previous = subtitles[$0 - 1]
            let current = subtitles[$0]
            if previous.start == current.start {
                if previous.end == current.end {
                    return previous.index <= current.index
                }
                return previous.end <= current.end
            }
            return previous.start <= current.start
        }) {
            sortedSubtitles = subtitles
        } else {
            sortedSubtitles = subtitles.sorted {
                if $0.start == $1.start {
                    if $0.end == $1.end {
                        return $0.index < $1.index
                    }
                    return $0.end < $1.end
                }
                return $0.start < $1.start
            }
        }

        var blocks: [SegmentTimelineBlock] = []
        var blocksByID: [UUID: SegmentTimelineBlock] = [:]
        blocks.reserveCapacity(sortedSubtitles.count)
        blocksByID.reserveCapacity(sortedSubtitles.count)
        for segment in sortedSubtitles {
            let overrideRange = frameRanges?[segment.id]
            let startFrame: Int
            let endFrame: Int
            if let overrideRange {
                startFrame = FrameClockSync.clampedFrame(overrideRange.startFrame, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(overrideRange.endFrame, totalFrames: totalFrames)
            } else {
                let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
                startFrame = FrameClockSync.clampedFrame(segmentRange.lowerBound, totalFrames: totalFrames)
                endFrame = FrameClockSync.clampedFrame(segmentRange.upperBound, totalFrames: totalFrames)
            }
            let block = SegmentTimelineBlock(
                id: segment.id,
                segment: segment,
                startFrame: startFrame,
                endFrame: max(startFrame + 1, endFrame)
            )
            blocks.append(block)
            blocksByID[segment.id] = block
        }
        return SegmentTimelineBlockCollection(
            blocks: blocks,
            blocksByID: blocksByID
        )
    }

    private func refreshSelectionResolutionContext(force: Bool = false) {
        let refreshToken = selectionResolutionRefreshToken
        guard force || refreshToken != cachedSelectionResolutionRefreshToken else { return }
        cachedSelectionResolutionRefreshToken = refreshToken

        let prepared = TimelineSubtitleSegmentTouchSelectionPolicy.prepareSelectionResolution(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
        guard force || prepared.signature != cachedSelectionResolutionSignature else { return }
        cachedSelectionResolutionSignature = prepared.signature
        cachedSelectionResolutionContext = prepared.context
    }

    private var selectionResolutionRefreshToken: TimelineSubtitleSegmentTouchSelectionPolicy.ResolutionRefreshToken {
        TimelineSubtitleSegmentTouchSelectionPolicy.resolutionRefreshToken(
            for: subtitles,
            fps: videoState.normalizedFPS
        )
    }

    private func insertPinnedBlock(
        _ pinnedBlock: SegmentTimelineBlock,
        into visible: inout [SegmentTimelineBlock],
        visibleIDs: inout Set<UUID>
    ) {
        guard !visibleIDs.contains(pinnedBlock.segment.id) else { return }
        let insertionIndex = insertionIndexForBlock(pinnedBlock, in: visible)
        visible.insert(pinnedBlock, at: insertionIndex)
        visibleIDs.insert(pinnedBlock.segment.id)
    }

    private func insertionIndexForBlock(
        _ candidate: SegmentTimelineBlock,
        in visible: [SegmentTimelineBlock]
    ) -> Int {
        guard !visible.isEmpty else { return 0 }
        var low = 0
        var high = visible.count
        while low < high {
            let mid = (low + high) / 2
            let current = visible[mid]
            if shouldOrderBlock(current, before: candidate) {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low
    }

    private func shouldOrderBlock(
        _ lhs: SegmentTimelineBlock,
        before rhs: SegmentTimelineBlock
    ) -> Bool {
        if lhs.startFrame == rhs.startFrame {
            return lhs.segment.index < rhs.segment.index
        }
        return lhs.startFrame < rhs.startFrame
    }

    private func beginBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior
    ) {
        onCancelSubtitleSelectionMove()
        activeBoundaryDragKey = "\(segmentID.uuidString)-\(edge.rawValue)-\(behavior.rawValue)"
        activeBoundaryMergePreview = nil
        boundaryMergePauseSignature = nil
        boundaryMergePauseFrame = nil
        boundaryMergePauseUntil = nil
        activeBoundaryDragFrame = boundaryAnchorFrame(segmentID: segmentID, edge: edge)
        boundaryDragFrameSmoother.reset(anchorFrame: boundaryAnchorFrame(segmentID: segmentID, edge: edge))
        boundaryDragOriginalSubtitles = subtitles
        boundaryDragPreviewFrameRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleBoundaryDrag(segmentID, edge, behavior)
    }

    private func updateBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) {
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS
           ) {
            updateBoundaryMergePreview(nil)
            applyBoundarySnapFeedback(nil)
            return
        }
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: smoothedTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        activeBoundaryDragFrame = effectiveTargetFrame
        let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let previewFrameRanges = SubtitleSegmentMergeProposal.previewFrameRangesRestoringCoveredSegment(
            proposal: proposal,
            previewFrameRanges: SubtitleBoundaryAdjustment.adjustedFrameRanges(
                from: source,
                segmentID: segmentID,
                edge: edge,
                targetFrame: effectiveTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame,
                behavior: behavior
            ),
            from: source,
            fps: videoState.normalizedFPS
        )
        updateBoundaryMergePreview(proposal)
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: effectiveTargetFrame,
                previewFrameRanges: previewFrameRanges,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        guard previewFrameRanges != boundaryDragPreviewFrameRanges else { return }
        dragPreviewClock.scheduleBoundaryFrameRanges(previewFrameRanges)
    }

    private func finishBoundaryDrag(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        targetFrame: Int
    ) {
        let smoothedTargetFrame = boundaryDragFrameSmoother.filteredFrame(targetFrame)
        let playheadFrame = FrameClockSync.clampedFrame(videoState.currentFrame, totalFrames: totalFrames)
        let source = boundaryDragOriginalSubtitles ?? subtitles
        if behavior == .pairedBoundary,
           !SubtitleBoundaryAdjustment.isAttachedBoundary(
                from: source,
                segmentID: segmentID,
                edge: edge,
                fps: videoState.normalizedFPS
           ) {
            onCancelSubtitleBoundaryDrag()
            clearBoundaryDragPreview()
            return
        }
        let requestedProposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: smoothedTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedPauseSignature = boundaryDragPauseSignature(
            segmentID: segmentID,
            edge: edge,
            requestedFrame: smoothedTargetFrame,
            proposal: requestedProposal,
            snapFeedback: SubtitleBoundarySnapFeedback.resolve(
                from: source,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                requestedFrame: smoothedTargetFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames,
                playheadFrame: playheadFrame
            )
        )
        let effectiveTargetFrame = pausedBoundaryDragTargetFrame(
            requestedFrame: smoothedTargetFrame,
            pauseSignature: requestedPauseSignature
        )
        if let proposal = SubtitleSegmentMergeProposal.resolveForDrag(
            from: source,
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            targetFrame: effectiveTargetFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        ) {
            onCancelSubtitleBoundaryDrag()
            activeBoundaryDragFrame = nil
            clearBoundaryDragPreview()
            onRequestSubtitleMergeProposal(proposal)
            return
        }
        onFinishSubtitleBoundaryDrag(segmentID, edge, behavior, effectiveTargetFrame)
        activeBoundaryDragFrame = nil
        clearBoundaryDragPreview()
    }

    private func clearBoundaryDragPreview() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryDragKey = nil
            activeBoundaryMergePreview = nil
            activeBoundarySnapFeedback = nil
            activeBoundaryDragFrame = nil
            boundaryDragOriginalSubtitles = nil
            boundaryDragPreviewFrameRanges = nil
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
        }
        dragPreviewClock.clearBoundaryFrameRanges()
        dragPreviewClock.endInteraction()
        boundaryDragFrameSmoother.reset()
    }

    // CORE UX FEATURE: keep one short "magnet stop" before merge proposal growth.
    // Do not delete without explicit product sign-off.
    private func pausedBoundaryDragTargetFrame(
        requestedFrame: Int,
        pauseSignature: String?
    ) -> Int {
        // CORE UX FEATURE: when a merge proposal first appears, pause the boundary
        // on that snapped location once. This keeps the magnet action from
        // instantly skipping past the attachment boundary.
        let now = Date()
        guard let signature = pauseSignature else {
            boundaryMergePauseSignature = nil
            boundaryMergePauseFrame = nil
            boundaryMergePauseUntil = nil
            return requestedFrame
        }

        guard let pausedFrame = boundaryMergePauseFrame,
              let pausedUntil = boundaryMergePauseUntil else {
            boundaryMergePauseSignature = signature
            boundaryMergePauseFrame = requestedFrame
            boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
            return requestedFrame
        }

        if boundaryMergePauseSignature == signature {
            let isStillHuggingSnap = abs(requestedFrame - pausedFrame) <= BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
            if now < pausedUntil {
                boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
                return pausedFrame
            }

            if isStillHuggingSnap {
                boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
                return pausedFrame
            }
        }

        boundaryMergePauseSignature = signature
        boundaryMergePauseFrame = requestedFrame
        boundaryMergePauseUntil = now.addingTimeInterval(BoundaryHandleInteractionTuning.mergeProposalPauseDuration)
        return requestedFrame
    }

    private func boundaryDragPauseSignature(
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        requestedFrame: Int,
        proposal: SubtitleSegmentMergeProposal?,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        if let proposal {
            // CORE UX FEATURE: if merge proposal appears, prioritize it for pause/hold.
            // 삭제 금지: merge-based pause is a core attachment behavior and must remain.
            return "proposal|\(proposal.draggedSegmentID.uuidString)|\(proposal.target.rawValue)|\(proposal.coveredSegmentIDs.map(\.uuidString).joined(separator: ","))"
        }
        guard let snapFeedback,
              snapFeedback.candidateKind != "timeline",
              abs(snapFeedback.snapFrame - requestedFrame) <= BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance,
              snapFeedback.edge == edge,
              snapFeedback.segmentID == segmentID else {
            return nil
        }
        // CORE UX FEATURE: preserve stop behavior for short-gap snap attach even without merge.
        // 삭제 금지: this guarantees magnetic stop for short silence-gap attachment.
        return "snap|\(segmentID.uuidString)|\(edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    private func updateBoundaryMergePreview(_ preview: SubtitleSegmentMergeProposal?) {
        guard preview != activeBoundaryMergePreview else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundaryMergePreview = preview
        }
    }

    private func beginSegmentLongPressMerge(segmentID: UUID) {
        guard let selectionRange = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)[segmentID] else {
            return
        }
        onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = SubtitleSegmentSelectionActionState(
                anchorSegmentID: segmentID,
                selectedSegmentIDs: [segmentID],
                targetSegmentID: nil,
                direction: nil,
                startFrame: selectionRange.startFrame,
                endFrame: selectionRange.endFrame
            )
        }
        onUserNavigationStarted()
    }

    @discardableResult
    private func updateSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) -> SubtitleSegmentSelectionActionState? {
        let _ = translationX
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return nil }
        guard let selectionRange = resolutionContext.frameRanges[segmentID] else {
            return nil
        }
        let selection = SubtitleSegmentSelectionActionState(
            anchorSegmentID: segmentID,
            selectedSegmentIDs: [segmentID],
            targetSegmentID: nil,
            direction: nil,
            startFrame: selectionRange.startFrame,
            endFrame: selectionRange.endFrame,
            id: activeSegmentLongPressSelectionAction?.id ?? UUID()
        )
        updateSegmentLongPressSelectionAction(selection)
        if activeSelectionMoveDragKey == nil {
            beginSelectionMove(selection)
        }
        if let targetStartFrame = targetFrame {
            _ = updateSelectionMove(selection, targetStartFrame: targetStartFrame)
        }
        return selection
    }

    private func finishSegmentLongPressMerge(
        segmentID: UUID,
        translationX: CGFloat,
        targetFrame: Int?,
        resolutionContext: SubtitleSegmentSelectionActionState.ResolutionContext
    ) {
        let _ = translationX
        let selection = updateSegmentLongPressMerge(
            segmentID: segmentID,
            translationX: translationX,
            targetFrame: targetFrame,
            resolutionContext: resolutionContext
        )
        guard let selection else {
            onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        guard activeSelectionMoveDragKey == selectionDragKey(for: selection) else {
            onCancelSubtitleSelectionMove()
            clearSegmentLongPressMerge()
            return
        }
        let finalTargetStart = targetFrame ?? selection.startFrame
        finishSelectionMove(selection, targetStartFrame: finalTargetStart)
        clearSegmentLongPressMerge()
    }

    private func cancelSegmentLongPressMerge(segmentID: UUID) {
        guard activeSegmentLongPressSelectionAction?.anchorSegmentID == segmentID else { return }
        if let selection = activeSegmentLongPressSelectionAction, activeSelectionMoveDragKey == selectionDragKey(for: selection) {
            onCancelSubtitleSelectionMove()
        }
        clearSegmentLongPressMerge()
    }

    private func selectionDragKey(for selection: SubtitleSegmentSelectionActionState) -> String {
        "\(selection.anchorSegmentID.uuidString)-selection"
    }

    private func updateSegmentLongPressSelectionAction(_ selection: SubtitleSegmentSelectionActionState?) {
        guard selection != activeSegmentLongPressSelectionAction else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = selection
        }
    }

    private func clearSegmentLongPressMerge() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentLongPressSelectionAction = nil
        }
    }

    private func forcedSegmentSelectionAction(
        in visibleRealBlocks: [SegmentTimelineBlock],
        fps: Double
    ) -> SubtitleSegmentSelectionActionState? {
        guard let anchor = visibleRealBlocks.first?.segment,
              let target = visibleRealBlocks.dropFirst().first?.segment else {
            return nil
        }
        let targetFrame = FrameClockSync.segmentFrameRange(for: target, fps: fps).lowerBound
        return SubtitleSegmentSelectionActionState.resolve(
            from: subtitles,
            anchorSegmentID: anchor.id,
            translationX: SubtitleSegmentLongPressMergeGesturePolicy.minimumHorizontalTranslation + 8,
            targetFrame: targetFrame,
            fps: fps
        )
    }

    private func beginSegmentMove(segmentID: UUID) {
        activeSegmentMoveDragKey = "\(segmentID.uuidString)-center"
        segmentMoveFrameSmoother.reset(anchorFrame: segmentStartAnchorFrame(segmentID: segmentID))
        segmentMoveOriginalSubtitles = subtitles
        segmentMovePreviewFrameRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: videoState.normalizedFPS)
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleSegmentMove(segmentID)
    }

    @discardableResult
    private func updateSegmentMove(segmentID: UUID, targetStartFrame: Int) -> Int {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: segmentMovePauseSignature(
                segmentID: segmentID,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRanges = requestedMovedFrameRanges
        } else {
            movedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
                from: source,
                segmentID: segmentID,
                targetStartFrame: effectiveTargetStartFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            )
        }
        var previewFrameRanges = movedFrameRanges
        let originalRange = (segmentMovePreviewFrameRanges ?? SubtitleBoundaryAdjustment.frameRanges(from: source, fps: videoState.normalizedFPS))[segmentID]
        if let originalRange {
            previewFrameRanges[segmentID] = originalRange
        }
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolveSegmentMove(
                from: source,
                segmentID: segmentID,
                previewFrameRanges: movedFrameRanges
            )
        )
        guard previewFrameRanges != segmentMovePreviewFrameRanges else {
            return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
        }
        dragPreviewClock.scheduleSegmentMoveFrameRanges(previewFrameRanges)
        return movedFrameRanges[segmentID]?.startFrame ?? effectiveTargetStartFrame
    }

    private func finishSegmentMove(segmentID: UUID, targetStartFrame: Int) {
        let smoothedTargetStartFrame = segmentMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = segmentMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: source,
            segmentID: segmentID,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSegmentMove(
            from: source,
            segmentID: segmentID,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: segmentMovePauseSignature(
                segmentID: segmentID,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMovedFrameRanges[segmentID]?.startFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        onFinishSubtitleSegmentMove(segmentID, effectiveTargetStartFrame)
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSegmentMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            segmentMoveOriginalSubtitles = nil
            segmentMovePreviewFrameRanges = nil
        }
        dragPreviewClock.clearSegmentMoveFrameRanges()
        dragPreviewClock.endInteraction()
        segmentMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
    }

    private func beginSelectionMove(_ selection: SubtitleSegmentSelectionActionState) {
        activeSelectionMoveDragKey = "\(selection.anchorSegmentID.uuidString)-selection"
        selectionMoveFrameSmoother.reset(anchorFrame: selection.startFrame)
        selectionMoveOriginalSubtitles = subtitles
        segmentMovePauseLock.reset()
        dragPreviewClock.beginInteraction()
        onUserNavigationStarted()
        onBeginSubtitleSelectionMove(selection)
    }

    @discardableResult
    private func updateSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) -> Int {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedMinStartFrame = minimumStartFrame(in: requestedMovedFrameRanges)
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: requestedMinStartFrame,
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        let movedFrameRanges: [UUID: SubtitleBoundaryFrameRange]
        if effectiveTargetStartFrame == smoothedTargetStartFrame {
            movedFrameRanges = requestedMovedFrameRanges
        } else {
            movedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
                from: source,
                selection: selection,
                targetStartFrame: effectiveTargetStartFrame,
                fps: videoState.normalizedFPS,
                totalFrames: totalFrames
            )
        }
        applyBoundarySnapFeedback(
            SubtitleBoundarySnapFeedback.resolveSelectionMove(
                from: source,
                selection: selection,
                previewFrameRanges: movedFrameRanges
            )
        )
        onUpdateSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        let minStartFrame = minimumStartFrame(in: movedFrameRanges)
        return minStartFrame ?? effectiveTargetStartFrame
    }

    private func finishSelectionMove(_ selection: SubtitleSegmentSelectionActionState, targetStartFrame: Int) {
        let smoothedTargetStartFrame = selectionMoveFrameSmoother.filteredFrame(targetStartFrame)
        let source = selectionMoveOriginalSubtitles ?? subtitles
        let requestedMovedFrameRanges = SubtitleBoundaryAdjustment.movedSelectionFrameRanges(
            from: source,
            selection: selection,
            targetStartFrame: smoothedTargetStartFrame,
            fps: videoState.normalizedFPS,
            totalFrames: totalFrames
        )
        let requestedSnapFeedback = SubtitleBoundarySnapFeedback.resolveSelectionMove(
            from: source,
            selection: selection,
            previewFrameRanges: requestedMovedFrameRanges
        )
        let effectiveTargetStartFrame = segmentMovePauseLock.resolvedFrame(
            requestedFrame: smoothedTargetStartFrame,
            pauseSignature: selectionMovePauseSignature(
                selection: selection,
                snapFeedback: requestedSnapFeedback
            ),
            snappedFrame: minimumStartFrame(in: requestedMovedFrameRanges),
            pauseDuration: BoundaryHandleInteractionTuning.mergeProposalPauseDuration,
            snapDistance: BoundaryHandleInteractionTuning.mergeProposalPauseSnapDistance
        )
        onFinishSubtitleSelectionMove(selection, effectiveTargetStartFrame)
        onCancelSubtitleSelectionMove()
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeSelectionMoveDragKey = nil
            activeBoundarySnapFeedback = nil
            selectionMoveOriginalSubtitles = nil
        }
        dragPreviewClock.endInteraction()
        selectionMoveFrameSmoother.reset()
        segmentMovePauseLock.reset()
    }

    private func configureDragPreviewClock() {
        dragPreviewClock.configure(
            displayFPS: PlaybackRefreshClock.supportedDisplayFPS(),
            onBoundaryFrameRanges: { ranges in
                applyBoundaryPreviewFrameRanges(ranges)
            },
            onSegmentMoveFrameRanges: { ranges in
                applySegmentMovePreviewFrameRanges(ranges)
            }
        )
    }

    private func applyBoundaryPreviewFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard ranges != boundaryDragPreviewFrameRanges else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            boundaryDragPreviewFrameRanges = ranges
        }
    }

    private func applyBoundarySnapFeedback(_ feedback: SubtitleBoundarySnapFeedback?) {
        guard feedback != activeBoundarySnapFeedback else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            activeBoundarySnapFeedback = feedback
        }
    }

    private func isPlayheadSnapFeedback(
        _ feedback: SubtitleBoundarySnapFeedback?,
        segmentID: UUID,
        edge: SubtitleBoundaryEdge
    ) -> Bool {
        guard let feedback else { return false }
        return feedback.segmentID == segmentID
            && feedback.edge == edge
            && feedback.candidateKind == "playhead"
    }

    private func applySegmentMovePreviewFrameRanges(_ ranges: [UUID: SubtitleBoundaryFrameRange]) {
        guard ranges != segmentMovePreviewFrameRanges else { return }
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            segmentMovePreviewFrameRanges = ranges
        }
    }

    private func boundaryAnchorFrame(segmentID: UUID, edge: SubtitleBoundaryEdge) -> Int? {
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS)
        switch edge {
        case .start:
            return range.lowerBound
        case .end:
            return range.upperBound
        }
    }

    private func segmentStartAnchorFrame(segmentID: UUID) -> Int? {
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        return FrameClockSync.segmentFrameRange(for: segment, fps: videoState.normalizedFPS).lowerBound
    }

    private func minimumStartFrame(
        in ranges: [UUID: SubtitleBoundaryFrameRange]
    ) -> Int? {
        let minStartFrame = ranges.values.map(\.startFrame).min()
        return minStartFrame
    }

    private func segmentMovePauseSignature(
        segmentID: UUID,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        guard let snapFeedback,
              snapFeedback.segmentID == segmentID,
              snapFeedback.candidateKind != "timeline" else {
            return nil
        }
        // CORE UX FEATURE: body-drag subtitle movement must keep the same
        // magnetic stop semantics as boundary-arrow dragging, even when zoomed
        // out enough to hide arrow controls.
        // 삭제 금지: zoom-independent segment attach behavior depends on this.
        return "segment-move|\(segmentID.uuidString)|\(snapFeedback.edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    private func selectionMovePauseSignature(
        selection: SubtitleSegmentSelectionActionState,
        snapFeedback: SubtitleBoundarySnapFeedback?
    ) -> String? {
        guard let snapFeedback,
              snapFeedback.candidateKind != "timeline" else {
            return nil
        }
        let selectedIDs = selection.selectedSegmentIDs
            .map(\.uuidString)
            .sorted()
            .joined(separator: ",")
        return "selection-move|\(selection.anchorSegmentID.uuidString)|\(selectedIDs)|\(snapFeedback.edge.rawValue)|\(snapFeedback.snapFrame)"
    }

    private func forcedBoundarySnapFeedback(
        in blocks: [SegmentTimelineBlock],
        totalFrames: Int
    ) -> SubtitleBoundarySnapFeedback? {
        guard ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK"] == "1",
              let block = blocks.first(where: { !$0.segment.isGap }) else {
            return nil
        }
        let candidateKind = ProcessInfo.processInfo.environment["AISS_FORCE_SUBTITLE_SNAP_FEEDBACK_KIND"]
            .flatMap { $0.isEmpty ? nil : $0 }
            ?? "snapshot"
        return SubtitleBoundarySnapFeedback(
            segmentID: block.segment.id,
            edge: .end,
            behavior: .singleEdge,
            snapFrame: FrameClockSync.clampedFrame(block.endFrame, totalFrames: max(totalFrames, 1)),
            candidateKind: candidateKind
        )
    }
}

private enum TimelineBoundaryDragCoordinateSpace {
    static let name = "subtitle-boundary-drag-content"
}

private struct SegmentTimelineBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let startFrame: Int
    let endFrame: Int

    var centerFrame: Int {
        startFrame + max(0, endFrame - startFrame) / 2
    }
}

private struct SegmentTimelineRenderBlock: Identifiable {
    let id: UUID
    let segment: SubtitleSegment
    let rect: CGRect
}

private struct SegmentTimelineBlockCollection {
    let blocks: [SegmentTimelineBlock]
    let blocksByID: [UUID: SegmentTimelineBlock]
}

private struct SubtitleBoundarySnapFeedback: Equatable, Sendable {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let behavior: SubtitleBoundaryDragBehavior
    let snapFrame: Int
    let candidateKind: String

    static func resolve(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        requestedFrame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]? = nil,
        fps: Double,
        totalFrames: Int,
        playheadFrame: Int? = nil
    ) -> SubtitleBoundarySnapFeedback? {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        guard let segment = subtitles.first(where: { $0.id == segmentID }) else {
            return nil
        }
        let segmentRange = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
        let originalFrame = edge == .start ? segmentRange.lowerBound : segmentRange.upperBound
        let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        let resolvedTotalFrames = max(1, totalFrames, inferredTotalFrames, requestedFrame, originalFrame)
        let candidates = SubtitleBoundarySnapping.candidates(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: resolvedTotalFrames,
            excluding: segmentID,
            playheadFrame: playheadFrame
        )
        let result = SubtitleBoundarySnapping.snapResult(
            requestedFrame: requestedFrame,
            candidates: candidates,
            fps: normalizedFPS,
            minimumFrame: 0,
            maximumFrame: resolvedTotalFrames,
            excludedOriginalFrames: Set([originalFrame])
        )
        guard let candidate = result.candidate else {
            return resolvePreviewAttachment(
                from: subtitles,
                segmentID: segmentID,
                edge: edge,
                behavior: behavior,
                previewFrameRanges: previewFrameRanges
            )
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            snapFrame: result.snappedFrame,
            candidateKind: candidate.kind
        )
    }

    static func resolveSegmentMove(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundarySnapFeedback? {
        resolvePreviewAttachment(
            from: subtitles,
            segmentID: segmentID,
            edge: .start,
            behavior: .pairedBoundary,
            previewFrameRanges: previewFrameRanges
        ) ?? resolvePreviewAttachment(
            from: subtitles,
            segmentID: segmentID,
            edge: .end,
            behavior: .pairedBoundary,
            previewFrameRanges: previewFrameRanges
        )
    }

    static func resolveSelectionMove(
        from subtitles: [SubtitleSegment],
        selection: SubtitleSegmentSelectionActionState,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> SubtitleBoundarySnapFeedback? {
        let selectedIDs = Set(selection.selectedSegmentIDs)
        let selectedRanges = selection.selectedSegmentIDs.compactMap { previewFrameRanges[$0] }
        guard !selectedRanges.isEmpty else { return nil }
        let selectionSpan = frameSpan(
            of: selectedRanges.map { ($0.startFrame, $0.endFrame) },
            default: (selection.startFrame, selection.endFrame)
        )
        let selectionStartFrame = selectionSpan.min
        let selectionEndFrame = selectionSpan.max

        if let attachedKind = attachedCandidateKind(
            from: subtitles,
            excluding: selectedIDs,
            frame: selectionStartFrame,
            previewFrameRanges: previewFrameRanges
        ) {
            return SubtitleBoundarySnapFeedback(
                segmentID: selection.anchorSegmentID,
                edge: .start,
                behavior: .pairedBoundary,
                snapFrame: selectionStartFrame,
                candidateKind: attachedKind
            )
        }

        guard let attachedKind = attachedCandidateKind(
            from: subtitles,
            excluding: selectedIDs,
            frame: selectionEndFrame,
            previewFrameRanges: previewFrameRanges
        ) else {
            return nil
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: selection.anchorSegmentID,
            edge: .end,
            behavior: .pairedBoundary,
            snapFrame: selectionEndFrame,
            candidateKind: attachedKind
        )
    }

    private static func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)],
        default: (min: Int, max: Int)
    ) -> (min: Int, max: Int) {
        guard !ranges.isEmpty else { return `default` }
        return frameSpan(of: ranges)
    }

    private static func frameSpan(
        of ranges: [(startFrame: Int, endFrame: Int)]
    ) -> (min: Int, max: Int) {
        var minFrame = Int.max
        var maxFrame = Int.min
        for range in ranges {
            minFrame = min(minFrame, range.startFrame)
            maxFrame = max(maxFrame, range.endFrame)
        }

        if minFrame == Int.max {
            return (0, 0)
        }
        return (minFrame, maxFrame)
    }

    private static func resolvePreviewAttachment(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        edge: SubtitleBoundaryEdge,
        behavior: SubtitleBoundaryDragBehavior,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]?
    ) -> SubtitleBoundarySnapFeedback? {
        guard let previewFrameRanges,
              let currentRange = previewFrameRanges[segmentID],
              let attachedKind = attachedCandidateKind(
                from: subtitles,
                segmentID: segmentID,
                frame: edge == .start ? currentRange.startFrame : currentRange.endFrame,
                previewFrameRanges: previewFrameRanges
              ) else {
            return nil
        }
        return SubtitleBoundarySnapFeedback(
            segmentID: segmentID,
            edge: edge,
            behavior: behavior,
            snapFrame: edge == .start ? currentRange.startFrame : currentRange.endFrame,
            candidateKind: attachedKind
        )
    }

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> String? {
        return attachedCandidateKind(
            from: subtitles,
            excluding: Set([segmentID]),
            frame: frame,
            previewFrameRanges: previewFrameRanges
        )
    }

    private static func attachedCandidateKind(
        from subtitles: [SubtitleSegment],
        excluding excludedIDs: Set<UUID>,
        frame: Int,
        previewFrameRanges: [UUID: SubtitleBoundaryFrameRange]
    ) -> String? {
        var bestKind: String?
        var bestPriority = Int.min
        for segment in subtitles where !excludedIDs.contains(segment.id) {
            guard let range = previewFrameRanges[segment.id] else { continue }
            let isAttached = abs(range.startFrame - frame) <= 1 || abs(range.endFrame - frame) <= 1
            guard isAttached else { continue }
            let kind = segment.isGap ? "gap" : "subtitle"
            let priority = candidatePriority(kind)
            if priority > bestPriority {
                bestKind = kind
                bestPriority = priority
            }
        }
        return bestKind
    }

    private static func candidatePriority(_ kind: String) -> Int {
        switch kind {
        case "subtitle":
            return 10
        case "playhead":
            return 9
        case "gap":
            return 8
        case "timeline":
            return 5
        default:
            return 0
        }
    }
}

private struct SubtitleBoundarySnapFeedbackView: View {
    let xPosition: CGFloat
    let topY: CGFloat
    let bottomY: CGFloat

    var body: some View {
        let height = max(1, bottomY - topY)
        let accent = Color.red.opacity(0.5)
        Path { path in
            path.move(to: CGPoint(x: 0.4, y: 0))
            path.addLine(to: CGPoint(x: 0.4, y: height))
        }
        .stroke(
            accent,
            style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [4, 5])
        )
        .frame(width: 1, height: height)
        .position(x: xPosition, y: topY + height / 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SubtitleSegmentTrackCanvasLayer: View {
    let renderBlocks: [SegmentTimelineRenderBlock]
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            for block in orderedBlocks {
                draw(block: block, in: size, context: &context)
            }
        }
        .subtitleTrackDrawingGroupIfNeeded()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var orderedBlocks: [SegmentTimelineRenderBlock] {
        guard !mergePreviewCandidateSegmentIDs.isEmpty else { return renderBlocks }
        var regularBlocks: [SegmentTimelineRenderBlock] = []
        var mergePreviewBlocks: [SegmentTimelineRenderBlock] = []
        regularBlocks.reserveCapacity(renderBlocks.count)
        mergePreviewBlocks.reserveCapacity(min(renderBlocks.count, mergePreviewCandidateSegmentIDs.count))

        for renderBlock in renderBlocks {
            if mergePreviewCandidateSegmentIDs.contains(renderBlock.segment.id) {
                mergePreviewBlocks.append(renderBlock)
            } else {
                regularBlocks.append(renderBlock)
            }
        }
        return regularBlocks + mergePreviewBlocks
    }

    private func draw(
        block: SegmentTimelineRenderBlock,
        in size: CGSize,
        context: inout GraphicsContext
    ) {
        guard block.rect.minX <= size.width, block.rect.maxX >= 0 else { return }
        let path = Path(block.rect)
        let style = visualStyle(for: block.segment)
        context.fill(path, with: .color(style.fill))
    }

    private func visualStyle(for segment: SubtitleSegment) -> BlockVisualStyle {
        let chromeStyle = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )
        return BlockVisualStyle(fill: chromeStyle.fill)
    }

    private struct BlockVisualStyle {
        let fill: Color
    }
}

private struct SegmentTimelineChromeOverlayView: View {
    let segment: SubtitleSegment
    let activeSubtitleID: UUID?
    let selectedSubtitleID: UUID?
    let editingSubtitleID: UUID?
    let overlappingSubtitleIDs: Set<UUID>
    let boundaryDragAdjustedSegmentIDs: Set<UUID>
    let longPressSelectedSegmentIDs: Set<UUID>
    let mergePreviewCandidateSegmentIDs: Set<UUID>
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        let style = SegmentTimelineChromeStyleResolver.resolve(
            segment: segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            boundaryDragAdjustedSegmentIDs: boundaryDragAdjustedSegmentIDs,
            longPressSelectedSegmentIDs: longPressSelectedSegmentIDs,
            mergePreviewCandidateSegmentIDs: mergePreviewCandidateSegmentIDs,
            palette: editorInterfaceSettings.palette
        )

        Group {
            if style.usesDashedStroke {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        style.stroke,
                        style: StrokeStyle(lineWidth: style.lineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(style.stroke, lineWidth: style.lineWidth)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct SegmentTimelineChromeStyle {
    let fill: Color
    let stroke: Color
    let lineWidth: CGFloat
    let usesDashedStroke: Bool
}

enum SegmentTimelineChromeStyleResolver {
    static func resolve(
        segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?,
        overlappingSubtitleIDs: Set<UUID>,
        boundaryDragAdjustedSegmentIDs: Set<UUID>,
        longPressSelectedSegmentIDs: Set<UUID>,
        mergePreviewCandidateSegmentIDs: Set<UUID>,
        palette: EditorChromePalette
    ) -> SegmentTimelineChromeStyle {
        let segmentID = segment.id
        let isGap = segment.isGap
        let isOverlap = overlappingSubtitleIDs.contains(segmentID)
        let isBoundaryAdjusted = boundaryDragAdjustedSegmentIDs.contains(segmentID)
        let isLongPressSelected = longPressSelectedSegmentIDs.contains(segmentID)
        let isMergePreview = mergePreviewCandidateSegmentIDs.contains(segmentID)
        let active = isActive(
            segment,
            activeSubtitleID: activeSubtitleID,
            selectedSubtitleID: selectedSubtitleID,
            editingSubtitleID: editingSubtitleID
        )
        let overlapStrokeOpacity: CGFloat = (segmentID == selectedSubtitleID || isLongPressSelected) ? 1.0 : 0.5

        let fill: Color = {
            if isGap {
                return palette.panelBackgroundAlt.opacity(0.56)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.50)
            }
            if isLongPressSelected {
                return palette.accentSecondary.opacity(0.50)
            }
            return active
                ? palette.selectedSubtitleSegmentFill
                : palette.inactiveSegmentFill
        }()

        let stroke: Color = {
            if isOverlap {
                return Color.red.opacity(overlapStrokeOpacity)
            }
            if isBoundaryAdjusted {
                return (
                    palette.isWhiteModeEnabled
                        ? palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            }
            if isGap {
                return palette.gapStroke
            }
            if isLongPressSelected {
                return palette.accentSecondary.opacity(0.95)
            }
            if isMergePreview {
                return palette.accentPrimary.opacity(0.86)
            }
            return active
                ? palette.accentPrimaryStroke
                : palette.inactiveSegmentStroke
        }()

        let lineWidth: CGFloat = {
            if isOverlap || isBoundaryAdjusted {
                return 2.3
            }
            if isLongPressSelected {
                return 3
            }
            if isMergePreview {
                return 2
            }
            return active ? 2 : 1
        }()

        return SegmentTimelineChromeStyle(
            fill: fill,
            stroke: stroke,
            lineWidth: lineWidth,
            usesDashedStroke: isBoundaryAdjusted
        )
    }

    private static func isActive(
        _ segment: SubtitleSegment,
        activeSubtitleID: UUID?,
        selectedSubtitleID: UUID?,
        editingSubtitleID: UUID?
    ) -> Bool {
        segment.id == activeSubtitleID ||
            segment.id == selectedSubtitleID ||
            segment.id == editingSubtitleID
    }
}

private extension View {
    @ViewBuilder
    func subtitleTrackDrawingGroupIfNeeded() -> some View {
        if TimelineRenderPerformanceTuning.usesSubtitleSegmentDrawingGroup {
            drawingGroup(opaque: false, colorMode: .linear)
        } else {
            self
        }
    }
}

private struct SegmentTimelineBlockView: View {
    let block: SegmentTimelineBlock
    let isActive: Bool
    let isSelected: Bool
    let isTextEditing: Bool
    let hasUnsavedTextChange: Bool
    let isLongPressSelected: Bool
    let isOverlappingSegment: Bool
    let isBoundaryDragAdjustedSegment: Bool
    let onTouchSelectSegment: (UUID) -> Void
    let onSelectSegment: (UUID, Int?) -> Void
    let onAddSubtitleFromSilenceSegment: (SubtitleSegment) -> Void
    let keyboardNavigationController: EditorTextInputNavigationController
    let onBeginTextEditing: (UUID) -> Void
    let onEditText: (UUID, String) -> Void
    let onTextFocusChanged: (UUID, Bool) -> Void
    let displayWidth: CGFloat
    let contentWidth: CGFloat
    let contentStartX: CGFloat
    let contentTopY: CGFloat
    let totalFrames: Int
    let drawsCanvasChrome: Bool
    let isInteractionLocked: Bool
    let showsPlayheadTail: Bool
    let playheadContentX: CGFloat?
    let playheadVisualState: PlayheadVisualState
    let allowsBodyDrag: Bool
    let usesLiveMovePreview: Bool
    let allowsLongPressMerge: Bool
    let onBeginLongPressMerge: () -> Void
    let onUpdateLongPressMerge: (CGFloat, Int?) -> Void
    let onFinishLongPressMerge: (CGFloat, Int?) -> Void
    let onCancelLongPressMerge: () -> Void
    let onBeginSegmentMove: () -> Void
    let onUpdateSegmentMove: (Int) -> Int
    let onFinishSegmentMove: (Int) -> Void
    let onAssignNextSpeaker: () -> Void
    @State private var draftText: String
    @State private var bodyDragMode: SegmentBodyDragMode?
    @State private var lastBodyMoveFrame: Int?
    @State private var bodyDragTouchOffsetX: CGFloat?
    @State private var longPressTouchOffsetX: CGFloat?
    @State private var bodyMoveVisualOffsetX: CGFloat = 0
    @State private var bodyMoveFrameSmoother = SubtitleDragFrameSmoother.immediateResponse()
    @State private var isTextFocused = false
    @State private var pendingTextCommitTask: Task<Void, Never>?
    @State private var isLongPressMergeActive = false
    @State private var lastLongPressUpdateFrame: Int?
    @State private var lastLongPressUpdateDirection: SubtitleSegmentSelectionActionState.Direction?
    @State private var didPrimeTouchSelection = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    private let textCommitDebounceNanoseconds: UInt64 = 180_000_000

    init(
        block: SegmentTimelineBlock,
        isActive: Bool,
        isSelected: Bool,
        isTextEditing: Bool,
        hasUnsavedTextChange: Bool,
        isLongPressSelected: Bool,
        isOverlappingSegment: Bool,
        isBoundaryDragAdjustedSegment: Bool,
        onTouchSelectSegment: @escaping (UUID) -> Void,
        onSelectSegment: @escaping (UUID, Int?) -> Void,
        onAddSubtitleFromSilenceSegment: @escaping (SubtitleSegment) -> Void,
        keyboardNavigationController: EditorTextInputNavigationController,
        onBeginTextEditing: @escaping (UUID) -> Void,
        onEditText: @escaping (UUID, String) -> Void,
        onTextFocusChanged: @escaping (UUID, Bool) -> Void,
        displayWidth: CGFloat,
        contentWidth: CGFloat,
        contentStartX: CGFloat,
        contentTopY: CGFloat,
        totalFrames: Int,
        drawsCanvasChrome: Bool = true,
        isInteractionLocked: Bool = false,
        showsPlayheadTail: Bool = false,
        playheadContentX: CGFloat? = nil,
        playheadVisualState: PlayheadVisualState = .normal,
        allowsBodyDrag: Bool = true,
        usesLiveMovePreview: Bool = false,
        allowsLongPressMerge: Bool = false,
        onBeginLongPressMerge: @escaping () -> Void = {},
        onUpdateLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onFinishLongPressMerge: @escaping (CGFloat, Int?) -> Void = { _, _ in },
        onCancelLongPressMerge: @escaping () -> Void = {},
        onBeginSegmentMove: @escaping () -> Void,
        onUpdateSegmentMove: @escaping (Int) -> Int,
        onFinishSegmentMove: @escaping (Int) -> Void,
        onAssignNextSpeaker: @escaping () -> Void
    ) {
        self.block = block
        self.isActive = isActive
        self.isSelected = isSelected
        self.isTextEditing = isTextEditing
        self.hasUnsavedTextChange = hasUnsavedTextChange
        self.isLongPressSelected = isLongPressSelected
        self.isOverlappingSegment = isOverlappingSegment
        self.isBoundaryDragAdjustedSegment = isBoundaryDragAdjustedSegment
        self.onTouchSelectSegment = onTouchSelectSegment
        self.onSelectSegment = onSelectSegment
        self.onAddSubtitleFromSilenceSegment = onAddSubtitleFromSilenceSegment
        self.keyboardNavigationController = keyboardNavigationController
        self.onBeginTextEditing = onBeginTextEditing
        self.onEditText = onEditText
        self.onTextFocusChanged = onTextFocusChanged
        self.displayWidth = displayWidth
        self.contentWidth = contentWidth
        self.contentStartX = contentStartX
        self.contentTopY = contentTopY
        self.totalFrames = totalFrames
        self.drawsCanvasChrome = drawsCanvasChrome
        self.isInteractionLocked = isInteractionLocked
        self.showsPlayheadTail = showsPlayheadTail
        self.playheadContentX = playheadContentX
        self.playheadVisualState = playheadVisualState
        self.allowsBodyDrag = allowsBodyDrag
        self.usesLiveMovePreview = usesLiveMovePreview
        self.allowsLongPressMerge = allowsLongPressMerge
        self.onBeginLongPressMerge = onBeginLongPressMerge
        self.onUpdateLongPressMerge = onUpdateLongPressMerge
        self.onFinishLongPressMerge = onFinishLongPressMerge
        self.onCancelLongPressMerge = onCancelLongPressMerge
        self.onBeginSegmentMove = onBeginSegmentMove
        self.onUpdateSegmentMove = onUpdateSegmentMove
        self.onFinishSegmentMove = onFinishSegmentMove
        self.onAssignNextSpeaker = onAssignNextSpeaker
        _draftText = State(initialValue: block.segment.text)
    }

    var body: some View {
        Group {
            if block.segment.isGap {
                ZStack {
                    Button {
                        onAddSubtitleFromSilenceSegment(block.segment)
                    } label: {
                        Text("+")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                    .background(drawsCanvasChrome ? editorInterfaceSettings.palette.panelBackgroundAlt.opacity(0.56) : Color.clear)
                    .overlay(gapChromeOverlay)
                    .contentShape(Rectangle())
                    .accessibilityLabel("Add subtitle from silence")

                    timelinePlayheadTailOverlay
                }
            } else {
                let segment = block.segment
                ZStack {
                    if drawsCanvasChrome {
                        (isActive ? editorInterfaceSettings.palette.selectedSubtitleSegmentFill : editorInterfaceSettings.palette.inactiveSegmentFill)
                    } else {
                        Color.clear
                    }

                    timelinePlayheadTailOverlay

                    timelineTextBody(segment: segment, edgeInset: blockEdgeInset)
                }
                .simultaneousGesture(segmentBodyGesture)
                .simultaneousGesture(segmentLongPressMergeGesture)
                .overlay(segmentChromeOverlay)
                .contentShape(Rectangle())
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Subtitle segment")
                .accessibilityValue(segmentAccessibilityValue)
                .accessibilityIdentifier("tile.subtitle_segment.\(segment.index)")
                .simultaneousGesture(segmentTouchSelectionGesture)
                .overlay {
                    if !isInteractionLocked && !isTextEditing {
                        TimelineSegmentTapRecognizerOverlay(
                            onSingleTap: { xLocation in
                                // 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
                                onSelectSegment(segment.id, tapFrame(locationX: xLocation, width: blockDisplayWidth))
                            },
                            onDoubleTap: {
                                // 삭제 금지: 더블클릭으로 텍스트 편집 진입
                                onBeginTextEditing(segment.id)
                            }
                        )
                        .allowsHitTesting(true)
                    }
                }
                .offset(x: bodyMoveVisualOffsetX)
                .compositingGroup()
            }
        }
        .zIndex(bodyMoveVisualOffsetX == 0 ? 0 : 10)
        .transaction { transaction in
            transaction.disablesAnimations = true
            transaction.animation = nil
        }
        .onChange(of: isTextEditing) { _, editing in
            if editing {
                draftText = block.segment.text
                DispatchQueue.main.async {
                    isTextFocused = true
                }
            } else {
                flushPendingTextCommit()
                isTextFocused = false
            }
        }
        .onChange(of: block.segment.text) { _, newValue in
            if !isTextFocused, draftText != newValue {
                draftText = newValue
            }
        }
        .onChange(of: isTextFocused) { _, focused in
            guard !block.segment.isGap else { return }
            if !focused {
                flushPendingTextCommit()
            }
            onTextFocusChanged(block.segment.id, focused)
        }
        .onAppear {
            guard isTextEditing, !block.segment.isGap else { return }
            draftText = block.segment.text
            DispatchQueue.main.async {
                isTextFocused = true
            }
        }
        .onDisappear {
            flushPendingTextCommit()
        }
    }

    @ViewBuilder
    private var gapChromeOverlay: some View {
        if drawsCanvasChrome {
            RoundedRectangle(cornerRadius: 0)
                .strokeBorder(editorInterfaceSettings.palette.gapStroke, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var segmentChromeOverlay: some View {
        if drawsCanvasChrome {
            let overlapBorderOpacity: CGFloat = (isSelected || isLongPressSelected) ? 1.0 : 0.5
            let overlayColor: Color = if isOverlappingSegment {
                Color.red.opacity(overlapBorderOpacity)
            } else if isBoundaryDragAdjustedSegment {
                (
                    editorInterfaceSettings.whiteModeEnabled
                        ? editorInterfaceSettings.palette.accentAlert
                        : Color(red: 1.0, green: 0.02, blue: 0.38)
                )
                .opacity(0.95)
            } else if isLongPressSelected {
                editorInterfaceSettings.palette.accentSecondary.opacity(0.95)
            } else {
                isActive ? editorInterfaceSettings.palette.accentPrimaryStroke : editorInterfaceSettings.palette.inactiveSegmentStroke
            }
            let overlayLineWidth: CGFloat = if isOverlappingSegment || isBoundaryDragAdjustedSegment {
                2
            } else if isLongPressSelected || isActive {
                2
            } else {
                1
            }
            if isBoundaryDragAdjustedSegment {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(
                        overlayColor,
                        style: StrokeStyle(lineWidth: overlayLineWidth, dash: [4, 3], dashPhase: 0)
                    )
            } else {
                RoundedRectangle(cornerRadius: 0)
                    .strokeBorder(overlayColor, lineWidth: overlayLineWidth)
            }
        }
    }

    private var blockDisplayWidth: CGFloat {
        max(1, CGFloat(blockDurationFrames) / CGFloat(max(totalFrames, 1)) * contentWidth)
    }

    private var blockDurationFrames: Int {
        max(1, block.endFrame - block.startFrame)
    }

    private var blockEdgeInset: CGFloat {
        min(58, max(46, blockDisplayWidth * 0.2))
    }

    private var usesAggressivePhoneSegmentSimplification: Bool {
        UIDevice.current.userInterfaceIdiom == .phone && blockDisplayWidth < 88
    }

    private var shouldRenderTimelineText: Bool {
        TimelineSubtitleSegmentContentVisibilityPolicy.shouldRenderText(
            blockDisplayWidth: Double(blockDisplayWidth),
            isTextEditing: isTextEditing,
            usesAggressivePhoneSegmentSimplification: usesAggressivePhoneSegmentSimplification
        )
    }

    private func tapFrame(locationX: CGFloat, width: CGFloat) -> Int {
        let boundedX = min(max(locationX, 0), max(width, 1))
        let frameSpan = max(1, block.endFrame - block.startFrame)
        let offsetFrame = Int((boundedX / max(width, 1) * CGFloat(frameSpan)).rounded())
        let frame = block.startFrame + offsetFrame
        let upperPlayableFrame = max(block.startFrame, block.endFrame - 1)
        return min(max(frame, block.startFrame), upperPlayableFrame)
    }

    @ViewBuilder
    private func timelineTextBody(segment: SubtitleSegment, edgeInset: CGFloat) -> some View {
        if !shouldRenderTimelineText {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if isTextEditing {
                    SubtitleMultilineTextInputView(
                        text: $draftText,
                        isFocused: $isTextFocused,
                        font: .systemFont(
                            ofSize: EditorTextScaleMetrics.timelineFontSize(for: editorInterfaceSettings),
                            weight: .medium
                        ),
                        textColor: timelineTextColor,
                        textAlignment: .center,
                        accessibilityIdentifier: "field.subtitle_timeline_text.\(segment.index)",
                        keyboardNavigationController: keyboardNavigationController,
                        keyboardNavigationMode: .timeline,
                        keyboardNavigationSegmentID: segment.id,
                        onReturnWithoutShift: {
                            isTextFocused = false
                        }
                    )
                        .frame(
                            minHeight: 22,
                            maxHeight: EditorTextScaleMetrics.timelineTextInputMaxHeight(for: editorInterfaceSettings)
                        )
                        .onChange(of: draftText) { _, newValue in
                            scheduleTextCommit(for: newValue)
                        }
                        .accessibilityLabel("Subtitle segment text")
                        .accessibilityIdentifier("field.subtitle_timeline_text.\(segment.index)")
                } else {
                    TimelineSubtitleSegmentTextContentView(
                        text: segment.text,
                        hasUnsavedTextChange: hasUnsavedTextChange,
                        hasRecognizedVoiceInputText: hasRecognizedVoiceInputText,
                        edgeInset: edgeInset
                    )
                }
            }
            .frame(
                maxWidth: .infinity,
                maxHeight: .infinity,
                alignment: isTextEditing ? .center : .leading
            )
        }
    }

    private var timelineTextColor: Color {
        hasUnsavedTextChange
            ? (hasRecognizedVoiceInputText
                ? editorInterfaceSettings.palette.recognizedVoiceInputTextAccent
                : editorInterfaceSettings.palette.accentWarning)
            : editorInterfaceSettings.palette.primaryText
    }

    private var hasRecognizedVoiceInputText: Bool {
        VoiceInputPlaceholderPolicy.isRecognizedTranscript(block.segment)
    }

    @ViewBuilder
    private var timelinePlayheadTailOverlay: some View {
        if showsPlayheadTail,
           let playheadContentX,
           let localX = PlayheadVisualState.subtitleTrackSegmentTailLocalX(
            playheadContentX: playheadContentX,
            segmentStartX: contentStartX,
            segmentWidth: displayWidth
        ) {
            Rectangle()
                .fill(
                    Color.playheadAccent(
                        for: playheadVisualState,
                        whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
                    )
                    .opacity(PlayheadVisualState.subtitleTrackSegmentTailOpacity)
                )
                .frame(width: 1, height: segmentBlockHeightForTimeline)
                .position(
                    x: min(max(0, localX), displayWidth),
                    y: segmentBlockHeightForTimeline / 2
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var segmentBlockHeightForTimeline: CGFloat {
        EditorTextScaleMetrics.timelineSegmentBlockHeight(for: editorInterfaceSettings)
    }

    private func scheduleTextCommit(for newValue: String) {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: textCommitDebounceNanoseconds)
            guard !Task.isCancelled, draftText == newValue else { return }
            pendingTextCommitTask = nil
            onEditText(block.segment.id, newValue)
        }
    }

    private func flushPendingTextCommit() {
        pendingTextCommitTask?.cancel()
        pendingTextCommitTask = nil
        onEditText(block.segment.id, draftText)
    }

    private var segmentAccessibilityValue: String {
        TimelineSubtitleSegmentTouchSelectionPolicy.accessibilityValue(
            isSelected: isSelected,
            text: block.segment.text
        )
    }

    private var segmentTouchSelectionGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { _ in
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                primeTouchSelectionIfNeeded()
            }
            .onEnded { _ in
                didPrimeTouchSelection = false
            }
    }

    private var segmentBodyGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name))
            .onChanged { value in
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                if bodyDragMode == nil {
                    guard allowsBodyDrag, !isLongPressMergeActive else { return }
                    let intent = SubtitleSegmentSliceGesture.intentForChanged(
                        translation: value.translation
                    )
                    if intent == .move {
                        bodyDragMode = .move
                        bodyDragTouchOffsetX = value.startLocation.x - contentStartX
                        lastBodyMoveFrame = nil
                        bodyMoveFrameSmoother.reset(anchorFrame: block.startFrame)
                        onBeginSegmentMove()
                    }
                }
                guard bodyDragMode == .move else { return }
                let frame = bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value))
                guard frame != lastBodyMoveFrame else { return }
                lastBodyMoveFrame = frame
                let previewFrame = onUpdateSegmentMove(frame)
                if usesLiveMovePreview {
                    resetBodyMoveVisualOffset()
                } else {
                    updateBodyMoveVisualOffset(targetStartFrame: previewFrame)
                }
            }
            .onEnded { value in
                defer {
                    bodyDragMode = nil
                    lastBodyMoveFrame = nil
                    bodyDragTouchOffsetX = nil
                    bodyMoveFrameSmoother.reset()
                    resetBodyMoveVisualOffset()
                }
                guard !isInteractionLocked, !block.segment.isGap, !isTextEditing else { return }
                guard bodyDragMode == .move else { return }
                onFinishSegmentMove(bodyMoveFrameSmoother.filteredFrame(targetStartFrame(for: value)))
            }
    }

    private var segmentLongPressMergeGesture: some Gesture {
        LongPressGesture(
            minimumDuration: SubtitleSegmentLongPressMergeGesturePolicy.activationDuration,
            maximumDistance: SubtitleSegmentLongPressMergeGesturePolicy.maximumTouchTravel
        )
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)))
            .onChanged { value in
                guard !isInteractionLocked, allowsLongPressMerge, !block.segment.isGap, !isTextEditing else { return }
                switch value {
                case .first(true):
                    beginLongPressMergeIfNeeded()
                case .second(true, let dragValue):
                    beginLongPressMergeIfNeeded(
                        touchLocationX: dragValue?.startLocation.x
                    )
                    guard let dragValue else { return }
                    let targetFrame = longPressTargetStartFrame(for: dragValue)
                    guard shouldDispatchLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    ) else {
                        return
                    }
                    recordLongPressMergeUpdate(
                        translationX: dragValue.translation.width,
                        targetFrame: targetFrame
                    )
                    onUpdateLongPressMerge(dragValue.translation.width, targetFrame)
                default:
                    break
                }
            }
            .onEnded { value in
                defer {
                    isLongPressMergeActive = false
                    resetLongPressMergeUpdateTracking()
                }
                guard !isInteractionLocked, allowsLongPressMerge, !block.segment.isGap, !isTextEditing else {
                    onCancelLongPressMerge()
                    return
                }
                switch value {
                case .second(true, let dragValue):
                    if let dragValue {
                        onFinishLongPressMerge(dragValue.translation.width, longPressTargetStartFrame(for: dragValue))
                    } else {
                        onCancelLongPressMerge()
                    }
                default:
                    onCancelLongPressMerge()
                }
            }
    }

    private func beginLongPressMergeIfNeeded(touchLocationX: CGFloat? = nil) {
        guard !isLongPressMergeActive else { return }
        isLongPressMergeActive = true
        if let touchLocationX {
            longPressTouchOffsetX = touchLocationX - contentStartX
        }
        resetLongPressMergeUpdateTracking()
        onBeginLongPressMerge()
    }

    private func primeTouchSelectionIfNeeded() {
        guard TimelineSubtitleSegmentTouchSelectionPolicy.shouldPrimeSelection(
            isGap: block.segment.isGap,
            isTextEditing: isTextEditing,
            isSelected: isSelected,
            didPrimeCurrentTouch: didPrimeTouchSelection
        ) else { return }
        didPrimeTouchSelection = true
        onTouchSelectSegment(block.segment.id)
    }

    private func longPressTargetStartFrame(for value: DragGesture.Value) -> Int {
        let touchOffset = longPressTouchOffsetX ?? (value.startLocation.x - contentStartX)
        return SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: touchOffset,
            durationFrames: blockDurationFrames,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    private func shouldDispatchLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) -> Bool {
        let direction = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
        return targetFrame != lastLongPressUpdateFrame || direction != lastLongPressUpdateDirection
    }

    private func recordLongPressMergeUpdate(
        translationX: CGFloat,
        targetFrame: Int?
    ) {
        lastLongPressUpdateFrame = targetFrame
        lastLongPressUpdateDirection = SubtitleSegmentLongPressMergeGesturePolicy.direction(for: translationX)
    }

    private func resetLongPressMergeUpdateTracking() {
        lastLongPressUpdateFrame = nil
        lastLongPressUpdateDirection = nil
        longPressTouchOffsetX = nil
    }

    private func targetStartFrame(for value: DragGesture.Value) -> Int {
        SubtitleSegmentDragPreviewPolicy.targetStartFrame(
            contentLocationX: value.location.x,
            touchOffsetX: bodyDragTouchOffsetX ?? (value.startLocation.x - contentStartX),
            durationFrames: blockDurationFrames,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    private func updateBodyMoveVisualOffset(targetStartFrame: Int) {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = SubtitleSegmentDragPreviewPolicy.visualOffsetX(
                originalStartFrame: block.startFrame,
                targetStartFrame: targetStartFrame,
                totalFrames: totalFrames,
                contentWidth: contentWidth
            )
        }
    }

    private func resetBodyMoveVisualOffset() {
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            bodyMoveVisualOffsetX = 0
        }
    }

}

private enum SegmentBodyDragMode {
    case move
}

private struct SilencePlayheadInlineArrowView: View {
    let draft: SilencePlayheadAddDraftState
    let xPosition: CGFloat
    let restingY: CGFloat
    let contentWidth: CGFloat
    let onCancel: () -> Void
    let onAdd: (SilencePlayheadAddDirection) -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.001)
                .contentShape(Rectangle())
                .onTapGesture(perform: onCancel)
                .accessibilityHidden(true)

            inlineArrow(direction: .previous)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .previous,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )

            inlineArrow(direction: .next)
                .position(
                    x: SilencePlayheadInlineArrowPresentation.centerX(
                        playheadX: xPosition,
                        direction: .next,
                        contentWidth: contentWidth
                    ),
                    y: restingY
                )
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(AppUIStrings.silencePlayheadAddTitle)
        .accessibilityIdentifier("popup.silence_playhead_add")
    }

    private func inlineArrow(direction: SilencePlayheadAddDirection) -> some View {
        let isEnabled = draft.subtitleSegment(direction: direction) != nil
        let edge: SubtitleBoundaryEdge = direction == .previous ? .start : .end
        let label = direction == .previous
            ? AppUIStrings.silencePlayheadPreviousTitle
            : AppUIStrings.silencePlayheadNextTitle
        let identifier = direction == .previous
            ? "button.silence_playhead_add.previous"
            : "button.silence_playhead_add.next"

        return Button {
            onAdd(direction)
        } label: {
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(Color(red: 1.0, green: 0.04, blue: 0.66).opacity(isEnabled ? 0.98 : 0.24))
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(Color.black.opacity(0.94), lineWidth: 1.2)
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.arrowWidth,
                    height: SilencePlayheadInlineArrowPresentation.arrowHeight
                )
                .frame(
                    width: SilencePlayheadInlineArrowPresentation.touchTargetSize,
                    height: SilencePlayheadInlineArrowPresentation.touchTargetSize
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

private struct DiamondGuideLineView: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0.5, y: 0))
            path.addLine(to: CGPoint(x: 0.5, y: 1_000))
        }
        .trim(from: 0, to: 1)
        .stroke(
            Color.white.opacity(0.34),
            style: StrokeStyle(lineWidth: 0.7, lineCap: .round, dash: [2, 4])
        )
        .frame(width: 1)
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SubtitleBoundaryArrowView: View {
    let edge: SubtitleBoundaryEdge

    var body: some View {
        SubtitleBoundaryArrowShape(edge: edge)
            .fill(Color.white.opacity(0.56))
            .overlay(
                SubtitleBoundaryArrowShape(edge: edge)
                    .stroke(Color.black.opacity(0.92), lineWidth: 1)
            )
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct SubtitleBoundaryArrowHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isMergePreviewActive: Bool
    let isErrorSegment: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    let totalFrames: Int
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
    let onBeginDrag: () -> Void
    let onSelectSegment: () -> Void
    let onDragChanged: (Int) -> Void
    let onDragEnded: (Int) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false
    @State private var didSelectByTouch = false

    var body: some View {
        ZStack {
            Rectangle().fill(Color.clear)
            SubtitleBoundaryArrowShape(edge: edge)
                .fill(Color(arrowVisualState.fill))
                .overlay(
                    SubtitleBoundaryArrowShape(edge: edge)
                        .stroke(Color.black.opacity(0.94), lineWidth: isInteractionActive ? 1.4 : 1)
                )
                .frame(
                    width: BoundaryHandleInteractionTuning.arrowVisibleWidth,
                    height: BoundaryHandleInteractionTuning.arrowVisibleHeight
                )
                .offset(y: visualOffsetY)
        }
        .frame(
            width: BoundaryHandleInteractionTuning.touchTargetSize,
            height: touchTargetHeight
        )
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovered = hovering
        }
        .highPriorityGesture(dragGesture)
        .simultaneousGesture(
            TapGesture().onEnded {
                guard !isInteractionActive else { return }
                onSelectSegment()
            }
        )
        .accessibilityLabel(edge == .start ? "Start segment arrow handle" : "End segment arrow handle")
        .accessibilityValue(arrowVisualState.accessibilityValue)
        .accessibilityIdentifier(edge == .start ? "handle.subtitle_arrow.start" : "handle.subtitle_arrow.end")
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    private var arrowVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .arrow,
            isSelected: isHovered || isTouchActive || isReleaseGraceActive,
            isMergePreviewActive: isMergePreviewActive,
            isErrorSegment: isErrorSegment
        )
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: BoundaryHandleInteractionTuning.dragMinimumDistance,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .onChanged { value in
                if !didSelectByTouch {
                    didSelectByTouch = true
                    onSelectSegment()
                }
                if dragTouchOffsetX == nil {
                    dragTouchOffsetX = value.startLocation.x - originX
                    beginTouchFeedback()
                    onBeginDrag()
                }
                onDragChanged(targetFrame(locationX: value.location.x))
            }
            .onEnded { value in
                onDragEnded(targetFrame(locationX: value.location.x))
                dragTouchOffsetX = nil
                endTouchFeedbackWithGrace()
                didSelectByTouch = false
            }
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

private struct SubtitleBoundaryArrowShape: Shape {
    let edge: SubtitleBoundaryEdge

    func path(in rect: CGRect) -> Path {
        let centerY = rect.midY
        let headX = edge == .start ? rect.minX : rect.maxX
        let neckX = edge == .start
            ? rect.minX + rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
            : rect.maxX - rect.width * SubtitleBoundaryArrowMetrics.headToNeckWidthRatio
        let tailX = edge == .start ? rect.maxX : rect.minX
        let pointTopY = rect.minY
        let pointBottomY = rect.maxY
        let shaftTopY = centerY - rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio
        let shaftBottomY = centerY + rect.height * SubtitleBoundaryArrowMetrics.shaftHalfHeightRatio

        var path = Path()
        path.move(to: CGPoint(x: headX, y: centerY))
        path.addLine(to: CGPoint(x: neckX, y: pointTopY))
        path.addLine(to: CGPoint(x: neckX, y: shaftTopY))
        path.addLine(to: CGPoint(x: tailX, y: shaftTopY))
        path.addLine(to: CGPoint(x: tailX, y: shaftBottomY))
        path.addLine(to: CGPoint(x: neckX, y: shaftBottomY))
        path.addLine(to: CGPoint(x: neckX, y: pointBottomY))
        path.closeSubpath()
        return path
    }
}

private struct DiamondHandleView: View {
    let segmentID: UUID
    let edge: SubtitleBoundaryEdge
    let isSelectedSegment: Bool
    let isMergePreviewActive: Bool
    let originX: CGFloat
    let contentWidth: CGFloat
    let totalFrames: Int
    let onBeginDrag: () -> Void
    let onDragChanged: (Int) -> Void
    let onDragEnded: (Int) -> Void
    @State private var dragTouchOffsetX: CGFloat?
    @State private var isTouchActive = false
    @State private var isReleaseGraceActive = false
    @State private var releaseGraceToken = UUID()
    @State private var isHovered = false

    var body: some View {
        DesktopLikeDiamondView(visualState: diamondVisualState)
            .frame(width: 18, height: 18)
            .scaleEffect(CGFloat(diamondVisualState.scale))
            .shadow(
                color: Color(diamondVisualState.fill).opacity(diamondShadowOpacity),
                radius: diamondShadowRadius
            )
            .frame(
                width: BoundaryHandleInteractionTuning.touchTargetSize,
                height: BoundaryHandleInteractionTuning.touchTargetSize
            )
            .contentShape(Rectangle())
            .onHover { hovering in
                isHovered = hovering
            }
            .highPriorityGesture(dragGesture)
            .accessibilityLabel(edge == .start ? "Start diamond handle" : "End diamond handle")
            .accessibilityValue(diamondVisualState.accessibilityValue)
            .accessibilityIdentifier(edge == .start ? "handle.diamond.start" : "handle.diamond.end")
    }

    private var isInteractionActive: Bool {
        isHovered || isTouchActive || isReleaseGraceActive || isMergePreviewActive
    }

    private var diamondVisualState: SubtitleBoundaryHandleVisualState {
        SubtitleBoundaryHandleVisualState.resolve(
            kind: .diamond,
            isSelected: isSelectedSegment,
            isMergePreviewActive: isMergePreviewActive
        )
    }

    private var diamondShadowOpacity: Double {
        if isMergePreviewActive {
            return 0.76
        }
        return isInteractionActive || isSelectedSegment ? 0.28 : 0
    }

    private var diamondShadowRadius: CGFloat {
        if isMergePreviewActive {
            return 8
        }
        return isInteractionActive || isSelectedSegment ? 3 : 0
    }

    private var dragGesture: some Gesture {
        DragGesture(
            minimumDistance: BoundaryHandleInteractionTuning.dragMinimumDistance,
            coordinateSpace: .named(TimelineBoundaryDragCoordinateSpace.name)
        )
            .onChanged { value in
                if dragTouchOffsetX == nil {
                    dragTouchOffsetX = value.startLocation.x - originX
                    beginTouchFeedback()
                    onBeginDrag()
                }
                onDragChanged(targetFrame(locationX: value.location.x))
            }
            .onEnded { value in
                onDragEnded(targetFrame(locationX: value.location.x))
                dragTouchOffsetX = nil
                endTouchFeedbackWithGrace()
            }
    }

    private func beginTouchFeedback() {
        releaseGraceToken = UUID()
        isReleaseGraceActive = false
        isTouchActive = true
    }

    private func endTouchFeedbackWithGrace() {
        isTouchActive = false
        isReleaseGraceActive = true
        let token = UUID()
        releaseGraceToken = token
        DispatchQueue.main.asyncAfter(deadline: .now() + BoundaryHandleInteractionTuning.releaseGraceDuration) {
            guard releaseGraceToken == token else { return }
            isReleaseGraceActive = false
        }
    }

    private func targetFrame(locationX: CGFloat) -> Int {
        let offset = dragTouchOffsetX ?? 0
        let targetX = max(0, min(contentWidth, locationX - offset))
        let frame = Int((targetX / max(contentWidth, 1) * CGFloat(max(totalFrames, 1))).rounded())
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }
}

private enum BoundaryHandleInteractionTuning {
    static let maxVisibleDurationForArrows: TimeInterval = 60
    static let touchTargetSize: CGFloat = 52
    static let diamondWidgetCenterY: CGFloat = touchTargetSize / 2
    static let arrowVisibleWidth: CGFloat = SubtitleBoundaryArrowMetrics.visibleWidth
    static let arrowVisibleHeight: CGFloat = SubtitleBoundaryArrowMetrics.visibleHeight
    static let arrowInteriorInset: CGFloat = 6
    static let arrowStackOffset: CGFloat = 12
    static let arrowStackShiftX: CGFloat = 8
    static let dragMinimumDistance: CGFloat = 3
    static let releaseGraceDuration: TimeInterval = 0.18
    // CORE UX FEATURE: non-zero pause for visible magnetic attach behavior.
    // Must stay > 0 so users can perceive the stop before merge growth.
    // 삭제 금지: user requested the stop effect at 2x the previous strength.
    static let mergeProposalPauseDuration: TimeInterval = 0.60
    // CORE UX FEATURE: 1-2 frame snap gaps must still trigger the magnetic
    // stop before resize or merge growth begins.
    // 삭제 금지: short-gap subtitle attachment depends on this staying at least
    // four frames so dense captions still get the visible stop behavior.
    static let mergeProposalPauseSnapDistance: Int = 4
}

struct SubtitleBoundaryArrowLayout: Equatable, Sendable {
    let inset: CGFloat
    let stackOffset: CGFloat
    let stackShift: CGFloat
}

struct SubtitleBoundaryArrowTouchLayout: Equatable, Sendable {
    let touchTargetCenterY: CGFloat
    let touchTargetHeight: CGFloat
    let visualOffsetY: CGFloat
}

struct SegmentTimelineBlockChromeLayout: Equatable {
    let width: CGFloat
    let visualX: CGFloat
    let visualWidth: CGFloat
    let arrowInset: CGFloat
    let arrowStackOffset: CGFloat
    let arrowStackShift: CGFloat
}

enum SegmentTimelineBlockChromeLayoutPolicy {
    static func resolve(
        startX: CGFloat,
        endX: CGFloat,
        arrowWidth: CGFloat,
        diamondSize: CGFloat
    ) -> SegmentTimelineBlockChromeLayout {
        let width = max(2, endX - startX)
        let horizontalInset = segmentVisualInset(width: width, diamondSize: diamondSize)
        let arrowLayout = SubtitleBoundaryArrowLayoutPolicy.resolve(
            width: width,
            arrowWidth: arrowWidth
        )
        return SegmentTimelineBlockChromeLayout(
            width: width,
            visualX: startX + horizontalInset,
            visualWidth: max(2, width - horizontalInset * 2),
            arrowInset: arrowLayout.inset,
            arrowStackOffset: arrowLayout.stackOffset,
            arrowStackShift: arrowLayout.stackShift
        )
    }

    private static func segmentVisualInset(width: CGFloat, diamondSize: CGFloat) -> CGFloat {
        0
    }
}

enum SubtitleBoundaryArrowLayoutPolicy {
    static func resolve(width: CGFloat, arrowWidth: CGFloat) -> SubtitleBoundaryArrowLayout {
        let inset = min(
            BoundaryHandleInteractionTuning.arrowInteriorInset,
            max(0, width / 2 - arrowWidth / 2)
        )
        let stacks = width < (arrowWidth * 1.9) + BoundaryHandleInteractionTuning.arrowStackShiftX * 2
        return SubtitleBoundaryArrowLayout(
            inset: inset,
            stackOffset: stacks ? BoundaryHandleInteractionTuning.arrowStackOffset : 0,
            stackShift: stacks ? BoundaryHandleInteractionTuning.arrowStackShiftX : 0
        )
    }
}

enum SubtitleBoundaryArrowTouchLayoutPolicy {
    static func resolve(
        segmentCenterY: CGFloat,
        segmentBlockHeight: CGFloat,
        visualCenterY: CGFloat,
        isStacked: Bool
    ) -> SubtitleBoundaryArrowTouchLayout {
        guard isStacked else {
            return SubtitleBoundaryArrowTouchLayout(
                touchTargetCenterY: visualCenterY,
                touchTargetHeight: BoundaryHandleInteractionTuning.touchTargetSize,
                visualOffsetY: 0
            )
        }

        let halfHeight = max(
            SubtitleBoundaryArrowMetrics.visibleHeight,
            segmentBlockHeight / 2
        )
        let touchTargetCenterY = visualCenterY < segmentCenterY
            ? segmentCenterY - segmentBlockHeight / 4
            : segmentCenterY + segmentBlockHeight / 4
        return SubtitleBoundaryArrowTouchLayout(
            touchTargetCenterY: touchTargetCenterY,
            touchTargetHeight: halfHeight,
            visualOffsetY: visualCenterY - touchTargetCenterY
        )
    }
}

private struct DesktopLikeDiamondView: View {
    let visualState: SubtitleBoundaryHandleVisualState

    var body: some View {
        ZStack {
            DiamondShape()
                .fill(Color(visualState.fill).opacity(visualState.fill == .fluorescentRed ? 0.7 : 1.0))
                .overlay(
                    DiamondShape()
                        .stroke(Color.black.opacity(0.94), lineWidth: visualState.isHighlighted ? 1.8 : 1.2)
                )
            Rectangle()
                .fill(Color.black.opacity(0.82))
                .frame(width: 8, height: 1)
        }
    }
}

private extension Color {
    init(_ rgb: SubtitleBoundaryHandleRGB) {
        self.init(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

private struct DiamondShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

struct SegmentToolButtonStyle: ButtonStyle {
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            .foregroundStyle(accentColor.opacity(editorInterfaceSettings.whiteModeEnabled ? 0.88 : 0.96))
            .frame(width: 28, height: 28)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(
                        isPressed
                            ? Color.white
                            : editorInterfaceSettings.palette.subtleControlStroke,
                        lineWidth: isPressed ? 1.5 : 1
                    )
            )
            .shadow(color: isPressed ? Color.white.opacity(0.8) : Color.clear, radius: isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

private struct SegmentToolButton: View {
    let systemName: String
    let accessibilityID: String
    let accessibilityLabel: String
    let iconAccentColor: Color?
    let action: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        systemName: String,
        accessibilityID: String,
        accessibilityLabel: String,
        iconAccentColor: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.systemName = systemName
        self.accessibilityID = accessibilityID
        self.accessibilityLabel = accessibilityLabel
        self.iconAccentColor = iconAccentColor
        self.action = action
    }

    private var defaultAccentColor: Color {
        editorInterfaceSettings.whiteModeEnabled
            ? editorInterfaceSettings.palette.accentPrimary
            : Color(red: 0.0, green: 200.0 / 255.0, blue: 1.0)
    }

    private var resolvedAccentColor: Color {
        iconAccentColor ?? defaultAccentColor
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .medium))
        }
        .buttonStyle(SegmentToolButtonStyle(
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: resolvedAccentColor
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityID)
    }
}

private struct TrackpadSpecialTouchAreaView: View {
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let isSelectedSubtitleLoopPlaybackActive: Bool
    let isBetaMode: Bool
    let mode: TrackpadSpecialTouchMode
    let showsRecordPremiumBadge: Bool
    let isEnabled: Bool
    let onTogglePlayback: () -> Void
    let onToggleSelectedSubtitleLoopPlayback: () -> Void
    let onScriptPrevious: () -> Void
    let onScriptNext: () -> Void
    let onScriptRestart: () -> Void
    let onScriptRecordToggle: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var accentColor: Color {
        Color.playheadAccent(
            for: .moving,
            whiteModeEnabled: editorInterfaceSettings.whiteModeEnabled
        )
    }

    var body: some View {
        ZStack {
            Rectangle()
                .fill(editorInterfaceSettings.palette.touchWidgetBase)

            switch mode {
            case .playback:
                specialGrid(isRecording: false)

            case let .script(isRecording):
                specialGrid(isRecording: isRecording)
            }
        }
        .overlay(
            Rectangle()
                .stroke(
                    editorInterfaceSettings.palette.divider.opacity(TimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity),
                    lineWidth: 1
                )
        )
        .overlay {
            EmptyView()
        }
    }

    @ViewBuilder
    private func specialGrid(isRecording: Bool) -> some View {
        let rows = scriptKeyRows(isRecording: isRecording)
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(row) { descriptor in
                        scriptButton(descriptor: descriptor, enabled: isEnabled)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scriptKeyRows(isRecording: Bool) -> [[TrackpadScriptKeyDescriptor]] {
        if isBetaMode {
            return [
                [
                    TrackpadScriptKeyDescriptor(
                        id: "previous",
                        systemName: "arrow.left",
                        accessibilityID: "button.trackpad.special.previous",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle,
                        action: .previous
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "next",
                        systemName: "arrow.right",
                        accessibilityID: "button.trackpad.special.next",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptNextTitle,
                        action: .next
                    )
                ],
                [
                    TrackpadScriptKeyDescriptor(
                        id: "playback",
                        systemName: isPlaying ? "pause.fill" : "play.fill",
                        accessibilityID: "button.trackpad.special.playback",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialPlaybackTitle,
                        action: .playback
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "repeat",
                        systemName: isSelectedSubtitleLoopPlaybackActive ? "repeat.circle.fill" : "repeat",
                        accessibilityID: "button.trackpad.special.repeat",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialRepeatTitle,
                        action: .repeatPlayback
                    )
                ],
                [
                    TrackpadScriptKeyDescriptor(
                        id: "record",
                        systemName: isRecording ? "stop.circle.fill" : "record.circle",
                        accessibilityID: "button.trackpad.special.record",
                        accessibilityLabel: isRecording
                            ? AppUIStrings.timelineTrackpadSpecialScriptStopTitle
                            : AppUIStrings.timelineTrackpadSpecialScriptRecordTitle,
                        action: .recordToggle
                    ),
                    TrackpadScriptKeyDescriptor(
                        id: "restart",
                        systemName: "arrow.counterclockwise",
                        accessibilityID: "button.trackpad.special.restart",
                        accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptRestartTitle,
                        action: .restart
                    )
                ]
            ]
        }

        return [
            [
                TrackpadScriptKeyDescriptor(
                    id: "previous",
                    systemName: "arrow.left",
                    accessibilityID: "button.trackpad.special.previous",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptPreviousTitle,
                    action: .previous
                ),
                TrackpadScriptKeyDescriptor(
                    id: "next",
                    systemName: "arrow.right",
                    accessibilityID: "button.trackpad.special.next",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialScriptNextTitle,
                    action: .next
                )
            ],
            [
                TrackpadScriptKeyDescriptor(
                    id: "playback",
                    systemName: isPlaying ? "pause.fill" : "play.fill",
                    accessibilityID: "button.trackpad.special.playback",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialPlaybackTitle,
                    action: .playback
                ),
                TrackpadScriptKeyDescriptor(
                    id: "repeat",
                    systemName: isSelectedSubtitleLoopPlaybackActive ? "repeat.circle.fill" : "repeat",
                    accessibilityID: "button.trackpad.special.repeat",
                    accessibilityLabel: AppUIStrings.timelineTrackpadSpecialRepeatTitle,
                    action: .repeatPlayback
                )
            ]
        ]
    }

struct SpecialTouchAreaButtonStyle: ButtonStyle {
    let enabled: Bool
    let editorInterfaceSettings: EditorInterfaceSettings
    let accentColor: Color

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        let iconColor: Color = {
            if !enabled {
                return editorInterfaceSettings.palette.mutedText.opacity(0.42)
            }
            if isPressed {
                return accentColor
            } else {
                return Color.white
            }
        }()

        configuration.label
            .foregroundStyle(iconColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(editorInterfaceSettings.palette.touchWidgetBase)
            .overlay(
                Rectangle()
                    .stroke(
                        isPressed
                            ? accentColor
                            : editorInterfaceSettings.palette.divider.opacity(0.32),
                        lineWidth: isPressed ? 1.5 : 0.5
                    )
            )
            .shadow(color: isPressed ? accentColor.opacity(0.6) : Color.clear, radius: isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

    private func scriptButton(
        descriptor: TrackpadScriptKeyDescriptor,
        enabled: Bool
    ) -> some View {
        Button {
            handleScriptAction(descriptor.action)
        } label: {
            Image(systemName: descriptor.systemName)
                .font(.system(size: 12, weight: .semibold))
                .overlay(alignment: .topLeading) {
                    if descriptor.id == "record", showsRecordPremiumBadge {
                        PremiumCrownBadgeView(compact: true)
                            .offset(x: -6, y: -6)
                    }
                }
        }
        .buttonStyle(SpecialTouchAreaButtonStyle(
            enabled: enabled,
            editorInterfaceSettings: editorInterfaceSettings,
            accentColor: accentColor
        ))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .disabled(!enabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(descriptor.accessibilityLabel)
        .accessibilityIdentifier(descriptor.accessibilityID)
    }

    private func handleScriptAction(_ action: TrackpadScriptAction) {
        switch action {
        case .previous:
            onScriptPrevious()
        case .next:
            onScriptNext()
        case .playback:
            onTogglePlayback()
        case .repeatPlayback:
            onToggleSelectedSubtitleLoopPlayback()
        case .restart:
            onScriptRestart()
        case .recordToggle:
            onScriptRecordToggle()
        }
    }
}

private enum TrackpadScriptAction: Equatable {
    case previous
    case next
    case playback
    case repeatPlayback
    case restart
    case recordToggle
}

private struct TrackpadScriptKeyDescriptor: Identifiable, Equatable {
    let id: String
    let systemName: String
    let accessibilityID: String
    let accessibilityLabel: String
    let action: TrackpadScriptAction
}

enum TrackpadSpecialTouchMode: Equatable {
    case playback
    case script(isRecording: Bool)
}

struct TimelineTrackpadVoiceSurfacePolicy {
    static func isSpecialAreaPopupVisible(
        voiceScriptIsActive: Bool,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool
    ) -> Bool {
        voiceScriptIsActive || hasVoiceSpeechSession || isVoiceInputPanelVisible
    }

    static func specialAreaRemainsEnabled(
        isTouchWidgetPopupPresented: Bool,
        isSpecialAreaPopupVisible: Bool
    ) -> Bool {
        !isTouchWidgetPopupPresented || isSpecialAreaPopupVisible
    }

    static func isVoiceSessionRecording(
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceScriptRecordingSegment: Bool
    ) -> Bool {
        if let speechSessionPhase {
            switch speechSessionPhase {
            case .requestingPermissions, .listening, .finalizing:
                return true
            case .ready, .review, .failed:
                return false
            }
        }
        return hasVoiceScriptRecordingSegment
    }

    static func showsSpeechPanel(hasVoiceSpeechSession: Bool) -> Bool {
        hasVoiceSpeechSession
    }
}

struct TimelineTrackpadVoiceSurfaceState: Equatable {
    let isSpecialAreaPopupVisible: Bool
    let specialAreaRemainsEnabled: Bool
    let isVoiceSessionRecording: Bool
    let showsSpeechPanel: Bool
    let specialMode: TrackpadSpecialTouchMode

    static func resolve(
        voiceScriptIsActive: Bool,
        hasVoiceScriptRecordingSegment: Bool,
        speechSessionPhase: VoiceSegmentSpeechInputPhase?,
        hasVoiceSpeechSession: Bool,
        isVoiceInputPanelVisible: Bool,
        isTouchWidgetPopupPresented: Bool
    ) -> Self {
        let isSpecialAreaPopupVisible = TimelineTrackpadVoiceSurfacePolicy.isSpecialAreaPopupVisible(
            voiceScriptIsActive: voiceScriptIsActive,
            hasVoiceSpeechSession: hasVoiceSpeechSession,
            isVoiceInputPanelVisible: isVoiceInputPanelVisible
        )
        let specialAreaRemainsEnabled = TimelineTrackpadVoiceSurfacePolicy.specialAreaRemainsEnabled(
            isTouchWidgetPopupPresented: isTouchWidgetPopupPresented,
            isSpecialAreaPopupVisible: isSpecialAreaPopupVisible
        )
        let isVoiceSessionRecording = TimelineTrackpadVoiceSurfacePolicy.isVoiceSessionRecording(
            speechSessionPhase: speechSessionPhase,
            hasVoiceScriptRecordingSegment: hasVoiceScriptRecordingSegment
        )
        let showsSpeechPanel = TimelineTrackpadVoiceSurfacePolicy.showsSpeechPanel(
            hasVoiceSpeechSession: hasVoiceSpeechSession
        )
        let specialMode = TimelineTrackpadControlColumnPolicy.specialMode(
            isVoiceScriptStyleMode: isSpecialAreaPopupVisible,
            isVoiceSessionRecording: isVoiceSessionRecording
        )
        return Self(
            isSpecialAreaPopupVisible: isSpecialAreaPopupVisible,
            specialAreaRemainsEnabled: specialAreaRemainsEnabled,
            isVoiceSessionRecording: isVoiceSessionRecording,
            showsSpeechPanel: showsSpeechPanel,
            specialMode: specialMode
        )
    }
}

enum TouchWidgetDraftDismissTarget: Equatable {
    case silenceDraft
    case subtitleSplitDraft
    case none
}

struct TouchWidgetDraftDismissPolicy {
    static func showsSilenceDraftDismissOverlay(hasSilencePlayheadAddDraft: Bool) -> Bool {
        hasSilencePlayheadAddDraft
    }

    static func dismissTarget(
        hasSilencePlayheadAddDraft: Bool,
        hasSubtitleSplitDraft: Bool
    ) -> TouchWidgetDraftDismissTarget {
        if hasSilencePlayheadAddDraft {
            return .silenceDraft
        }
        if hasSubtitleSplitDraft {
            return .subtitleSplitDraft
        }
        return .none
    }
}

struct TimelineTrackpadControlColumnPolicy {
    static func speechPanelWidth(
        specialAreaWidth: CGFloat,
        mainTrackpadWidth: CGFloat
    ) -> CGFloat {
        min(
            max(specialAreaWidth, 170),
            max(120, mainTrackpadWidth - 10)
        )
    }

    static func specialMode(
        isVoiceScriptStyleMode: Bool,
        isVoiceSessionRecording: Bool
    ) -> TrackpadSpecialTouchMode {
        isVoiceScriptStyleMode
            ? .script(isRecording: isVoiceSessionRecording)
            : .playback
    }

    static func showsControlColumnOnLeft(
        toolColumnSide: EditorInterfaceSettings.TrackpadToolColumnSide
    ) -> Bool {
        toolColumnSide == .left
    }
}

private struct DetailedWaveformView: View {
    private static let topInset: CGFloat = 0
    private static let bottomInset: CGFloat = 10

    let cache: WaveformLowResolutionCache
    let speechRanges: [WaveformSpeechRange]
    let visibleRange: ClosedRange<TimeInterval>
    let waveformDuration: TimeInterval
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        Canvas(rendersAsynchronously: true) { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let drawingRect = CGRect(
                x: rect.minX,
                y: rect.minY + Self.topInset,
                width: rect.width,
                height: max(1, rect.height - Self.topInset - Self.bottomInset)
            )
            drawBaseline(in: drawingRect, context: context)
            guard let layout = WaveformVisibleRegionLayout.resolve(
                visibleRange: visibleRange,
                waveformDuration: waveformDuration
            ) else {
                return
            }
            let waveformRect = CGRect(
                x: drawingRect.minX + drawingRect.width * layout.leadingFraction,
                y: drawingRect.minY,
                width: max(1, drawingRect.width * layout.widthFraction),
                height: drawingRect.height
            )
            drawSpeechOverlayBands(
                speechRanges,
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                in: waveformRect,
                context: context
            )
            let columns = cache.columns(
                width: max(1, Int((waveformRect.width * CGFloat(editorInterfaceSettings.waveformColumnWidthMultiplier)).rounded(.up))),
                visibleStart: layout.sampleStart,
                visibleEnd: layout.sampleEnd,
                maxHeight: 14,
                speechRanges: speechRanges
            )
            drawWaveformColumns(columns, in: waveformRect, context: context)
        }
        .overlay {
            Rectangle()
                .fill(Color.clear)
        }
    }

    private func drawBaseline(in rect: CGRect, context: GraphicsContext) {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        context.stroke(path, with: .color(editorInterfaceSettings.palette.divider.opacity(0.64)), lineWidth: 1)
    }

    private func drawSpeechOverlayBands(
        _ speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval,
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard rect.width > 0, rect.height > 0 else {
            return
        }

        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: speechRanges,
            visibleStart: visibleStart,
            visibleEnd: visibleEnd
        )
        guard !slices.isEmpty else {
            return
        }

        let overlayColor = Color.red.opacity(0.32)
        let overlayStrokeColor = Color.red.opacity(0.72)
        for slice in slices {
            let x = rect.minX + rect.width * CGFloat(slice.leadingFraction)
            let width = max(1, ceil(rect.width * CGFloat(slice.widthFraction)))
            let overlayRect = CGRect(
                x: floor(x),
                y: rect.minY,
                width: width,
                height: rect.height
            )
            let visibleOverlayRect = overlayRect.insetBy(dx: 0, dy: 1)
            context.fill(Path(visibleOverlayRect), with: .color(overlayColor))
            context.stroke(Path(visibleOverlayRect), with: .color(overlayStrokeColor), lineWidth: 0.8)
        }
    }

    private func drawWaveformColumns(
        _ columns: [WaveformCacheColumn],
        in rect: CGRect,
        context: GraphicsContext
    ) {
        guard !columns.isEmpty, rect.height > 0 else {
            return
        }

        let midY = rect.midY
        let columnWidth = max(1, rect.width / CGFloat(max(1, columns.count)))

        for (index, column) in columns.enumerated() {
            let peak = CGFloat(editorInterfaceSettings.adjustedWaveformPeak(Double(column.peak)))
            let amplitude = editorInterfaceSettings.waveformAmplitude(forPeak: Double(column.peak), availableHeight: rect.height)
            guard amplitude > 0 else { continue }
            let x = rect.minX + CGFloat(index) * columnWidth
            let columnRect = CGRect(
                x: floor(x),
                y: midY - amplitude,
                width: max(1, ceil(columnWidth)),
                height: max(1, amplitude * 2)
            )
            let color: Color
            if peak >= 0.82 {
                color = editorInterfaceSettings.whiteModeEnabled
                    ? editorInterfaceSettings.palette.accentWarning.opacity(0.86)
                    : Color.white.opacity(0.88)
            } else {
                color = editorInterfaceSettings.palette.accentPrimary.opacity(
                    editorInterfaceSettings.whiteModeEnabled
                        ? (0.42 + 0.26 * Double(peak))
                        : (0.38 + 0.48 * Double(peak))
                )
            }
            context.fill(Path(columnRect), with: .color(color))
        }
    }
}

struct WaveformSpeechOverlaySlice: Equatable {
    let leadingFraction: Double
    let widthFraction: Double
}

enum WaveformSpeechOverlayLayout {
    static func slices(
        speechRanges: [WaveformSpeechRange],
        visibleStart: TimeInterval,
        visibleEnd: TimeInterval
    ) -> [WaveformSpeechOverlaySlice] {
        let clampedStart = min(visibleStart, visibleEnd)
        let clampedEnd = max(visibleStart, visibleEnd)
        let visibleDuration = clampedEnd - clampedStart
        guard visibleDuration > 0 else {
            return []
        }

        return speechRanges.compactMap { range in
            let start = max(clampedStart, range.start)
            let end = min(clampedEnd, range.end)
            guard end > start else {
                return nil
            }

            return WaveformSpeechOverlaySlice(
                leadingFraction: (start - clampedStart) / visibleDuration,
                widthFraction: (end - start) / visibleDuration
            )
        }
    }
}

// 삭제 금지: 더블클릭과 싱글클릭 간섭 방지를 위해 UIKit recognizer 사용
private struct TimelineSegmentTapRecognizerOverlay: UIViewRepresentable {
    var onSingleTap: (CGFloat) -> Void
    var onDoubleTap: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onSingleTap: onSingleTap, onDoubleTap: onDoubleTap)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isAccessibilityElement = false

        let singleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2

        // 삭제 금지: 딜레이 없는 즉시 자막 선택을 위해 require(toFail:)을 사용하지 않음
        view.addGestureRecognizer(singleTap)
        view.addGestureRecognizer(doubleTap)
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onSingleTap = onSingleTap
        context.coordinator.onDoubleTap = onDoubleTap
    }

    final class Coordinator: NSObject {
        var onSingleTap: (CGFloat) -> Void
        var onDoubleTap: () -> Void
        private var doubleTapFilter = DoubleTapLocationFilter()

        init(onSingleTap: @escaping (CGFloat) -> Void, onDoubleTap: @escaping () -> Void) {
            self.onSingleTap = onSingleTap
            self.onDoubleTap = onDoubleTap
        }

        @objc func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            doubleTapFilter.recordSingleTap(at: location, timestamp: CACurrentMediaTime())
            onSingleTap(location.x)
        }

        @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
            let location = recognizer.location(in: recognizer.view)
            guard doubleTapFilter.shouldAcceptDoubleTap(
                at: location,
                timestamp: CACurrentMediaTime()
            ) else {
                return
            }
            // 삭제 금지: 같은 위치를 다시 더블클릭했을 때만 편집모드 진입.
            // 위치가 크게 달라진 두 번째 탭은 선택 유지로만 처리한다.
            onDoubleTap()
        }
    }
}
