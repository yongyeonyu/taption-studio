import AVFoundation
import Combine
import SwiftUI
import UIKit

nonisolated enum EditorCanvasRootCoordinateSpace {
    static let name = "taption.editor.canvas.root"
}

extension Notification.Name {
    static let taptionDismissVideoCanvasControls = Notification.Name(
        "com.taption.studio.dismiss-video-canvas-controls"
    )
}

struct VideoCanvasControlsInteractionFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect?

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        guard let next = nextValue() else { return }
        value = value.map { $0.union(next) } ?? next
    }
}

nonisolated enum VideoCanvasControlsPopoverLayoutPolicy {
    /// Gap kept between the card's bottom edge and whatever bounds it (the
    /// software keyboard or the bottom-menu band). Same constant the marker
    /// popups use, so both surfaces clear an obstruction identically.
    static let boundaryGap = TouchWidgetPopupPlacementPolicy.keyboardGap

    static func buttonHeight(compact: Bool) -> CGFloat {
        EditorTopChromePresentation.controlVisualHeight
    }

    static func spacing(compact: Bool) -> CGFloat {
        compact ? 6 : 8
    }

    /// The pinned Apply All footer's laid-out height (button + its padding +
    /// the 1pt separator), so a content-fitted card can reserve it without
    /// measuring the footer separately.
    static func footerHeight(compact: Bool) -> CGFloat {
        (compact ? 26 : 28) + (compact ? 8 : 10) * 2 + 1
    }

    /// Owner ("캔버스 메뉴 팝업이 하단 잘림. 다 보이게 맞춰죠"): the card is
    /// anchored under the Canvas button INSIDE the video widget, but the space
    /// it may occupy is the editor canvas below that button — not the video
    /// widget's own height. Measured from the video widget's top edge, so the
    /// result feeds `size(availableHeight:)` unchanged.
    ///
    /// The result is never smaller than the video widget itself, so a layout
    /// with no free canvas below keeps exactly its previous placement.
    static func canvasAvailableHeight(
        videoWidgetFrame: CGRect,
        hostHeight: CGFloat,
        bottomLimitY: CGFloat?,
        keyboardHeight: CGFloat,
        isConstrainedToWidget: Bool
    ) -> CGFloat {
        let widgetHeight = max(1, videoWidgetFrame.height)
        guard !isConstrainedToWidget else { return widgetHeight }
        var limit = min(bottomLimitY ?? hostHeight, hostHeight)
        if keyboardHeight > 0 {
            limit = min(limit, hostHeight - keyboardHeight - boundaryGap)
        }
        return max(widgetHeight, limit - videoWidgetFrame.minY)
    }

    static func size(
        availableWidth: CGFloat,
        availableHeight: CGFloat,
        compact: Bool,
        preferredContentHeight: CGFloat = 0
    ) -> CGSize {
        let horizontalInset: CGFloat = compact ? 16 : 20
        let bottomInset: CGFloat = compact ? 6 : 8
        let maximumWidth: CGFloat = compact ? 278 : 326
        let maximumHeight: CGFloat = compact ? 430 : 510
        let width = min(maximumWidth, max(1, availableWidth - horizontalInset))
        let fittingHeight = max(
            1,
            availableHeight
                - buttonHeight(compact: compact)
                - spacing(compact: compact)
                - bottomInset
        )
        // The card asks for exactly as much as its content needs; only the
        // space that actually exists clamps it. Without a measured content
        // height the previous fixed maximum is the request, so the resting
        // placement is unchanged.
        let requestedHeight = preferredContentHeight > 0
            ? preferredContentHeight
            : maximumHeight
        return CGSize(width: width, height: min(max(1, requestedHeight), fittingHeight))
    }
}

/// The canvas card's natural content height, published by the scrollable
/// section stack so the card can size itself to its rows instead of a fixed
/// maximum that cut the last ones off.
struct VideoCanvasControlsContentHeightPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

nonisolated enum EditorCloseIndicatorVisualContract {
    // Owner: visible rail chrome matches the speaker-filter pill while the
    // centered hit target remains larger for reliable input.
    static let hitTargetSize: CGFloat = 28
    static let visualDiameter = EditorTopChromePresentation.controlVisualHeight
    static let redDimDiameter: CGFloat = 20
    static let redDimOpacity = 0.50
    static let symbolSize: CGFloat = 13
    static let drawsOuterBorder = false
}

struct EditorCloseIndicatorView: View {
    let palette: EditorChromePalette
    var colorRole: ColorRole = .videoCanvas

    enum ColorRole {
        case subtitleEditor
        case videoCanvas
    }

    private var accent: Color {
        switch colorRole {
        case .subtitleEditor:
            palette.subtitleEditorCloseAccent
        case .videoCanvas:
            palette.videoCanvasCloseAccent
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.surfaceRecessed.opacity(0.92))
            Circle()
                .fill(accent.opacity(EditorCloseIndicatorVisualContract.redDimOpacity))
                .frame(
                    width: EditorCloseIndicatorVisualContract.redDimDiameter,
                    height: EditorCloseIndicatorVisualContract.redDimDiameter
                )
            Image(systemName: "xmark")
                .font(.system(size: EditorCloseIndicatorVisualContract.symbolSize, weight: .bold))
                .foregroundStyle(palette.secondaryText)
        }
        .frame(
            width: EditorCloseIndicatorVisualContract.visualDiameter,
            height: EditorCloseIndicatorVisualContract.visualDiameter
        )
        .clipShape(Circle())
        .frame(
            width: EditorCloseIndicatorVisualContract.hitTargetSize,
            height: EditorCloseIndicatorVisualContract.hitTargetSize
        )
    }
}

/// Full-screen presentation owns a separate original-resolution AVPlayer while
/// the editor's seek-optimized player stays paused underneath. On dismissal it
/// returns one exact project frame and the final play/pause state to the editor.
struct VideoPlayerFullscreenPlaybackView: View {
    let player: AVPlayer
    let videoState: VideoPresentationState
    let sourcePresentationSize: CGSize
    let videoCanvasDisplaySettings: VideoCanvasDisplaySettings
    let startsPlaying: Bool
    let subtitleFrameIndex: FrameClockSegmentIndex?
    let fallbackActiveSubtitleText: String
    let fallbackActiveSubtitleSegment: SubtitleSegment?
    let subtitleStyleSettings: SubtitleStyleSettings
    let isPremiumActive: Bool
    let playTimePublisher: PassthroughSubject<
        (currentTime: TimeInterval, currentFrame: Int),
        Never
    >
    let onRestoreEditorPlayback: (_ frame: Int, _ resumesPlayback: Bool) -> Void
    let onDismiss: () -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var currentFrame = 0
    @State private var fullscreenIsPlaying = false
    @State private var seekFrame = 0.0
    @State private var isSeeking = false
    @State private var resumesAfterSeek = false

