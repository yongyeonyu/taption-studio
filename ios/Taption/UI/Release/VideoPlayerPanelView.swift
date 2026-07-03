import SwiftUI
import AVFoundation
import Combine
import MediaPlayer
import UIKit
import os

fileprivate let videoPlayerPanelLogger = Logger(subsystem: "com.taption.app", category: "VideoPlayerPanel")

struct VideoPlayerPanelView: View {
    let player: AVPlayer?
    let videoState: VideoPresentationState
    let isVideoLoaded: Bool
    let isPlaying: Bool
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let activeSubtitleText: String
    let subtitleStyleSettings: SubtitleStyleSettings
    var activeSubtitleSegment: SubtitleSegment? = nil
    var isPremiumActive: Bool = false
    let shouldInterceptEditingDismiss: Bool
    let onDismissEditingTouch: () -> Void
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void
    let onTogglePlayback: () -> Void
    let onSeekZero: () -> Void
    let onRequestFrameJump: () -> Void
    let onRequestVideoInfo: () -> Void
    let onCloseVideo: () -> Void
    @State private var transientCenterOverlaySymbolName: String?
    @State private var transientCenterOverlayVisible = false
    @State private var transientCenterOverlayScale: CGFloat = 0.82
    @State private var centerOverlaySequence = 0
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var volume: Float = 1.0
    @State private var isVolumeInteracting = false
    @State private var isKeyboardPreservingTouchActive = false
    @State private var livePlaybackPosition: (currentTime: TimeInterval, currentFrame: Int)?
    @State private var isPhoneSourceStatusVisible = true
    @State private var sourceStatusVisibilitySequence = 0
    private let volumeSliderInteractionWidth: CGFloat = 132

