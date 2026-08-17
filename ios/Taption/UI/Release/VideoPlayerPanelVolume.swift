import SwiftUI
import AVFoundation
import MediaPlayer
import UIKit
import os

final class SystemVolumeBridge {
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
    private let maxWarmupAttempts = 12
    private var warmupInFlight = false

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
        // MPVolumeView instantiates its embedded UISlider lazily, a few run-loop
        // turns after it is added to a window. A single synchronous search on
        // `.onAppear` therefore fails every time, leaving the bridge cold until
        // the user's first drag (which then pays the retry latency itself).
        // Retry with backoff so the slider is warm before any interaction.
        guard cachedSystemVolumeSlider == nil else { return }
        guard !warmupInFlight else { return }
        warmupInFlight = true
        warmup(attempt: 1)
    }

    @MainActor
    private func warmup(attempt: Int) {
        if ensureVolumeSlider(logSearchFailure: false) != nil {
            warmupInFlight = false
            return
        }

        guard attempt < maxWarmupAttempts else {
            warmupInFlight = false
            AutomationLogger.shared.log(
                "system_volume_bridge_warmup_gave_up",
                fields: [
                    "attempts": .int(attempt),
                    "subview_count": .int(volumeView.subviews.count)
                ]
            )
            return
        }

        DispatchQueue.main.asyncAfter(
            deadline: .now() + min(volumeSetMaxDelay, volumeSetBaseDelay * Double(attempt))
        ) { [weak self] in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.warmup(attempt: attempt + 1)
            }
        }
    }

    /// Launch-frozen: this was a computed `var`, so every access materialized the
    /// ENTIRE process environment dictionary — on a path reached per volume-pan
    /// tick. The value cannot change after launch, so read it once via `getenv`.
    private static let isDisabledForCurrentProcess: Bool = {
        guard let rawValue = getenv(disabledEnvironmentKey) else { return false }
        return String(cString: rawValue) == "1"
    }()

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
    private func ensureVolumeSlider(logSearchFailure: Bool = true) -> UISlider? {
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
            if logSearchFailure {
                AutomationLogger.shared.log(
                    "system_volume_bridge_slider_search_failed",
                    fields: [
                        "subview_count": .int(volumeView.subviews.count),
                        "slider_view": .string(String(describing: type(of: volumeView)))
                    ]
                )
            }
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

nonisolated enum VideoVolumeSliderLayoutMetrics {
    static let trailingInset: CGFloat = 6
    static let loweredGroupBottomInsetRatio: CGFloat = 0.25
    static var loweredGroupBottomInset: CGFloat {
        trailingInset * loweredGroupBottomInsetRatio
    }
    static let interactionExclusionWidth: CGFloat = 44
    /// Phase 2 (batch 2026-08-04 #10): visible glyph circle of the phone
    /// volume corner toggle (its hit target is the shared 44pt minimum).
    static let phoneToggleGlyphDimension: CGFloat = 28
    static let trackWidth: CGFloat = 16
    static let trackSideInset: CGFloat = 2
    static let iconDimension: CGFloat = 20
    static let spacing: CGFloat = 6
    static let trackHorizontalPadding: CGFloat = 2
    static let trackVerticalPadding: CGFloat = 6
    static let trackTopPadding: CGFloat = 0
    static let outerPadding: CGFloat = 3
    static let cornerRadius: CGFloat = 8

    static func trackHeight(compact: Bool) -> CGFloat {
        compact ? 104 : 150
    }

    static var visibleWidgetWidth: CGFloat {
        trackWidth + (trackSideInset * 2) + (outerPadding * 2)
    }

    /// Width of the black rail between the rendered video stage and the panel's
    /// trailing edge. This stays relative to the live layout instead of assuming
    /// a particular iPad resolution or split ratio.
    static func trailingMarginWidth(
        containerWidth: CGFloat,
        videoMaxX: CGFloat
    ) -> CGFloat {
        guard containerWidth.isFinite,
              videoMaxX.isFinite,
              containerWidth > 0 else {
            return interactionExclusionWidth
        }
        return max(0, containerWidth - min(max(0, videoMaxX), containerWidth))
    }

    /// Shared horizontal center for the close, help, volume and fullscreen
    /// controls. Every positive-width rail uses its exact midpoint. A zero-width
    /// rail falls back to the legacy 44pt interaction lane.
    static func trailingControlCenterInset(
        containerWidth: CGFloat,
        videoMaxX: CGFloat
    ) -> CGFloat {
        let marginWidth = trailingMarginWidth(
            containerWidth: containerWidth,
            videoMaxX: videoMaxX
        )
        return marginWidth > 0 ? marginWidth / 2 : interactionExclusionWidth / 2
    }

    static func trailingPadding(
        forHitTargetSize size: CGFloat,
        controlCenterInset: CGFloat
    ) -> CGFloat {
        controlCenterInset - max(0, size) / 2
    }
}

nonisolated enum VideoVolumeMuteTogglePolicy {
    static let defaultRestoreVolume: Float = 0.5

    static func targetVolume(
        currentVolume: Float,
        lastAudibleVolume: Float
    ) -> Float {
        if currentVolume > 0.0001 {
            return 0
        }
        return min(1, max(0.0001, lastAudibleVolume))
    }

    static func retainedAudibleVolume(
        currentVolume: Float,
        previousAudibleVolume: Float
    ) -> Float {
        guard currentVolume > 0.0001 else {
            return min(1, max(0.0001, previousAudibleVolume))
        }
        return min(1, currentVolume)
    }
}

/// The side rail controls the device output volume, so the AVPlayer must stay
/// at unity gain. Applying the same value to both stages squares attenuation
/// (for example 20% × 20%) and a replacement player resets the rail to 100%.
nonisolated enum VideoVolumeSynchronizationPolicy {
    static let normalizedPlayerVolume: Float = 1

    static func displayedVolume(systemOutputVolume: Float) -> Float {
        min(1, max(0, systemOutputVolume))
    }
}

struct VerticalVolumeSlider: View {
    let player: AVPlayer?
    @Binding var volume: Float
    @Binding var isInteracting: Bool
    let compact: Bool
    /// The volume rail is drawn over the upper/player surface. Split themes
    /// intentionally invert the lower control island, so this follows the
    /// upper accent-theme appearance rather than the bottom-menu ink color.
    let usesLightPlayerRailAppearance: Bool
    let preservesKeyboardOnTouch: Bool
    let onKeyboardPreservingTouchBegan: () -> Void
    let onKeyboardPreservingTouchEnded: () -> Void
    @Environment(\.appUILocalization) private var appUILocalization

    private var volumeTrackHeight: CGFloat {
        VideoVolumeSliderLayoutMetrics.trackHeight(compact: compact)
    }
    private var volumeTrackWidth: CGFloat { VideoVolumeSliderLayoutMetrics.trackWidth }
    private var volumeTrackSideInset: CGFloat { VideoVolumeSliderLayoutMetrics.trackSideInset }
    private var volumeSliderIconHeight: CGFloat { VideoVolumeSliderLayoutMetrics.iconDimension }
    private var volumeSliderIconWidth: CGFloat { VideoVolumeSliderLayoutMetrics.iconDimension }
    private var volumeSliderSpacing: CGFloat { VideoVolumeSliderLayoutMetrics.spacing }
    private var volumeSliderTrackHorizontalPadding: CGFloat {
        VideoVolumeSliderLayoutMetrics.trackHorizontalPadding
    }
    private var volumeSliderTrackVerticalPadding: CGFloat {
        VideoVolumeSliderLayoutMetrics.trackVerticalPadding
    }
    private var volumeSliderTrackTopPadding: CGFloat {
        VideoVolumeSliderLayoutMetrics.trackTopPadding
    }

    private var playerRailChromeInk: Color {
        usesLightPlayerRailAppearance ? .white : .black
    }

    private var playerRailChromeSurface: Color {
        usesLightPlayerRailAppearance
            ? Color.black.opacity(0.35)
            : Color.white.opacity(0.72)
    }

    private var playerRailChromeTrackMuted: Color {
        playerRailChromeInk.opacity(0.24)
    }

    @State private var isDraggingVolume = false
    @State private var isKeyboardPreservingTouchActive = false
    @State private var lastAudibleVolume = VideoVolumeMuteTogglePolicy.defaultRestoreVolume
    /// Owner 668: the overlay manager is a singleton but two slider instances
    /// coexist across every layout-mode transition. This per-identity token
    /// makes install/uninstall ownership explicit, so the outgoing instance's
    /// `onDisappear` can no longer tear down the overlay the incoming instance
    /// just installed (the device log showed installed→uninstalled 24 ms apart,
    /// leaving the live slider shieldless and its callbacks nilled).
    @State private var overlayOwnerToken = UUID()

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
        VStack(spacing: volumeSliderSpacing) {
            Image(systemName: volume == 0 ? "speaker.slash.fill" : (volume < 0.33 ? "speaker.1.fill" : (volume < 0.66 ? "speaker.2.fill" : "speaker.3.fill")))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(playerRailChromeInk)
                .frame(width: volumeSliderIconWidth, height: volumeSliderIconHeight)
                .background(playerRailChromeSurface)
                .clipShape(Circle())
                .contentShape(Rectangle())
                .onTapGesture {
                    beginKeyboardPreservingTouchIfNeeded()
                    let targetVolume = VideoVolumeMuteTogglePolicy.targetVolume(
                        currentVolume: volume,
                        lastAudibleVolume: lastAudibleVolume
                    )
                    AutomationLogger.shared.log(
                        "video_panel_volume_slider_tapped",
                        fields: [
                            "from_volume": .double(Double(volume)),
                            "to_volume": .double(Double(targetVolume)),
                            "restored_previous_audible_volume": .bool(volume <= 0.0001)
                        ]
                    )
                    applyVolume(targetVolume)
                    endInteractionSoon()
                }
                .accessibilityElement()
                .accessibilityIdentifier("button.video_panel.mute_toggle")
                .accessibilityLabel(
                    appUILocalization.text("Toggle mute")
                )

            volumeSliderTrack
        }
        .frame(width: volumeTrackWidth + volumeTrackSideInset * 2, height: volumeSliderInteractionAreaHeight)
        .contentShape(Rectangle())
        .padding(VideoVolumeSliderLayoutMetrics.outerPadding)
        .background(
            RoundedRectangle(cornerRadius: VideoVolumeSliderLayoutMetrics.cornerRadius)
                .fill(playerRailChromeSurface)
        )
        .opacity(isInteracting ? 1.0 : 0.3)
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        installWindowOverlay(
                            frame: geo.frame(in: .global),
                            claimsOwnership: true
                        )
                    }
                    .onChange(of: geo.frame(in: .global)) { _, newFrame in
                        // Unconditional refresh: for the current owner this is a
                        // frame update; for a vacant overlay (a raced teardown
                        // during a mode transition) it reinstalls the shield and
                        // rebinds the callbacks the teardown nilled. It never
                        // steals a live foreign owner's overlay
                        // (claimsOwnership: false).
                        installWindowOverlay(
                            frame: newFrame,
                            claimsOwnership: false
                        )
                    }
            }
        )
        .onDisappear {
            endKeyboardPreservingTouchIfNeeded()
            // Token-gated: tears down only while this instance still owns the
            // overlay. When a replacement slider already installed with its own
            // token (mode transition), this is logged and ignored instead of
            // stripping the live slider's shield and callbacks.
            VolumeSliderWindowOverlayManager.shared.uninstall(owner: overlayOwnerToken)
        }
        .onChange(of: volume) { _, newValue in
            VolumeSliderWindowOverlayManager.shared.setVolume(newValue)
        }
    }

    /// Installs (or refreshes) the window overlay for this slider identity and,
    /// only while this identity owns the overlay, (re)binds the drag callbacks.
    /// Binding is ownership-gated so a non-claiming refresh from a transitioning
    /// stale instance can never hijack the live owner's callbacks.
    private func installWindowOverlay(frame: CGRect, claimsOwnership: Bool) {
        let manager = VolumeSliderWindowOverlayManager.shared
        manager.install(
            frame: frame,
            currentVolume: volume,
            owner: overlayOwnerToken,
            claimsOwnership: claimsOwnership
        )
        guard manager.ownerToken == overlayOwnerToken else { return }
        manager.onDragBegan = {
            applyVolumeInteractionStart()
        }
        manager.onVolumeChanged = { newVolume in
            applyVolume(newVolume)
        }
        manager.onDragEnded = { finalVolume in
            applyVolume(finalVolume)
            finalizeDragDirect()
        }
    }

    private var volumeSliderTrack: some View {
        let trackContainerWidth = volumeTrackWidth + volumeSliderTrackHorizontalPadding * 2
        return ZStack(alignment: .center) {
            VolumeSliderTrackRepresentable(
                volume: $volume,
                trackHeight: volumeTrackHeight,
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

            VStack(spacing: 0) {
                Spacer().frame(height: volumeSliderTrackVerticalPadding)
                ZStack(alignment: .bottom) {
                    Capsule()
                        .fill(playerRailChromeTrackMuted)
                        .frame(width: 5, height: volumeTrackHeight)
                    Capsule()
                        .fill(playerRailChromeInk)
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
        .accessibilityLabel(
            appUILocalization.text("Volume slider track")
        )
        .accessibilityValue("\(Int(volume * 100))%")
        .padding(.top, volumeSliderTrackTopPadding)
        .onAppear {
            lastAudibleVolume = VideoVolumeMuteTogglePolicy.retainedAudibleVolume(
                currentVolume: volume,
                previousAudibleVolume: lastAudibleVolume
            )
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
        lastAudibleVolume = VideoVolumeMuteTogglePolicy.retainedAudibleVolume(
            currentVolume: clamped,
            previousAudibleVolume: lastAudibleVolume
        )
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
        player?.volume = VideoVolumeSynchronizationPolicy.normalizedPlayerVolume
        player?.isMuted = false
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
                "player_muted": .bool(player?.isMuted ?? false),
                "volume_owner": .string("system_output")
            ]
        )
    }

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
        let _ = logKeyboardLifecycleFunction()
        guard preservesKeyboardOnTouch, !isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = true
        onKeyboardPreservingTouchBegan()
    }

    private func endKeyboardPreservingTouchIfNeeded() {
        let _ = logKeyboardLifecycleFunction()
        guard isKeyboardPreservingTouchActive else { return }
        isKeyboardPreservingTouchActive = false
        onKeyboardPreservingTouchEnded()
    }
}