    private var activeSubtitleSegment: SubtitleSegment? {
        guard let projection = subtitleFrameIndex?.activeSegmentProjection(
            currentFrame: currentFrame
        ) else {
            return fallbackActiveSubtitleSegment
        }
        return projection.segment.isGap ? nil : projection.segment
    }

    private var activeSubtitleText: String {
        guard let activeSubtitleSegment else { return fallbackActiveSubtitleText }
        return SubtitleLineDisplayPolicy.activeSubtitleText(for: activeSubtitleSegment)
    }

    var body: some View {
        GeometryReader { proxy in
            let containerRect = CGRect(origin: .zero, size: proxy.size)
            let videoRect = VideoCanvasDisplayLayout.guideRect(
                sourceSize: sourcePresentationSize,
                containerRect: containerRect,
                settings: videoCanvasDisplaySettings
            )
            ZStack {
                Color.black.ignoresSafeArea()

                StandaloneLightweightVideoPlayerView(
                    player: player,
                    displaySettings: videoCanvasDisplaySettings
                )
                .frame(width: videoRect.width, height: videoRect.height)
                .position(x: videoRect.midX, y: videoRect.midY)
                .clipped()

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: toggleFullscreenPlayback)

                VideoPlayerLocalizedSubtitleOverlay(
                    sourceName: videoState.sourceName,
                    isPlaying: fullscreenIsPlaying,
                    videoContentRect: videoRect,
                    fullscreenReferenceVideoContentWidth: videoRect.width,
                    activeSubtitleText: activeSubtitleText,
                    activeSubtitleSegment: activeSubtitleSegment,
                    subtitleStyleSettings: subtitleStyleSettings,
                    sourcePresentationSize: sourcePresentationSize,
                    compact: proxy.size.width < 760,
                    isPremiumActive: isPremiumActive,
                    currentProjectFrame: currentFrame,
                    fps: videoState.normalizedFPS,
                    playTimePublisher: playTimePublisher,
                    allowsAvatarEditing: false,
                    onAvatarInteractionBegan: {},
                    onAvatarEdit: { _, _, _, _ in }
                )
                .allowsHitTesting(false)

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    VideoTransportButton(
                        title: fullscreenIsPlaying ? "||" : "▶",
                        symbolName: fullscreenIsPlaying
                            ? "pause.fill"
                            : "play.fill",
                        accessibilityID:
                            "button.video_panel.fullscreen_play_pause",
                        isEnabled: videoState.totalFrames > 0,
                        accentColor:
                            editorInterfaceSettings.palette.primaryActionFill,
                        filledAccentInkColor:
                            editorInterfaceSettings.palette.primaryActionInk,
                        showsAccent: true,
                        fillsAccentBackground: true,
                        size: TaptionControlMetrics.minimumTouchTargetHeight,
                        iconFontSize: 18,
                        iconScale: 0.70,
                        action: toggleFullscreenPlayback
                    )
                    .accessibilityLabel(
                        appUILocalization.text(
                            key: fullscreenIsPlaying
                                ? "pauseTitle"
                                : "playTitle",
                            source: fullscreenIsPlaying ? "Pause" : "Play"
                        )
                    )

                    Slider(
                        value: $seekFrame,
                        in: 0...Double(max(1, videoState.totalFrames - 1)),
                        step: 1,
                        onEditingChanged: handleSeekEditingChanged
                    )
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityIdentifier(
                        "slider.video_panel.fullscreen_seek"
                    )
                    .onChange(of: seekFrame) { _, frame in
                        guard isSeeking else { return }
                        seekFullscreen(to: Int(frame.rounded()))
                    }

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .frame(
                                width: TaptionControlMetrics.minimumTouchTargetHeight,
                                height: TaptionControlMetrics.minimumTouchTargetHeight
                            )
                            .background(
                                editorInterfaceSettings.palette.panelBackground.opacity(0.92)
                            )
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        appUILocalization.text(AppUIStrings.videoPanelExitFullscreenTitle)
                    )
                    .accessibilityIdentifier("button.video_panel.exit_fullscreen")
                }
                .padding(
                    .horizontal,
                    TaptionControlMetrics.textButtonHorizontalPadding
                )
                .padding(.vertical, TaptionDesignMetrics.compactSpacing)
                .background(
                    editorInterfaceSettings.palette.panelBackground.opacity(0.92)
                )
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.horizontal, max(64, proxy.safeAreaInsets.leading + 52))
                .padding(.bottom, max(16, proxy.safeAreaInsets.bottom + 8))
            }
        }
        .background(Color.black)
        .ignoresSafeArea()
        .onAppear {
            currentFrame = videoState.currentFrame
            seekFrame = Double(currentFrame)
            fullscreenIsPlaying = startsPlaying
            if startsPlaying {
                player.play()
            } else {
                player.pause()
            }
            publishFullscreenPosition()
        }
        .onReceive(
            Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()
        ) { _ in
            guard !isSeeking else { return }
            let observedFrame = FrameClockSync.clampedFrame(
                FrameClockSync.frame(
                    for: player.currentTime(),
                    fps: videoState.normalizedFPS
                ),
                totalFrames: max(1, videoState.totalFrames)
            )
            if observedFrame != currentFrame {
                currentFrame = observedFrame
                seekFrame = Double(observedFrame)
                publishFullscreenPosition()
            }
            let observedPlaying = player.timeControlStatus == .playing
            if observedPlaying != fullscreenIsPlaying {
                fullscreenIsPlaying = observedPlaying
            }
        }
        .onDisappear {
            let finalFrame = FrameClockSync.clampedFrame(
                currentFrame,
                totalFrames: max(1, videoState.totalFrames)
            )
            let resumesPlayback = fullscreenIsPlaying
            player.pause()
            onRestoreEditorPlayback(finalFrame, resumesPlayback)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("view.video_panel.fullscreen")
        .accessibilityValue(
            "\(Int(sourcePresentationSize.width.rounded()))x\(Int(sourcePresentationSize.height.rounded()))"
        )
    }

    private func toggleFullscreenPlayback() {
        if fullscreenIsPlaying {
            player.pause()
            fullscreenIsPlaying = false
        } else {
            player.play()
            fullscreenIsPlaying = true
        }
    }

    private func publishFullscreenPosition() {
        playTimePublisher.send((
            currentTime: FrameClockSync.time(
                for: currentFrame,
                fps: videoState.normalizedFPS
            ),
            currentFrame: currentFrame
        ))
    }

    private func handleSeekEditingChanged(_ editing: Bool) {
        if editing {
            resumesAfterSeek = fullscreenIsPlaying
            isSeeking = true
            player.pause()
            fullscreenIsPlaying = false
            return
        }
        seekFullscreen(to: Int(seekFrame.rounded()))
        isSeeking = false
        if resumesAfterSeek {
            player.play()
            fullscreenIsPlaying = true
        }
        resumesAfterSeek = false
    }

    private func seekFullscreen(to requestedFrame: Int) {
        let frame = FrameClockSync.clampedFrame(
            requestedFrame,
            totalFrames: max(1, videoState.totalFrames)
        )
        currentFrame = frame
        seekFrame = Double(frame)
        player.seek(
            to: CMTime(
                seconds: FrameClockSync.time(
                    for: frame,
                    fps: videoState.normalizedFPS
                ),
                preferredTimescale: 60_000
            ),
            toleranceBefore: .zero,
            toleranceAfter: .zero
        )
        publishFullscreenPosition()
    }
}