    var body: some View {
        BorderPanel(title: AppUIStrings.videoPanelTitle, showsTitle: false, drawsBorder: false) {
            GeometryReader { proxy in
                let compact = proxy.size.width < 520
                let isPhone = UIDevice.current.userInterfaceIdiom == .phone
                let volumeSliderTrailingPadding: CGFloat = compact ? 8 : 16
                let dismissExclusionWidth: CGFloat = volumeSliderTrailingPadding + volumeSliderInteractionWidth
                let chromeStyle = editorInterfaceSettings.palette
                let videoContentRect = SubtitleOverlayPresentationMetrics.aspectFitRect(
                    contentSize: videoState.resolution,
                    in: CGRect(origin: .zero, size: proxy.size)
                )

                ZStack {
                    VideoWidgetEditingDismissOverlay(
                        isActive: shouldInterceptEditingDismiss,
                        onDismiss: onDismissEditingTouch
                    )
                    .frame(width: max(0, proxy.size.width - dismissExclusionWidth), height: proxy.size.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .opacity(shouldInterceptEditingDismiss ? 1.0 : 0.0)
                    .allowsHitTesting(shouldInterceptEditingDismiss)
                    .zIndex(0)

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

                    VideoPlayerLocalizedSubtitleOverlay(
                        sourceName: videoState.sourceName,
                        isPlaying: isPlaying,
                        videoContentRect: videoContentRect,
                        activeSubtitleText: activeSubtitleText,
                        activeSubtitleSegment: activeSubtitleSegment,
                        subtitleStyleSettings: subtitleStyleSettings,
                        compact: compactOverlay,
                        isPremiumActive: isPremiumActive
                    )

                }
                .onChange(of: volume) { _, newValue in
                    let clamped = min(1, max(0, newValue))
                    player?.volume = clamped
                    if isVolumeInteracting {
                        SystemVolumeBridge.shared.setSystemVolume(clamped)
                    }
                    videoPlayerPanelLogger.debug("video_panel_volume_binding_changed newValue: \(clamped, privacy: .public)")
                    AutomationLogger.shared.log(
                        "video_panel_volume_binding_set_system_volume",
                        fields: [
                            "requested_volume": .double(Double(clamped)),
                            "has_player": .bool(player != nil)
                        ]
                    )
                }
                .onAppear {
                    if let player {
                        videoPlayerPanelLogger.debug("video_panel_volume_on_appear_player_volume: \(player.volume, privacy: .public)")
                        AutomationLogger.shared.log(
                            "video_panel_volume_slider_on_appear",
                            fields: [
                                "player_volume": .double(Double(player.volume))
                            ]
                        )
                        volume = player.volume
                    }
                    SystemVolumeBridge.shared.warmupIfNeeded()

                    // Start observing system volume changes
                    AudioSessionVolumeObserver.shared.onVolumeChanged = { newVolume in
                        guard !isVolumeInteracting else { return }
                        let clamped = min(1, max(0, newVolume))
                        volume = clamped
                        player?.volume = clamped
                    }
                    AudioSessionVolumeObserver.shared.startObserving()
                }
                .onDisappear {
                    AudioSessionVolumeObserver.shared.stopObserving()
                }
                .onChange(of: player) { _, newPlayer in
                    if isVolumeInteracting {
                        videoPlayerPanelLogger.debug("video_panel_player_changed_ignored_interaction")
                        return
                    }
                    if let newPlayer {
                        videoPlayerPanelLogger.debug("video_panel_player_changed player_volume: \(newPlayer.volume, privacy: .public)")
                        AutomationLogger.shared.log(
                            "video_panel_volume_slider_player_changed",
                            fields: [
                                "player_volume": .double(Double(newPlayer.volume))
                            ]
                        )
                        volume = newPlayer.volume
                    }
                }
                .overlay {
                    ZStack {
                        if isVideoLoaded && videoContentRect.width > 0 && videoContentRect.height > 0 {
                            let centerPlaybackHitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: proxy.size)
                            // Route A (SwiftUI Button): active when preservesKeyboardOnTouch == false
                            // (i.e. no text editing session is live). When route B (UIKit overlay
                            // below) takes over, allowsHitTesting(false) disables this button so
                            // handleCenterPlaybackToggle cannot fire twice from a single tap.
                            // Note: .allowsHitTesting(false) also suppresses simultaneousGesture,
                            // so keyboardPreservingTouchGesture is only active via route A in
                            // non-editing mode; in editing mode route B owns all touch events.
                            // Tap path evidence: AutomationLogger "video_center_playback_button_tapped"
                            // includes preserves_keyboard_on_touch field for real-device log verification.
                            Rectangle()
                                .fill(Color.white.opacity(0.001))
                                .frame(width: centerPlaybackHitRect.width, height: centerPlaybackHitRect.height)
                                .position(x: centerPlaybackHitRect.midX, y: centerPlaybackHitRect.midY)
                                .contentShape(Rectangle())
                                .onTapGesture(perform: handleCenterPlaybackToggle)
                            .simultaneousGesture(keyboardPreservingTouchGesture)
                            .disabled(!isVideoLoaded)
                            .allowsHitTesting(!preservesKeyboardOnTouch)
                        }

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
                    if isVideoLoaded {
                        Button(action: onCloseVideo) {
                            EditorCloseIndicatorView(palette: chromeStyle)
                        }
                        .buttonStyle(.plain)
                        .contentShape(Circle())
                        .padding(.trailing, compact ? 8 : 10)
                        .padding(.bottom, compact ? 8 : 10)
                        .zIndex(60)
                        .accessibilityLabel(AppUIStrings.closeVideoButtonTitle)
                        .accessibilityIdentifier("button.video.close")
                    }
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
                .overlay(alignment: .bottomLeading) {
                    if isVideoLoaded {
                        let positionState = playbackPositionState
                        Button(action: onRequestFrameJump) {
                            PlaybackPositionBadgeView(
                                timeText: positionState.timeText,
                                frameText: positionState.frameText,
                                compact: compact
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, compact ? 8 : 10)
                        .padding(.bottom, compact ? 8 : 10)
                    }
                }
                .overlay(alignment: .trailing) {
                    if isVideoLoaded {
                        VerticalVolumeSlider(
                            player: player,
                            volume: $volume,
                            isInteracting: $isVolumeInteracting,
                            compact: compact,
                            preservesKeyboardOnTouch: preservesKeyboardOnTouch,
                            onKeyboardPreservingTouchBegan: onKeyboardPreservingTouchBegan,
                            onKeyboardPreservingTouchEnded: onKeyboardPreservingTouchEnded
                        )
                            .padding(.trailing, volumeSliderTrailingPadding)
                    }
                }
                .overlay {
                    if isVideoLoaded && videoContentRect.width > 0 && videoContentRect.height > 0 {
                        let centerPlaybackHitRect = VideoCenterPlaybackHitAreaPolicy.centeredRect(in: proxy.size)
                        // Route B (UIKit overlay): active when preservesKeyboardOnTouch == true
                        // (text editing session live). isActive=false sets isUserInteractionEnabled=false
                        // so this overlay is completely inert in non-editing mode and route A owns the tap.
                        // This overlay has no accessibility identifier because XCTest cannot directly
                        // target UIKit views; use the AutomationLogger "video_center_playback_button_tapped"
                        // event with preserves_keyboard_on_touch=true to verify delivery on real device.
                        VideoWidgetKeyboardPreservingTouchOverlay(
                            isActive: preservesKeyboardOnTouch,
                            onTouchBegan: beginKeyboardPreservingTouchIfNeeded,
                            onTouchEnded: endKeyboardPreservingTouchIfNeeded,
                            onTap: handleCenterPlaybackToggle
                        )
                        .frame(width: centerPlaybackHitRect.width, height: centerPlaybackHitRect.height)
                        .position(x: centerPlaybackHitRect.midX, y: centerPlaybackHitRect.midY)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    Group {
                        if isVideoLoaded,
                           VideoSourceStatusVisibilityPolicy.shouldRender(
                               isPhone: isPhone,
                               isPhoneStatusVisible: isPhoneSourceStatusVisible
                           ) {
                            VideoSourceStatusView(
                                videoState: videoState,
                                isVideoLoaded: isVideoLoaded,
                                availableWidth: Self.sourceStatusWidth(containerWidth: proxy.size.width, compact: compact),
                                compact: compact,
                                onRequestVideoInfo: onRequestVideoInfo
                            )
                            .frame(width: Self.sourceStatusWidth(containerWidth: proxy.size.width, compact: compact), alignment: .trailing)
                        }
                    }
                    .padding(.top, compact ? 8 : 10)
                    .padding(.trailing, compact ? 8 : 10)
                    .zIndex(70)
                }
                .simultaneousGesture(phoneSourceStatusRevealGesture(isPhone: isPhone))
                .simultaneousGesture(keyboardPreservingTouchGesture)
                .onDisappear {
                    endKeyboardPreservingTouchIfNeeded()
                    cancelPhoneSourceStatusVisibility()
                }
            }
        }
        .onAppear {
            schedulePhoneSourceStatusAutoHideIfNeeded(reason: "appear")
        }
        .onReceive(playTimePublisher) { position in
            livePlaybackPosition = position
        }
        .onChange(of: isVideoLoaded) { _, loaded in
            if loaded {
                schedulePhoneSourceStatusAutoHideIfNeeded(reason: "video_loaded")
            } else {
                cancelPhoneSourceStatusVisibility()
                isPhoneSourceStatusVisible = false
            }
        }
        .onChange(of: videoState.currentFrame) { _, _ in
            if !isPlaying {
                livePlaybackPosition = nil
            }
        }
        .onChange(of: videoState.sourceName) { _, _ in
            livePlaybackPosition = nil
            schedulePhoneSourceStatusAutoHideIfNeeded(reason: "source_changed")
        }
    }

    private var playbackPositionState: VideoPresentationState {
        guard let livePlaybackPosition else { return videoState }
        var state = videoState
        state.currentTime = livePlaybackPosition.currentTime
        state.currentFrame = max(0, livePlaybackPosition.currentFrame)
        return state
    }

    private var compactOverlay: Bool {
        UIScreen.main.bounds.width < 760
    }

    private static func sourceStatusWidth(containerWidth: CGFloat, compact: Bool) -> CGFloat {
        let horizontalInset: CGFloat = compact ? 20 : 28
        let maximumWidth: CGFloat = compact ? 380 : 560
        return min(max(120, containerWidth - horizontalInset), maximumWidth)
    }

    private var keyboardPreservingTouchGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                beginKeyboardPreservingTouchIfNeeded()
            }
            .onEnded { _ in
                endKeyboardPreservingTouchIfNeeded()
            }
    }

    private func phoneSourceStatusRevealGesture(isPhone: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard isPhone, isVideoLoaded, !isPhoneSourceStatusVisible else { return }
                schedulePhoneSourceStatusAutoHideIfNeeded(reason: "video_touch")
            }
    }

    private func schedulePhoneSourceStatusAutoHideIfNeeded(reason: String) {
        guard VideoSourceStatusVisibilityPolicy.shouldAutoHide(
            isPhone: UIDevice.current.userInterfaceIdiom == .phone,
            isVideoLoaded: isVideoLoaded
        ) else {
            isPhoneSourceStatusVisible = true
            return
        }
        sourceStatusVisibilitySequence += 1
        let sequence = sourceStatusVisibilitySequence
        withAnimation(.easeOut(duration: 0.16)) {
            isPhoneSourceStatusVisible = true
        }
        AutomationLogger.shared.log(
            "video_source_status_visible",
            fields: [
                "reason": .string(reason),
                "auto_hide_sec": .double(VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay)
            ]
        )
        DispatchQueue.main.asyncAfter(deadline: .now() + VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay) {
            guard sourceStatusVisibilitySequence == sequence,
                  VideoSourceStatusVisibilityPolicy.shouldAutoHide(
                      isPhone: UIDevice.current.userInterfaceIdiom == .phone,
                      isVideoLoaded: isVideoLoaded
                  ) else {
                return
            }
            withAnimation(.easeOut(duration: 0.20)) {
                isPhoneSourceStatusVisible = false
            }
            AutomationLogger.shared.log(
                "video_source_status_hidden",
                fields: [
                    "reason": .string(reason),
                    "auto_hide_sec": .double(VideoSourceStatusVisibilityPolicy.phoneAutoHideDelay)
                ]
            )
        }
    }

    private func cancelPhoneSourceStatusVisibility() {
        sourceStatusVisibilitySequence += 1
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
        AutomationLogger.shared.log(
            "video_center_playback_button_tapped",
            fields: [
                "has_player": .bool(player != nil),
                "is_video_loaded": .bool(isVideoLoaded),
                "preserves_keyboard_on_touch": .bool(preservesKeyboardOnTouch)
            ]
        )
        showCenterPlaybackOverlay(symbolName: isPlaying ? "pause.fill" : "play.fill")
        onTogglePlayback()
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardPreservingTouchEnded()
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

nonisolated enum EditorCloseIndicatorVisualContract {
    static let hitTargetSize: CGFloat = 34
    static let redDimDiameter: CGFloat = 24
    static let redDimOpacity = 0.50
    static let symbolSize: CGFloat = 13
}

struct EditorCloseIndicatorView: View {
    let palette: EditorChromePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.panelBackground.opacity(0.86))
            Circle()
                .fill(Color.red.opacity(EditorCloseIndicatorVisualContract.redDimOpacity))
                .frame(
                    width: EditorCloseIndicatorVisualContract.redDimDiameter,
                    height: EditorCloseIndicatorVisualContract.redDimDiameter
                )
            Image(systemName: "xmark")
                .font(.system(size: EditorCloseIndicatorVisualContract.symbolSize, weight: .bold))
                .foregroundStyle(palette.secondaryText)
        }
        .frame(
            width: EditorCloseIndicatorVisualContract.hitTargetSize,
            height: EditorCloseIndicatorVisualContract.hitTargetSize
        )
        .clipShape(Circle())
        .overlay(
            Circle()
                .stroke(palette.border.opacity(0.75), lineWidth: 1)
        )
    }
}

private struct VideoPlayerLocalizedSubtitleOverlay: View {
    let sourceName: String
    let isPlaying: Bool
    let videoContentRect: CGRect
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let subtitleStyleSettings: SubtitleStyleSettings
    let compact: Bool
    let isPremiumActive: Bool

    @State private var localizedActiveSubtitleText: String?
    @State private var localizedActiveSubtitleSegment: SubtitleSegment?

    var body: some View {
        let hasLocalizedTransaction = localizedActiveSubtitleText != nil
        let displayedActiveSubtitleText = localizedActiveSubtitleText ?? activeSubtitleText
        let displayedActiveSubtitleSegment = hasLocalizedTransaction
            ? localizedActiveSubtitleSegment
            : activeSubtitleSegment

        Group {
            if !displayedActiveSubtitleText.isEmpty,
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
                        text: displayedActiveSubtitleText,
                        settings: subtitleStyleSettings,
                        compact: compact,
                        speaker: displayedActiveSubtitleSegment?.speaker,
                        speakerLineAssignments: displayedActiveSubtitleSegment?.speakerLineAssignments,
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
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            guard isPlaying,
                  transaction.sourceName == sourceName else {
                return
            }
            if localizedActiveSubtitleText != transaction.activeSubtitleText ||
                localizedActiveSubtitleSegment?.id != transaction.activeSubtitleSegment?.id {
                localizedActiveSubtitleText = transaction.activeSubtitleText
                localizedActiveSubtitleSegment = transaction.activeSubtitleSegment
            }
        }
        .onChange(of: sourceName) { _, _ in
            resetLocalizedActiveSubtitle()
        }
        .onChange(of: isPlaying) { _, isPlaying in
            if !isPlaying {
                resetLocalizedActiveSubtitle()
            }
        }
    }