struct VideoPlayerLocalizedSubtitleOverlay: View {
    let sourceName: String
    let isPlaying: Bool
    let videoContentRect: CGRect
    /// Fullscreen video-content width in the active scene. The normal editor
    /// supplies its scene width; fullscreen supplies its own content width.
    let fullscreenReferenceVideoContentWidth: CGFloat
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let subtitleStyleSettings: SubtitleStyleSettings
    let sourcePresentationSize: CGSize
    let compact: Bool
    let isPremiumActive: Bool
    let currentProjectFrame: Int
    let fps: Double
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let allowsAvatarEditing: Bool
    let onAvatarInteractionBegan: () -> Void
    let onAvatarEdit: (
        _ segmentID: UUID,
        _ choice: SpeakerAvatarEditChoice,
        _ scope: SpeakerAvatarEditScope,
        _ lineIndex: Int
    ) -> Void

    @State private var localizedActiveSubtitlePresentation:
        LocalizedActiveSubtitlePresentation?
    @State private var localizedProjectFrame: Int?
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect
    @Environment(\.subtitleEmphasis) private var subtitleEmphasis

    var body: some View {
        let displayedActiveSubtitleSegment =
            localizedActiveSubtitlePresentation != nil
            ? localizedActiveSubtitlePresentation?.segment
            : activeSubtitleSegment
        let displayedProjectFrame = localizedProjectFrame ?? currentProjectFrame
        // TYPEFX1128 (owner 2026-11-28): the preview shows the typing state for
        // this frame again, the same state the burned-in export draws. 375 had
        // made the preview plain.
        let displayedActiveSubtitleText = SubtitleTypingEffectPresentation.displayedText(
            localizedActiveSubtitlePresentation?.text ?? activeSubtitleText,
            of: displayedActiveSubtitleSegment,
            atFrame: displayedProjectFrame,
            fps: fps,
            settings: subtitleTypingEffect
        )

        Group {
            if !displayedActiveSubtitleText.isEmpty,
               videoContentRect.width > 0,
               videoContentRect.height > 0 {
                RasterizedVideoSubtitleOverlayView(
                    videoContentRect: videoContentRect,
                    sourceVideoSize: sourcePresentationSize,
                    fullscreenReferenceVideoWidth: fullscreenReferenceVideoContentWidth,
                    text: displayedActiveSubtitleText,
                    segment: displayedActiveSubtitleSegment,
                    settings: subtitleStyleSettings,
                    compact: compact,
                    isPremiumActive: isPremiumActive,
                    projectFrame: displayedProjectFrame,
                    fps: fps,
                    emphasis: SubtitleEmphasisPresentation.spans(
                        subtitleEmphasis,
                        for: displayedActiveSubtitleSegment,
                        typingEffect: subtitleTypingEffect
                    ),
                    allowsAvatarEditing: allowsAvatarEditing,
                    onAvatarInteractionBegan: onAvatarInteractionBegan,
                    onAvatarEdit: onAvatarEdit
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("video_player.active_subtitle")
        .accessibilityLabel(displayedActiveSubtitleText)
        .accessibilityHidden(displayedActiveSubtitleText.isEmpty)
        .onReceive(PlaybackActiveSubtitleVisualTransactionBus.publisher) { transaction in
            guard transaction.sourceName == sourceName else { return }
            #if DEBUG
            guard !ActiveSubtitleVisualTransactionDebugPolicy.skips(
                .videoOverlay,
                transaction: transaction
            ) else { return }
            #endif
            if transaction.presentationSource == .playback {
                guard isPlaying else { return }
            }
            let presentation = LocalizedActiveSubtitlePresentation(
                text: transaction.activeSubtitleText,
                segment: transaction.activeSubtitleSegment
            )
            if localizedActiveSubtitlePresentation != presentation {
                localizedActiveSubtitlePresentation = presentation
            }
        }
        .onReceive(playTimePublisher) { position in
            if localizedProjectFrame != position.currentFrame {
                localizedProjectFrame = position.currentFrame
            }
        }
        .onChange(of: sourceName) { _, _ in
            resetLocalizedActiveSubtitle()
            localizedProjectFrame = nil
        }
        .onChange(of: activeSubtitleSegment) { _, updatedSegment in
            // A cue-scoped avatar/expression edit keeps the same subtitle ID.
            // If a playback transaction is retaining that cue, refresh its
            // value in place so the manual choice wins immediately instead of
            // leaving the previous automatic animation visible until the next
            // boundary.
            guard localizedActiveSubtitlePresentation != nil else { return }
            guard localizedActiveSubtitlePresentation?.segment?.id
                == updatedSegment?.id else {
                resetLocalizedActiveSubtitle()
                return
            }
            localizedActiveSubtitlePresentation =
                LocalizedActiveSubtitlePresentation(
                    text: activeSubtitleText,
                    segment: updatedSegment
                )
        }
        .onChange(of: isPlaying) { _, isPlaying in
            if !isPlaying {
                resetLocalizedActiveSubtitle()
            }
        }
    }

    private func resetLocalizedActiveSubtitle() {
        localizedActiveSubtitlePresentation = nil
    }
}

private struct LocalizedActiveSubtitlePresentation: Equatable {
    let text: String
    let segment: SubtitleSegment?
}

struct VideoWidgetEditingDismissOverlay: View {
    let isActive: Bool
    let onDismiss: () -> Void

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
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
        let _ = logKeyboardLifecycleFunction()
        let view = TouchView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isAccessibilityElement = false
        updateUIView(view, context: context)
        return view
    }

    func updateUIView(_ uiView: TouchView, context: Context) {
        let _ = logKeyboardLifecycleFunction()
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
        // The touch that OWNS the keyboard-preserving session. Ownership, not
        // the policy, gates the teardown: a rejected palm lifting mid-stroke
        // used to close the session out from under the still-down Pencil and
        // wipe the tap-tolerance state, so the Pencil's eventual lift fired a
        // spurious tap after a long drag.
        private weak var sessionTouch: UITouch?
        private var initialTouchPoint: CGPoint?
        private var didExceedTapMovementTolerance = false

        // Tap-only, so a rejected palm costs nothing here — while a palm that is
        // let through steals the origin this tap is measured from.
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            let _ = logKeyboardLifecycleFunction()
            PencilInputPolicy.noteTouches(touches)
            // Owner (07-18): floating keyboard nav is a navigation surface —
            // fingers always work here.
            super.touchesBegan(touches, with: event)
            if sessionTouch == nil, initialTouchPoint != nil {
                // The weak owner was reclaimed without our ended/cancelled
                // running (defensive): close the stale session before a new
                // one may begin, so onTouchBegan/onTouchEnded stay paired.
                endSessionIfNeeded()
            }
            guard sessionTouch == nil,
                  let admitted = touches.first else { return }
            // Review B7: under v2 this tap COMMITS AND EXITS the editing
            // session — a palm brush must not do that while the pencil is
            // live. Session bookkeeping stays; only the destructive action
            // is gated (checked again at lift via the stored touch).
            if PencilInputPolicy.shouldIgnore(admitted) {
                return
            }
            sessionTouch = admitted
            initialTouchPoint = admitted.location(in: self)
            didExceedTapMovementTolerance = false
            onTouchBegan()
        }

        // A palm sliding across the panel must not spend the Pencil's movement
        // tolerance and turn its tap into a drag — only the session owner's
        // movement counts.
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            super.touchesMoved(touches, with: event)
            guard let sessionTouch, touches.contains(sessionTouch),
                  let initialTouchPoint else { return }
            let currentPoint = sessionTouch.location(in: self)
            let distance = hypot(
                currentPoint.x - initialTouchPoint.x,
                currentPoint.y - initialTouchPoint.y
            )
            if distance > Self.tapMovementTolerance {
                didExceedTapMovementTolerance = true
            }
        }

        // Only the session owner's lift is a tap candidate and only it closes
        // the session. Ownership is decided once at .began (tracked-ness), so
        // the policy arming mid-gesture cannot strand the session open, and a
        // palm's lift cannot close someone else's.
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            let _ = logKeyboardLifecycleFunction()
            super.touchesEnded(touches, with: event)
            guard let sessionTouch, touches.contains(sessionTouch) else { return }
            if !didExceedTapMovementTolerance {
                onTap()
            }
            endSessionIfNeeded()
        }