    private func resetLocalizedActiveSubtitle() {
        localizedActiveSubtitleText = nil
        localizedActiveSubtitleSegment = nil
    }
}

private final class SystemVolumeBridge {
    static let shared = SystemVolumeBridge()
    private static let disabledEnvironmentKey = "AISS_DISABLE_SYSTEM_VOLUME_BRIDGE"

    private let volumeView = MPVolumeView(
        frame: CGRect(x: -2000, y: -2000, width: 64, height: 44)
    )
    private var cachedSystemVolumeSlider: UISlider?
    private let maxVolumeSetAttempts = 18
    private let volumeSetBaseDelay: TimeInterval = 0.12
    private let volumeSetMaxDelay: TimeInterval = 1.0
    private var queuedVolumeSetRequests = [(id: String, volume: Float)]()

    private init() {
        volumeView.alpha = 0.0001
        volumeView.showsVolumeSlider = true
        volumeView.isAccessibilityElement = false
        if let window = Self.keyWindow() {
            window.addSubview(volumeView)
        }
    }

    @MainActor
    func setSystemVolume(_ volume: Float) {
        let clamped = min(1, max(0, volume))
        guard !Self.isDisabledForCurrentProcess else {
            AutomationLogger.shared.log(
                "system_volume_bridge_set_skipped",
                fields: [
                    "requested_volume": .double(Double(clamped)),
                    "reason": .string("disabled_by_environment")
                ]
            )
            return
        }
        let requestID = UUID().uuidString
        queuedVolumeSetRequests.append((id: requestID, volume: clamped))
        AutomationLogger.shared.log(
            "system_volume_bridge_request_received",
            fields: [
                "requested_volume": .double(Double(clamped)),
                "pending_requests": .int(queuedVolumeSetRequests.count),
                "request_id": .string(requestID)
            ]
        )
        setSystemVolume(attempt: 1, requestID: requestID)
    }