        // System cancellation (gesture takeover, incoming call, etc.) routes the
        // most easily-mistaken touches through here, so this is the last path that
        // may refuse to clean up — but still only for the owning touch.
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            let _ = logKeyboardLifecycleFunction()
            super.touchesCancelled(touches, with: event)
            guard let sessionTouch, touches.contains(sessionTouch) else { return }
            endSessionIfNeeded()
        }

        override func removeFromSuperview() {
            let _ = logKeyboardLifecycleFunction()
            endSessionIfNeeded()
            super.removeFromSuperview()
        }

        private func endSessionIfNeeded() {
            let _ = logKeyboardLifecycleFunction()
            guard sessionTouch != nil || initialTouchPoint != nil else { return }
            sessionTouch = nil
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

struct VideoCanvasControlsMenuView: View {
    let settings: VideoCanvasDisplaySettings
    let onUpdate: (VideoCanvasDisplaySettings) -> Void
    var onPreview: ((VideoCanvasDisplaySettings) -> Void)? = nil
    var onCommit: ((VideoCanvasDisplaySettings) -> Void)? = nil
    let onApplyAll: (VideoCanvasDisplaySettings) -> Void
    // Owner: tapping the custom preset enters on-video adjust mode directly.
    var onRequestCanvasAdjustMode: () -> Void = {}
    var compact = false
    var availableHeight: CGFloat = 560
    var availableWidth: CGFloat = 360
    var sourceSize: CGSize = .zero
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Binding var isPresented: Bool
    @State private var isCanvasSizeEditorPresented = false
    /// The scrollable section stack's own laid-out height. The card is sized to
    /// it (clamped by the canvas), so every row — including the last Fit Method
    /// row — is visible instead of falling below a fixed maximum height.
    @State private var measuredContentHeight: CGFloat = 0
    @State private var customWidthText = ""
    @State private var customHeightText = ""
    @State private var customAspectWidthText = ""
    @State private var customAspectHeightText = ""
    @State private var resolutionSliderValue = 0.0
    @State private var aspectSliderValue = 0.0
    @State private var fitSliderValue = 0.0
    @State private var isResolutionSliderEditing = false
    @State private var isAspectSliderEditing = false
    @State private var isFitSliderEditing = false
    @State private var sliderInteractionGeneration = 0

    var body: some View {
        // The popup must participate in layout while it is open. Rendering it
        // as an overlay on the 22/24pt Canvas button made the card visible
        // outside the button's hit-test bounds, so every control looked live
        // but the underlying slider/button never received the touch.
        VStack(alignment: .leading, spacing: popoverSpacing) {
            canvasButton
            if isPresented {
                canvasSettingsPopover
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .background {
            if isPresented {
                interactionFrameReporter
            }
        }
        .animation(.easeOut(duration: 0.12), value: isPresented)
        .allowsHitTesting(true)
        .zIndex(isPresented ? 10_000 : 1)
    }

    private var popoverSpacing: CGFloat {
        VideoCanvasControlsPopoverLayoutPolicy.spacing(compact: compact)
    }

    private var resolvedPopoverWidth: CGFloat {
        resolvedPopoverSize.width
    }

    private var resolvedPopoverHeight: CGFloat {
        resolvedPopoverSize.height
    }

    private var resolvedPopoverSize: CGSize {
        VideoCanvasControlsPopoverLayoutPolicy.size(
            availableWidth: availableWidth,
            availableHeight: availableHeight,
            compact: compact,
            preferredContentHeight: preferredCardHeight
        )
    }

    private var preferredCardHeight: CGFloat {
        guard measuredContentHeight > 0 else { return 0 }
        return measuredContentHeight
            + VideoCanvasControlsPopoverLayoutPolicy.footerHeight(compact: compact)
    }

    private var interactionFrameReporter: some View {
        GeometryReader { proxy in
            Color.clear.preference(
                key: VideoCanvasControlsInteractionFramePreferenceKey.self,
                value: proxy.frame(in: .named(EditorCanvasRootCoordinateSpace.name))
            )
        }
    }

    private var canvasButton: some View {
        Button(action: togglePresented) {
            HStack(spacing: compact ? 4 : 6) {
                Image(systemName: "rectangle.inset.filled")
                    .font(.system(size: compact ? 12 : 13, weight: .bold))
                Text(appUILocalization.text(AppUIStrings.videoCanvasMenuTitle))
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.96))
            .padding(.horizontal, compact ? 8 : 10)
            .frame(
                height: VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(
                    compact: compact
                )
            )
            .background(editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.50))
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
                    .stroke(
                        editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 1),
                        lineWidth: 1
                    )
            )
            // The visual and layout frame both stay inside the 32pt rail so
            // Canvas and Adjust share one exact baseline.
            .frame(
                height: VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(
                    compact: compact
                ),
                alignment: .leading
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(localizedSummaryText)
        .accessibilityIdentifier("button.video.canvas_settings")
        .allowsHitTesting(true)
        .zIndex(1)
    }

    private var canvasSettingsPopover: some View {
        VStack(spacing: 0) {
            canvasSettingsScrollContent
            canvasSettingsFooter
        }
        .frame(width: resolvedPopoverWidth, height: resolvedPopoverHeight)
        .taptionMainScreenPopupChrome(palette: editorInterfaceSettings.palette)
        .zIndex(10_001)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("card.video.canvas_settings")
    }

    /// Apply All lives in a pinned footer OUTSIDE the scroll content: on the
    /// compact popover it previously sat below the initial viewport
    /// (v289: initial isHittable=false), so the global action is now always
    /// reachable without scrolling.
    private var canvasSettingsFooter: some View {
        HStack {
            Spacer(minLength: 0)

            Button {
                applyAll()
            } label: {
                Text(uiText(AppUIStrings.videoCanvasApplyAllTitle))
                    .font(.system(size: canvasSmallFontSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                    .padding(.horizontal, compact ? 7 : 9)
                    .frame(height: compact ? 26 : 28)
                    .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                    .taptionSoftControlChrome(
                        border: editorInterfaceSettings.palette.chromeOutline(0.16)
                    )
                    .taptionButtonFamilyLayoutNeutralHitTarget(
                        .touchWidgetAction,
                        visibleHeight: compact ? 26 : 28
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.video.canvas_apply_all")
        }
        .padding(.horizontal, compact ? 10 : 12)
        .padding(.vertical, compact ? 8 : 10)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.border)
                .frame(height: 1)
        }
    }

    private var canvasSettingsScrollContent: some View {
        VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                settingsSection(uiText(AppUIStrings.videoCanvasResolutionSectionTitle)) {
                    let interactionGeneration = sliderInteractionGeneration
                    let options = resolutionOptions
                    if !options.isEmpty {
                        Text(resolutionValueText(options: options))
                            .font(.system(size: canvasSmallFontSize, weight: .semibold, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Slider(
                            value: $resolutionSliderValue,
                            in: 0...Double(max(0, options.count - 1)),
                            step: 1
                        ) { editing in
                            guard interactionGeneration == sliderInteractionGeneration else {
                                return
                            }
                            isResolutionSliderEditing = editing
                            if !editing {
                                applyResolutionSlider(options: options, commit: true)
                            }
                        }
                        .tint(editorInterfaceSettings.palette.accentPrimary)
                        .accessibilityLabel(uiText(AppUIStrings.videoCanvasResolutionSectionTitle))
                        .accessibilityIdentifier("slider.video.canvas_resolution")
                        .onChange(of: resolutionSliderValue) { _, _ in
                            guard interactionGeneration == sliderInteractionGeneration else {
                                return
                            }
                            guard isResolutionSliderEditing else { return }
                            applyResolutionSlider(options: options)
                        }
                    }
                }

                settingsSection(uiText(AppUIStrings.videoCanvasAspectSectionTitle)) {
                    let interactionGeneration = sliderInteractionGeneration
                    // Source and Custom stay as explicit choices. The standard
                    // ratios below are a single slider so the menu remains
                    // usable on compact iPad/iPhone layouts.
                    settingsButton(
                        title: uiText(VideoCanvasAspectRatioPreset.source.title),
                        systemImage: rowIcon(settings.aspectRatioPreset == .source)
                    ) {
                        update { $0.aspectRatioPreset = .source }
                    }
                    HStack(spacing: compact ? 6 : 8) {
                        settingsButton(
                            title: uiText(VideoCanvasAspectRatioPreset.custom.title),
                            systemImage: rowIcon(settings.aspectRatioPreset == .custom)
                        ) {
                            update { $0.aspectRatioPreset = .custom }
                            onRequestCanvasAdjustMode()
                        }
                        editButton(action: beginCanvasSizeEditor)
                    }

                    let ratios = standardAspectRatios
                    if !ratios.isEmpty {
                        Text(aspectValueText(ratios: ratios))
                            .font(.system(size: canvasSmallFontSize, weight: .semibold, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Slider(
                            value: $aspectSliderValue,
                            in: 0...Double(max(0, ratios.count - 1)),
                            step: 1
                        ) { editing in
                            guard interactionGeneration == sliderInteractionGeneration else {
                                return
                            }
                            isAspectSliderEditing = editing
                            if !editing {
                                applyAspectSlider(ratios: ratios, commit: true)
                            }
                        }
                        .tint(editorInterfaceSettings.palette.accentPrimary)
                        .accessibilityLabel(uiText(AppUIStrings.videoCanvasAspectSectionTitle))
                        .accessibilityIdentifier("slider.video.canvas_aspect")
                        .onChange(of: aspectSliderValue) { _, _ in
                            guard interactionGeneration == sliderInteractionGeneration else {
                                return
                            }
                            guard isAspectSliderEditing else { return }
                            applyAspectSlider(ratios: ratios)
                        }
                    }

                    if isCanvasSizeEditorPresented {
                        canvasSizeEditor
                    }
                }

                settingsSection(uiText(AppUIStrings.videoCanvasFitSectionTitle)) {
                    let interactionGeneration = sliderInteractionGeneration
                    settingsButton(
                        title: uiText(VideoCanvasFitMethod.custom.title),
                        systemImage: rowIcon(settings.fitMethod == .custom)
                    ) {
                        update { $0.fitMethod = .custom }
                        onRequestCanvasAdjustMode()
                    }

                    let fitMethods = standardFitMethods
                    Text(fitValueText(methods: fitMethods))
                        .font(.system(size: canvasSmallFontSize, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Slider(
                        value: $fitSliderValue,
                        in: 0...Double(max(0, fitMethods.count - 1)),
                        step: 1
                    ) { editing in
                        guard interactionGeneration == sliderInteractionGeneration else {
                            return
                        }
                        isFitSliderEditing = editing
                        if !editing {
                            applyFitSlider(methods: fitMethods, commit: true)
                        }
                    }
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityLabel(uiText(AppUIStrings.videoCanvasFitSectionTitle))
                    .accessibilityIdentifier("slider.video.canvas_fit_method")
                    .onChange(of: fitSliderValue) { _, _ in
                        guard interactionGeneration == sliderInteractionGeneration else {
                            return
                        }
                        guard isFitSliderEditing else { return }
                        applyFitSlider(methods: fitMethods)
                    }

                    // Owner deleted the numeric custom-adjust menu (adjust now
                    // enters directly from the custom preset); Reset survives as
                    // the only way to undo a non-identity adjust from the menu.
                    settingsButton(
                        title: uiText(AppUIStrings.videoCanvasResetTitle),
                        systemImage: "arrow.counterclockwise"
                    ) {
                        resetCanvasPresentation()
                    }
                }
        }
        .padding(compact ? 10 : 12)
        // The Canvas card is content-fitted and all rows are visible at once.
        // Keeping this stack out of a ScrollView gives its sliders and buttons
        // direct ownership of touch, Pencil and trackpad input instead of
        // allowing an ancestor scroll recognizer to cancel their gesture.
        .background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: VideoCanvasControlsContentHeightPreferenceKey.self,
                    value: proxy.size.height
                )
            }
        }
        .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.video.canvas_settings")
        .onPreferenceChange(VideoCanvasControlsContentHeightPreferenceKey.self) { height in
            guard abs(measuredContentHeight - height) > 0.5 else { return }
            measuredContentHeight = height
        }
        .onAppear(perform: syncSliderValues)
        .onChange(of: settings) { _, _ in
            syncSliderValues()
        }
    }

    private var canvasSizeEditor: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Text(uiText(AppUIStrings.videoCanvasCanvasSizeTitle))
                .font(.system(size: canvasSmallFontSize, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))

            HStack(spacing: compact ? 6 : 8) {
                numericField(
                    uiText(AppUIStrings.videoCanvasWidthTitle),
                    accessibilityID: "width",
                    text: $customWidthText
                )
                numericField(
                    uiText(AppUIStrings.videoCanvasHeightTitle),
                    accessibilityID: "height",
                    text: $customHeightText
                )
            }

            HStack(spacing: compact ? 6 : 8) {
                numericField(
                    uiText(AppUIStrings.videoCanvasAspectWidthTitle),
                    accessibilityID: "aspect_width",
                    text: $customAspectWidthText
                )
                numericField(
                    uiText(AppUIStrings.videoCanvasAspectHeightTitle),
                    accessibilityID: "aspect_height",
                    text: $customAspectHeightText
                )
            }

            applyEditorButton(action: applyCanvasSizeEditor)
        }
        .padding(compact ? 7 : 8)
        .background(editorInterfaceSettings.palette.chromeWellSurface(darkBlackWash: 0.26))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
                .stroke(
                    editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 0.9),
                    lineWidth: 1
                )
        )
        .accessibilityIdentifier("panel.video.canvas_size_editor")
    }

    private func settingsSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 5) {
            Text(title)
                .font(.system(size: canvasSmallFontSize, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
    }

    private func settingsButton(
        title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.system(size: compact ? TaptionTypographyMetrics.metadataFontSize : TaptionTypographyMetrics.timecodeFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, compact ? 4 : 5)
    }

    private func editButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(uiText(AppUIStrings.videoCanvasEditTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.compactPreviewFontSize,
                    weight: .bold
                ))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .padding(.horizontal, compact ? 6 : 8)
                .frame(height: compact ? 24 : 26)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.14)
                )
                .taptionButtonFamilyLayoutNeutralHitTarget(
                    .touchWidgetAction,
                    visibleHeight: compact ? 24 : 26
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.video.canvas_edit")
    }

    private func applyEditorButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(uiText(AppUIStrings.videoCanvasApplyTitle))
                .font(.system(size: canvasSmallFontSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .padding(.horizontal, compact ? 8 : 10)
                .frame(height: compact ? 25 : 27)
                .frame(maxWidth: .infinity)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .taptionSoftControlChrome(
                    border: editorInterfaceSettings.palette.chromeOutline(0.16)
                )
                .taptionButtonFamilyLayoutNeutralHitTarget(
                    .touchWidgetAction,
                    visibleHeight: compact ? 25 : 27
                )
        }
        .buttonStyle(.plain)
    }

    private func numericField(
        _ title: String,
        accessibilityID: String,
        text: Binding<String>,
        decimal: Bool = false
    ) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: TaptionTypographyMetrics.compactPreviewFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            TextField(title, text: text)
                .font(.system(size: canvasSmallFontSize, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .textFieldStyle(.plain)
                .taptionTextFieldChrome(
                    palette: editorInterfaceSettings.palette,
                    minHeight: compact ? 24 : 26
                )
                .accessibilityIdentifier("field.video.canvas_\(accessibilityID)")
        }
        .frame(maxWidth: .infinity)
    }

    /// Compact preview family on the compact popover, metadata size otherwise.
    private var canvasSmallFontSize: CGFloat {
        compact
            ? TaptionTypographyMetrics.compactPreviewFontSize
            : TaptionTypographyMetrics.metadataFontSize
    }

    private var resolutionOptions: [VideoCanvasResolutionOption] {
        settings.resolutionOptions(sourceSize: sourceSize)
    }

    private var standardAspectRatios: [VideoCanvasAspectRatioPreset] {
        [.ratio16x9, .ratio9x16, .ratio1x1, .ratio4x3, .ratio21x9]
    }

    private var standardFitMethods: [VideoCanvasFitMethod] {
        [.fit, .fill, .stretch, .actual]
    }

    private func syncSliderValues() {
        syncSliderValues(from: settings)
    }

    private func syncSliderValues(from value: VideoCanvasDisplaySettings) {
        guard !isResolutionSliderEditing,
              !isAspectSliderEditing,
              !isFitSliderEditing else {
            return
        }
        let options = value.resolutionOptions(sourceSize: sourceSize)
        if let index = options.firstIndex(where: { $0.preset == value.resolutionPreset }) {
            resolutionSliderValue = Double(index)
        } else {
            resolutionSliderValue = 0
        }
        if let index = standardAspectRatios.firstIndex(of: value.aspectRatioPreset) {
            aspectSliderValue = Double(index)
        } else {
            aspectSliderValue = 0
        }
        if let index = standardFitMethods.firstIndex(of: value.fitMethod) {
            fitSliderValue = Double(index)
        } else {
            fitSliderValue = 0
        }
    }

    private func resetCanvasPresentation() {
        var next = settings
        next.resetToSourcePresentation()
        // Publish the visible control state in this same button callback. The
        // parent model update arrives afterward and must not be required to
        // make the three sliders look reset.
        sliderInteractionGeneration &+= 1
        isResolutionSliderEditing = false
        isAspectSliderEditing = false
        isFitSliderEditing = false
        syncSliderValues(from: next)
        isCanvasSizeEditorPresented = false
        guard next != settings else { return }
        AutomationLogger.shared.log(
            "video_canvas_settings_updated",
            fields: [
                "compact": .bool(compact),
                "settings": .string(next.summaryText),
                "status": .string("reset")
            ]
        )
        onUpdate(next)
    }

    private func resolutionValueText(options: [VideoCanvasResolutionOption]) -> String {
        let index = min(max(Int(resolutionSliderValue.rounded()), 0), max(0, options.count - 1))
        guard options.indices.contains(index) else {
            return uiText(AppUIStrings.videoCanvasResolutionSourceTitle)
        }
        let option = options[index]
        return "\(uiText(option.preset.title)) · \(option.dimensionsText)"
    }

    private func aspectValueText(ratios: [VideoCanvasAspectRatioPreset]) -> String {
        if settings.aspectRatioPreset == .source {
            return uiText(AppUIStrings.videoCanvasAspectSourceTitle)
        }
        if settings.aspectRatioPreset == .custom {
            return "\(uiText(AppUIStrings.videoCanvasCustomTitle)) · \(settings.customAspectWidth):\(settings.customAspectHeight)"
        }
        let index = min(max(Int(aspectSliderValue.rounded()), 0), max(0, ratios.count - 1))
        guard ratios.indices.contains(index) else {
            return uiText(VideoCanvasAspectRatioPreset.ratio16x9.title)
        }
        return uiText(ratios[index].title)
    }

    private func fitValueText(methods: [VideoCanvasFitMethod]) -> String {
        if settings.fitMethod == .custom {
            return uiText(AppUIStrings.videoCanvasCustomTitle)
        }
        let index = min(max(Int(fitSliderValue.rounded()), 0), max(0, methods.count - 1))
        guard methods.indices.contains(index) else {
            return uiText(VideoCanvasFitMethod.fit.title)
        }
        return uiText(methods[index].title)
    }

    private var localizedSummaryText: String {
        [
            uiText(settings.resolutionPreset.title),
            uiText(settings.aspectRatioPreset.title),
            uiText(settings.fitMethod.title)
        ].joined(separator: " / ")
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func applyResolutionSlider(
        options: [VideoCanvasResolutionOption],
        commit: Bool = false
    ) {
        guard options.indices.contains(Int(resolutionSliderValue.rounded())) else { return }
        let selected = options[Int(resolutionSliderValue.rounded())]
        guard commit || selected.preset != settings.resolutionPreset else { return }
        updateWithoutDismiss(commit: commit) { next in
            next.resolutionPreset = selected.preset
            if selected.preset == .custom {
                next.customWidth = max(1, Int(selected.size.width.rounded()))
                next.customHeight = max(1, Int(selected.size.height.rounded()))
            }
        }
    }

    private func applyAspectSlider(
        ratios: [VideoCanvasAspectRatioPreset],
        commit: Bool = false
    ) {
        guard ratios.indices.contains(Int(aspectSliderValue.rounded())) else { return }
        let selected = ratios[Int(aspectSliderValue.rounded())]
        guard commit || selected != settings.aspectRatioPreset else { return }
        updateWithoutDismiss(commit: commit) { $0.aspectRatioPreset = selected }
    }

    private func applyFitSlider(
        methods: [VideoCanvasFitMethod],
        commit: Bool = false
    ) {
        guard methods.indices.contains(Int(fitSliderValue.rounded())) else { return }
        let selected = methods[Int(fitSliderValue.rounded())]
        guard commit || selected != settings.fitMethod else { return }
        updateWithoutDismiss(commit: commit) { $0.fitMethod = selected }
    }

    private func update(_ mutate: (inout VideoCanvasDisplaySettings) -> Void) {
        var next = settings
        mutate(&next)
        isPresented = false
        isCanvasSizeEditorPresented = false
        AutomationLogger.shared.log(
            "video_canvas_settings_updated",
            fields: [
                "compact": .bool(compact),
                "settings": .string(next.summaryText),
                "status": .string("selected")
            ]
        )
        onUpdate(next)
    }

    private func updateWithoutDismiss(
        commit: Bool = false,
        _ mutate: (inout VideoCanvasDisplaySettings) -> Void
    ) {
        var next = settings
        mutate(&next)
        guard commit || next != settings else { return }
        AutomationLogger.shared.log(
            "video_canvas_settings_updated",
            fields: [
                "compact": .bool(compact),
                "settings": .string(next.summaryText),
                "status": .string("slider")
            ]
        )
        if commit {
            (onCommit ?? onUpdate)(next)
        } else {
            (onPreview ?? onUpdate)(next)
        }
    }

    private func applyAll() {
        isPresented = false
        AutomationLogger.shared.log(
            "video_canvas_settings_apply_all_requested",
            fields: [
                "compact": .bool(compact),
                "settings": .string(settings.summaryText),
                "status": .string("selected")
            ]
        )
        onApplyAll(settings)
    }

    private func togglePresented() {
        isPresented.toggle()
        if !isPresented {
            isCanvasSizeEditorPresented = false
            }
        AutomationLogger.shared.log(
            "video_canvas_settings_presented",
            fields: [
                "compact": .bool(compact),
                "settings": .string(settings.summaryText),
                "status": .string(isPresented ? "opened" : "closed")
            ]
        )
    }

    private func rowIcon(_ selected: Bool) -> String {
        selected ? "checkmark" : "circle"
    }

    private func beginCanvasSizeEditor() {
        customWidthText = "\(settings.customWidth)"
        customHeightText = "\(settings.customHeight)"
        customAspectWidthText = "\(settings.customAspectWidth)"
        customAspectHeightText = "\(settings.customAspectHeight)"
        isCanvasSizeEditorPresented.toggle()
    }

    private func applyCanvasSizeEditor() {
        let nextWidth = parsedInt(customWidthText, defaultValue: settings.customWidth)
        let nextHeight = parsedInt(customHeightText, defaultValue: settings.customHeight)
        let nextAspectWidth = parsedInt(customAspectWidthText, defaultValue: settings.customAspectWidth)
        let nextAspectHeight = parsedInt(customAspectHeightText, defaultValue: settings.customAspectHeight)
        update {
            $0.resolutionPreset = .custom
            $0.aspectRatioPreset = .custom
            $0.customWidth = nextWidth
            $0.customHeight = nextHeight
            $0.customAspectWidth = nextAspectWidth
            $0.customAspectHeight = nextAspectHeight
        }
    }

    private func parsedInt(_ text: String, defaultValue: Int) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return max(1, Int(trimmed) ?? defaultValue)
    }
}