    @MainActor
    func warmupIfNeeded() {
        guard !Self.isDisabledForCurrentProcess else { return }
        _ = ensureVolumeSlider()
    }

    private static var isDisabledForCurrentProcess: Bool {
        ProcessInfo.processInfo.environment[disabledEnvironmentKey] == "1"
    }

    @MainActor
    private func setSystemVolume(attempt: Int, requestID: String) {
        guard let request = queuedVolumeSetRequests.last(where: { $0.id == requestID }) else { return }
        let requestedVolume = request.volume
        if let slider = ensureVolumeSlider() {
            queuedVolumeSetRequests.removeAll(where: { $0.id == requestID })
            let previous = slider.value
            slider.value = requestedVolume
            slider.sendActions(for: .valueChanged)
            AutomationLogger.shared.log(
                "system_volume_bridge_set",
                fields: [
                    "requested_volume": .double(Double(requestedVolume)),
                    "attempt": .int(attempt),
                    "pending_requests": .int(queuedVolumeSetRequests.count),
                    "slider_attached": .bool(cachedSystemVolumeSlider != nil),
                    "previous": .double(Double(previous)),
                    "request_id": .string(requestID)
                ]
            )
            videoPlayerPanelLogger.debug(
                "system_volume_bridge_set request: \(requestedVolume, privacy: .public) before: \(previous, privacy: .public) remaining: \(self.queuedVolumeSetRequests.count, privacy: .public)"
            )
            return
        }

        let cachedRequestCount = queuedVolumeSetRequests.count
        AutomationLogger.shared.log(
            "system_volume_bridge_slider_missing",
            fields: [
                "requested_volume": .double(Double(requestedVolume)),
                "attempt": .int(attempt),
                "max_attempts": .int(maxVolumeSetAttempts),
                "pending_requests": .int(cachedRequestCount),
                "request_id": .string(requestID)
            ]
        )
        videoPlayerPanelLogger.debug(
            "system_volume_bridge_slider_missing requested: \(requestedVolume, privacy: .public) attempt: \(attempt, privacy: .public)"
        )

        guard attempt < maxVolumeSetAttempts else {
            queuedVolumeSetRequests.removeAll(where: { $0.id == requestID })
            AutomationLogger.shared.log(
                "system_volume_bridge_set_dropped",
                fields: [
                    "requested_volume": .double(Double(requestedVolume)),
                    "attempt": .int(attempt),
                    "request_id": .string(requestID)
                ]
            )
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + min(volumeSetMaxDelay, volumeSetBaseDelay * Double(attempt))) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.setSystemVolume(attempt: attempt + 1, requestID: requestID)
            }
        }
    }

    @MainActor
    private func ensureVolumeSlider() -> UISlider? {
        let currentKeyWindow = Self.keyWindow()
        if let currentKeyWindow, volumeView.window != currentKeyWindow {
            AutomationLogger.shared.log(
                "system_volume_bridge_view_attached",
                fields: [
                    "had_window": .bool(volumeView.window != nil),
                    "had_superview": .bool(volumeView.superview != nil),
                    "cached_slider_before": .bool(cachedSystemVolumeSlider != nil)
                ]
            )
            volumeView.removeFromSuperview()
            volumeView.frame = CGRect(x: -2000, y: -2000, width: 64, height: 44)
            currentKeyWindow.addSubview(volumeView)
            cachedSystemVolumeSlider = nil
        }

        if let cachedSystemVolumeSlider {
            let hasSuperview = cachedSystemVolumeSlider.superview != nil
            let hasWindow = cachedSystemVolumeSlider.window != nil
            let isHidden = cachedSystemVolumeSlider.isHidden
            if !hasSuperview || !hasWindow || isHidden {
                AutomationLogger.shared.log(
                    "system_volume_bridge_cached_slider_invalid",
                    fields: [
                        "has_superview": .bool(hasSuperview),
                        "has_window": .bool(hasWindow),
                        "is_hidden": .bool(isHidden)
                    ]
                )
                self.cachedSystemVolumeSlider = nil
            } else {
                return cachedSystemVolumeSlider
            }
        }

        volumeView.layoutIfNeeded()

        guard let slider = findSlider(in: volumeView) else {
            AutomationLogger.shared.log(
                "system_volume_bridge_slider_search_failed",
                fields: [
                    "subview_count": .int(volumeView.subviews.count),
                    "slider_view": .string(String(describing: type(of: volumeView)))
                ]
            )
            return nil
        }

        cachedSystemVolumeSlider = slider
        AutomationLogger.shared.log(
            "system_volume_bridge_slider_found",
            fields: [
                "minimum_value": .double(Double(slider.minimumValue)),
                "maximum_value": .double(Double(slider.maximumValue)),
                "current_value": .double(Double(slider.value))
            ]
        )
        return slider
    }

    @MainActor
    private func findSlider(in view: UIView) -> UISlider? {
        if let slider = view as? UISlider {
            return slider
        }

        for subview in view.subviews {
            if let slider = findSlider(in: subview) {
                return slider
            }
        }

        return nil
    }

    private static func keyWindow() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes
        for scene in scenes {
            guard let scene = scene as? UIWindowScene else {
                continue
            }

            for window in scene.windows {
                if window.isKeyWindow {
                    return window
                }
            }
        }

        return scenes.compactMap { $0 as? UIWindowScene }.first?.windows.first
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
                DragGesture(minimumDistance: 12)
                    .onEnded { _ in
                        onDismiss()
                    }
            )
            .allowsHitTesting(isActive)
            .accessibilityHidden(true)
    }
}

struct VideoWidgetKeyboardPreservingTouchOverlay: UIViewRepresentable {
    let isActive: Bool
    let onTouchBegan: () -> Void
    let onTouchEnded: () -> Void
    let onTap: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isAccessibilityElement = false
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        uiView.isUserInteractionEnabled = isActive
        uiView.onTouchBegan = onTouchBegan
        uiView.onTouchEnded = onTouchEnded
        uiView.onTap = onTap
    }

    final class TouchView: UIView {
        private static let tapMovementTolerance: CGFloat = 12

        var onTouchBegan: () -> Void = {}
        var onTouchEnded: () -> Void = {}
        var onTap: () -> Void = {}
        private var isTouchActive = false
        private var initialTouchPoint: CGPoint?
        private var didExceedTapMovementTolerance = false

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesBegan(touches, with: event)
            initialTouchPoint = touches.first?.location(in: self)
            didExceedTapMovementTolerance = false
            beginTouchIfNeeded()
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesMoved(touches, with: event)
            guard let initialTouchPoint,
                  let currentPoint = touches.first?.location(in: self) else {
                return
            }
            let distance = hypot(
                currentPoint.x - initialTouchPoint.x,
                currentPoint.y - initialTouchPoint.y
            )
            if distance > Self.tapMovementTolerance {
                didExceedTapMovementTolerance = true
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesEnded(touches, with: event)
            if !didExceedTapMovementTolerance {
                onTap()
            }
            endTouchIfNeeded()
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesCancelled(touches, with: event)
            endTouchIfNeeded()
        }

        override func removeFromSuperview() {
            endTouchIfNeeded()
            super.removeFromSuperview()
        }

        private func beginTouchIfNeeded() {
            guard !isTouchActive else { return }
            isTouchActive = true
            onTouchBegan()
        }

        private func endTouchIfNeeded() {
            guard isTouchActive else { return }
            isTouchActive = false
            initialTouchPoint = nil
            didExceedTapMovementTolerance = false
            onTouchEnded()
        }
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
    let availableWidth: CGFloat
    var compact = false
    let onRequestVideoInfo: () -> Void
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button(action: onRequestVideoInfo) {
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
                        .lineLimit(compact ? 3 : 2)
                        .minimumScaleFactor(0.68)
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .layoutPriority(1)
                        .accessibilityIdentifier("label.video.filename")
                }
            }
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 5 : 6)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .background(editorInterfaceSettings.palette.panelBackground.opacity(0.72))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(editorInterfaceSettings.palette.border.opacity(0.52), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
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

    private var displayContent: VideoSourceStatusDisplayContent {
        VideoSourceStatusDisplayPolicy.content(
            infoText: videoState.sourceInfoText,
            sourceName: videoState.sourceName,
            availableWidth: availableWidth
        )
    }
}

nonisolated enum VideoSourceStatusVisibilityPolicy {
    static let phoneAutoHideDelay: TimeInterval = 3.0

    static func shouldRender(isPhone: Bool, isPhoneStatusVisible: Bool) -> Bool {
        !isPhone || isPhoneStatusVisible
    }

    static func shouldAutoHide(isPhone: Bool, isVideoLoaded: Bool) -> Bool {
        isPhone && isVideoLoaded
    }
}