/// Leaf badge that owns the per-frame playback subscription so only this
/// small view re-evaluates on playback ticks, not the whole video panel.
struct LivePlaybackPositionBadge: View {
    let videoState: VideoPresentationState
    let playTimePublisher: PassthroughSubject<(currentTime: TimeInterval, currentFrame: Int), Never>
    let isPlaying: Bool
    var compact = false
    let onRequestFrameJump: () -> Void
    @State private var livePlaybackPosition: (currentTime: TimeInterval, currentFrame: Int)?

    var body: some View {
        let positionState = playbackPositionState
        Button(action: onRequestFrameJump) {
            PlaybackPositionBadgeView(
                timeText: positionState.timeText,
                frameText: positionState.frameText,
                compact: compact
            )
        }
        .buttonStyle(.plain)
        .onReceive(playTimePublisher) { position in
            livePlaybackPosition = position
        }
        .onChange(of: videoState.currentFrame) { _, _ in
            if !isPlaying {
                livePlaybackPosition = nil
            }
        }
        .onChange(of: videoState.sourceName) { _, _ in
            livePlaybackPosition = nil
        }
    }

    private var playbackPositionState: VideoPresentationState {
        guard let livePlaybackPosition else { return videoState }
        var state = videoState
        state.currentTime = livePlaybackPosition.currentTime
        state.currentFrame = max(0, livePlaybackPosition.currentFrame)
        return state
    }
}