struct VerticalVolumeSlider: View {
    let player: AVPlayer?
    @Binding var volume: Float
    @Binding var isInteracting: Bool
    let compact: Bool
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void

    private var volumeTrackHeight: CGFloat { compact ? 112 : 180 }
    private var volumeTrackWidth: CGFloat { compact ? 30 : 36 }
    private var volumeTrackSideInset: CGFloat { compact ? 6 : 10 }
    private var volumeSliderIconHeight: CGFloat { compact ? 22 : 24 }
    private var volumeSliderIconWidth: CGFloat { compact ? 22 : 24 }
    private var volumeSliderSpacing: CGFloat { compact ? 6 : 8 }
    private var volumeSliderTrackHorizontalPadding: CGFloat { compact ? 8 : 10 }
    private var volumeSliderTrackVerticalPadding: CGFloat { 6 }
    private var volumeSliderTrackTopPadding: CGFloat { compact ? 4 : 6 }

    @State private var isDraggingVolume = false
    @State private var isKeyboardPreservingTouchActive = false

    private var volumeSliderInteractionHeight: CGFloat {
        volumeTrackHeight + volumeSliderTrackVerticalPadding * 2
    }

    private var volumeSliderInteractionAreaHeight: CGFloat {
        volumeSliderIconHeight + volumeSliderSpacing + volumeSliderInteractionHeight
    }