struct PlaybackPositionBadgeView: View {
    let timeText: String
    let frameText: String
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        // Owner B6a (07-18): the badge background hugs the text footprint. The
        // previous fixed 82/98 × 30 top-leading box left excess dark padding to
        // the right and bottom of the numerals; sizing to content removes it.
        VStack(alignment: .leading, spacing: 1) {
            Text(timeText)
                .font(.system(size: fontSize, weight: .bold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.92))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("label.video.time")

            Text(frameText)
                .font(.system(size: fontSize, weight: .heavy, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("label.video.frame")
        }
        .padding(.horizontal, TaptionDesignMetrics.tightSpacing)
        .padding(.vertical, 3)
        .fixedSize()
        .background(editorInterfaceSettings.palette.badgeBackground.opacity(0.96))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.microCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.microCornerRadius,
                style: .continuous
            )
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
    // Owner: the label shows the project name, not the media source label
    // (a multiclip source label is literally "N clips"). Empty falls back to
    // the source-name policy text.
    var projectDisplayName: String = ""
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

                if !resolvedTitleText.isEmpty {
                    Text(resolvedTitleText)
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
            .padding(.vertical, 1)
            .background(Color.clear)
            .frame(maxWidth: .infinity, alignment: .trailing)
            // UIUX022A01 S1: the rail is `maxWidth: .infinity` but its text hugs
            // the trailing edge, so SwiftUI hit-tested only the glyphs and the
            // rest of the rail was dead — a centre tap on the 524 pt rail opened
            // no popup (measured on iPad: right-edge tap passed, centre failed).
            // Declaring the content shape *inside* the button label is what
            // Button hit-testing actually reads; the identical modifier applied
            // outside the label did not widen the hit region.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isVideoLoaded)
        // Decision (2026-10-24, Q1 = B): the video info rail gets the canonical
        // 44 pt touch target, while the close-indicator / speaker-filter rail
        // keeps its 28 pt chrome height so the top-row visual alignment contract
        // is preserved. This rail previously borrowed
        // `EditorCloseIndicatorVisualContract.hitTargetSize` (28), which is a
        // chrome-alignment constant, not a touch-target one.
        .frame(
            maxWidth: .infinity,
            minHeight: TaptionControlMetrics.minimumTouchTargetHeight,
            maxHeight: TaptionControlMetrics.minimumTouchTargetHeight,
            alignment: .trailing
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(uiText(AppUIStrings.videoInfoTitle))
        .accessibilityIdentifier("button.video.info")
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private var resolvedTitleText: String {
        let trimmedProject = projectDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedProject.isEmpty ? displayContent.sourceNameText : trimmedProject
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