    private var volumeTrackContainerHeight: CGFloat {
        volumeTrackHeight + (volumeSliderTrackVerticalPadding * 2)
    }

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: volume == 0 ? "speaker.slash.fill" : (volume < 0.33 ? "speaker.1.fill" : (volume < 0.66 ? "speaker.2.fill" : "speaker.3.fill")))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: volumeSliderIconWidth, height: volumeSliderIconHeight)
                .background(Color.black.opacity(0.35))
                .clipShape(Circle())
                .contentShape(Rectangle())
                .onTapGesture {
                    beginKeyboardPreservingTouchIfNeeded()
                    AutomationLogger.shared.log(
                        "video_panel_volume_slider_tapped",
                        fields: [
                            "from_volume": .double(Double(volume)),
                            "to_volume": .double(Double(volume > 0 ? 0 : 0.5))
                        ]
                    )
                    applyVolume(volume > 0 ? 0 : 0.5)
                    endInteractionSoon()
                }
                .accessibilityElement()
                .accessibilityIdentifier("button.video_panel.mute_toggle")
                .accessibilityLabel("Toggle mute")

            volumeSliderTrack
        }
        .frame(width: volumeTrackWidth + volumeTrackSideInset * 2, height: volumeSliderInteractionAreaHeight)
        .contentShape(Rectangle())
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black.opacity(0.3))
        )
        .opacity(isInteracting ? 1.0 : 0.3)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let globalFrame = geo.frame(in: .global)
                        VolumeSliderWindowOverlayManager.shared.install(
                            frame: globalFrame,
                            trackHeight: volumeTrackHeight,
                            verticalPadding: volumeSliderTrackVerticalPadding,
                            currentVolume: volume
                        )
                        VolumeSliderWindowOverlayManager.shared.onDragBegan = {
                            applyVolumeInteractionStart()
                        }
                        VolumeSliderWindowOverlayManager.shared.onVolumeChanged = { newVolume in
                            applyVolume(newVolume)
                        }
                        VolumeSliderWindowOverlayManager.shared.onDragEnded = { finalVolume in
                            applyVolume(finalVolume)
                            finalizeDragDirect()
                        }
                    }
                    .onChange(of: geo.frame(in: .global)) { _, newFrame in
                        if VolumeSliderWindowOverlayManager.shared.isInstalled {
                            VolumeSliderWindowOverlayManager.shared.install(
                                frame: newFrame,
                                trackHeight: volumeTrackHeight,
                                verticalPadding: volumeSliderTrackVerticalPadding,
                                currentVolume: volume
                            )
                        }
                    }
            }
        )
        .onDisappear {
            endKeyboardPreservingTouchIfNeeded()
            VolumeSliderWindowOverlayManager.shared.uninstall()
        }
        .onChange(of: volume) { _, newValue in
            VolumeSliderWindowOverlayManager.shared.setVolume(newValue)
        }



    }



    private var volumeSliderTrack: some View {
        // UIKit UIPanGestureRecognizer 기반 슬라이더 (SwiftUI DragGesture는 상위 레이어에서 차단됨)
        let trackContainerWidth = volumeTrackWidth + volumeSliderTrackHorizontalPadding * 2
        return ZStack(alignment: .center) {
            // 제스처 수신용 투명 UIKit 뷰 (전체 영역 터치)
            VolumeSliderTrackRepresentable(
                volume: $volume,
                trackHeight: volumeTrackHeight,
                horizontalPadding: volumeSliderTrackHorizontalPadding,
                verticalPadding: volumeSliderTrackVerticalPadding,
                onDragBegan: {
                    applyVolumeInteractionStart()
                },
                onDragEnded: { finalVolume in
                    applyVolume(finalVolume)
                    finalizeDragDirect()
                }
            )
            .frame(width: trackContainerWidth, height: volumeTrackContainerHeight)

            // 시각적 트랙 (터치 비활성화, UIKit 뷰 위에 오버레이)
            VStack(spacing: 0) {
                Spacer().frame(height: volumeSliderTrackVerticalPadding)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(Color.white.opacity(0.24))
                        .frame(width: 5, height: volumeTrackHeight)
                    Capsule()
                        .fill(Color.white)
                        .frame(width: 5, height: volumeTrackHeight * CGFloat(volume))
                }
                .frame(width: volumeTrackWidth, height: volumeTrackHeight)
                Spacer().frame(height: volumeSliderTrackVerticalPadding)
            }
            .frame(width: trackContainerWidth, height: volumeTrackContainerHeight)
            .allowsHitTesting(false)
        }
        .frame(width: trackContainerWidth, height: volumeTrackContainerHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("slider.video_panel.volume")
        .accessibilityLabel("Volume slider track")
        .accessibilityValue("\(Int(volume * 100))%")
        .padding(.top, volumeSliderTrackTopPadding)
        .padding(.horizontal, 6)
        .onAppear {
            AutomationLogger.shared.log(
                "video_panel_volume_slider_track_appear",
                fields: [
                    "track_height": .double(Double(volumeTrackHeight)),
                    "track_width": .double(Double(volumeTrackWidth)),
                    "horizontal_padding": .double(Double(volumeSliderTrackHorizontalPadding)),
                    "vertical_padding": .double(Double(volumeSliderTrackVerticalPadding)),
                    "track_top_padding": .double(Double(volumeSliderTrackTopPadding)),
                    "initial_volume": .double(Double(volume)),
                    "has_player": .bool(player != nil)
                ]
            )
        }
    }



    private func applyVolume(_ newVolume: Float) {
        if !isInteracting {
            withAnimation(.easeInOut(duration: 0.2)) {
                isInteracting = true
            }
        }
        let clamped = min(1, max(0, newVolume))
        let previousVolume = player?.volume ?? 0

        volume = clamped
        AudioSessionManager.activatePlaybackSession()
        let hadPlayer = player != nil
        if player == nil {
            AutomationLogger.shared.log(
                "video_panel_volume_slider_apply_player_missing",
                fields: [
                    "requested_volume": .double(Double(clamped))
                ]
            )
        }
        player?.volume = clamped
        player?.isMuted = clamped <= 0
        videoPlayerPanelLogger.debug(
            "video_panel_volume_slider_changed request: \(newVolume, privacy: .public) clamped: \(clamped, privacy: .public) before_player: \(previousVolume, privacy: .public) after_player: \(player?.volume ?? 0, privacy: .public) has_player: \(hadPlayer, privacy: .public)"
        )
        AutomationLogger.shared.log(
            "video_panel_volume_slider_player_synced",
            fields: [
                "requested_volume": .double(Double(newVolume)),
                "clamped_volume": .double(Double(clamped)),
                "actual_player_volume": .double(Double(player?.volume ?? 0)),
                "has_player": .bool(hadPlayer),
                "player_muted": .bool(player?.isMuted ?? false)
            ]
        )
        SystemVolumeBridge.shared.setSystemVolume(clamped)
    }

    /// UIKit 제스처 시작 시 호출 — isInteracting 활성화
    private func applyVolumeInteractionStart() {
        beginKeyboardPreservingTouchIfNeeded()
        if !isInteracting {
            withAnimation(.easeInOut(duration: 0.2)) {
                isInteracting = true
            }
        }
        isDraggingVolume = true
        AutomationLogger.shared.log(
            "video_panel_volume_slider_uikit_interaction_start",
            fields: ["current_volume": .double(Double(volume))]
        )
    }

    /// UIKit 제스처 종료 시 호출
    private func finalizeDragDirect() {
        isDraggingVolume = false
        AutomationLogger.shared.log(
            "video_panel_volume_slider_uikit_interaction_end",
            fields: ["final_volume": .double(Double(volume))]
        )
        endInteractionSoon()
    }

    private func endInteractionSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            withAnimation(.easeInOut(duration: 0.2)) {
                isInteracting = false
            }
            endKeyboardPreservingTouchIfNeeded()
        }
    }

    private func beginKeyboardPreservingTouchIfNeeded() {
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardPreservingTouchEnded()
    }
}
