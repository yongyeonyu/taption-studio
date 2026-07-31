import Combine
import SwiftUI
import UIKit

nonisolated enum EditorCanvasRootCoordinateSpace {
    static let name = "taption.editor.canvas.root"
}

extension Notification.Name {
    static let taptionDismissVideoCanvasControls = Notification.Name(
        "com.taption.app.dismiss-video-canvas-controls"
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
    static func buttonHeight(compact: Bool) -> CGFloat {
        compact ? 22 : 24
    }

    static func spacing(compact: Bool) -> CGFloat {
        compact ? 6 : 8
    }

    static func size(
        availableWidth: CGFloat,
        availableHeight: CGFloat,
        compact: Bool
    ) -> CGSize {
        let horizontalInset: CGFloat = compact ? 16 : 20
        let bottomInset: CGFloat = compact ? 6 : 8
        let maximumWidth: CGFloat = compact ? 278 : 326
        let maximumHeight: CGFloat = compact ? 430 : 510
        let width = min(maximumWidth, max(1, availableWidth - horizontalInset))
        let height = min(
            maximumHeight,
            max(
                1,
                availableHeight
                    - buttonHeight(compact: compact)
                    - spacing(compact: compact)
                    - bottomInset
            )
        )
        return CGSize(width: width, height: height)
    }
}

nonisolated enum EditorCloseIndicatorVisualContract {
    // Owner: rail controls must not exceed the 32pt top menu bar.
    static let hitTargetSize: CGFloat = 28
    static let redDimDiameter: CGFloat = 24
    static let redDimOpacity = 0.50
    static let symbolSize: CGFloat = 13
    static let drawsOuterBorder = false
}

struct EditorCloseIndicatorView: View {
    let palette: EditorChromePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.surfaceRecessed.opacity(0.92))
            Circle()
                .fill(palette.destructiveAccent.opacity(EditorCloseIndicatorVisualContract.redDimOpacity))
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
    }
}

struct VideoPlayerLocalizedSubtitleOverlay: View {
    let sourceName: String
    let isPlaying: Bool
    let videoContentRect: CGRect
    let activeSubtitleText: String
    let activeSubtitleSegment: SubtitleSegment?
    let subtitleStyleSettings: SubtitleStyleSettings
    let sourcePresentationSize: CGSize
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
                RasterizedVideoSubtitleOverlayView(
                    videoContentRect: videoContentRect,
                    sourceVideoSize: sourcePresentationSize,
                    text: displayedActiveSubtitleText,
                    segment: displayedActiveSubtitleSegment,
                    settings: subtitleStyleSettings,
                    compact: compact,
                    isPremiumActive: isPremiumActive
                )
                .allowsHitTesting(false)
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
            if transaction.presentationSource.isTimelineScrub, transaction.isFinal {
                resetLocalizedActiveSubtitle()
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
    let onApplyAll: (VideoCanvasDisplaySettings) -> Void
    // Owner: tapping the custom preset enters on-video adjust mode directly.
    var onRequestCanvasAdjustMode: () -> Void = {}
    var compact = false
    var availableHeight: CGFloat = 560
    var availableWidth: CGFloat = 360
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Binding var isPresented: Bool
    @State private var isCanvasSizeEditorPresented = false
    @State private var customWidthText = ""
    @State private var customHeightText = ""
    @State private var customAspectWidthText = ""
    @State private var customAspectHeightText = ""

    var body: some View {
        canvasButton
            // Keep the menu button's layout footprint inside the 22/24pt top
            // rail. The old VStack grew to the popover's full 430/510pt height;
            // its parent HStack then vertically centered that tall child and
            // pushed the button/popover above the screen. The overlay anchors
            // the popover immediately below the button without changing the
            // rail's measured height.
            .overlay(alignment: .topLeading) {
                if isPresented {
                    canvasSettingsPopover
                        .offset(y: canvasButtonHeight + popoverSpacing)
                        .transition(.opacity)
                        .zIndex(1)
                        .background(interactionFrameReporter)
                }
            }
            .background {
                if isPresented {
                    interactionFrameReporter
                }
            }
            .animation(.easeOut(duration: 0.12), value: isPresented)
            .allowsHitTesting(true)
            .contentShape(Rectangle())
            .zIndex(isPresented ? 10_000 : 1)
    }

    private var canvasButtonHeight: CGFloat {
        VideoCanvasControlsPopoverLayoutPolicy.buttonHeight(compact: compact)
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
            compact: compact
        )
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
                Text(AppUIStrings.videoCanvasMenuTitle)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.96))
            .padding(.horizontal, compact ? 8 : 10)
            .frame(height: compact ? 22 : 24)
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
            .frame(height: compact ? 22 : 24, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(settings.summaryText)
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
        .background(editorInterfaceSettings.palette.panelBackground)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
        )
        .overlay(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                style: .continuous
            )
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .shadow(
            color: editorInterfaceSettings.palette.floatingCardShadow,
            radius: TaptionDesignMetrics.popupShadowRadius,
            x: 0,
            y: TaptionDesignMetrics.popupShadowOffsetY
        )
        .zIndex(10_001)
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
                Text(AppUIStrings.videoCanvasApplyAllTitle)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .padding(.horizontal, compact ? 7 : 9)
                    .frame(height: compact ? 26 : 28)
                    .background(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.18))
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
                            .stroke(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.72), lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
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
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                // Owner O1: the resolution/fps picker is removed — the canvas now
                // fixes automatically to the highest clip resolution and fps
                // (see ContentViewModel.recomputeAutoCanvasResolution). Only the
                // aspect-ratio and fit controls remain user-selectable.
                settingsSection(AppUIStrings.videoCanvasAspectSectionTitle) {
                    ForEach(VideoCanvasAspectRatioPreset.allCases) { preset in
                        if preset == .custom {
                            HStack(spacing: compact ? 6 : 8) {
                                settingsButton(
                                    title: preset.title,
                                    systemImage: rowIcon(preset == settings.aspectRatioPreset)
                                ) {
                                    update { $0.aspectRatioPreset = preset }
                                    onRequestCanvasAdjustMode()
                                }
                                editButton(action: beginCanvasSizeEditor)
                            }
                        } else {
                            settingsButton(
                                title: preset.title,
                                systemImage: rowIcon(preset == settings.aspectRatioPreset)
                            ) {
                                update { $0.aspectRatioPreset = preset }
                            }
                        }
                    }

                    if isCanvasSizeEditorPresented {
                        canvasSizeEditor
                    }
                }

                settingsSection(AppUIStrings.videoCanvasFitSectionTitle) {
                    ForEach(VideoCanvasFitMethod.allCases) { method in
                        settingsButton(
                            title: method.title,
                            systemImage: rowIcon(method == settings.fitMethod)
                        ) {
                            update { $0.fitMethod = method }
                        }
                    }

                    // Owner deleted the numeric custom-adjust menu (adjust now
                    // enters directly from the custom preset); Reset survives as
                    // the only way to undo a non-identity adjust from the menu.
                    settingsButton(title: AppUIStrings.videoCanvasResetTitle, systemImage: "arrow.counterclockwise") {
                        updateCustom { $0.resetCustomAdjust() }
                    }
                }
            }
            .padding(compact ? 10 : 12)
        }
        .background(editorInterfaceSettings.palette.scrollSurface(replacingDark: Color.clear))
        .accessibilityIdentifier("panel.video.canvas_settings")
    }

    private var canvasSizeEditor: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            Text(AppUIStrings.videoCanvasCanvasSizeTitle)
                .font(.system(size: compact ? 10 : 11, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))

            HStack(spacing: compact ? 6 : 8) {
                numericField(AppUIStrings.videoCanvasWidthTitle, text: $customWidthText)
                numericField(AppUIStrings.videoCanvasHeightTitle, text: $customHeightText)
            }

            HStack(spacing: compact ? 6 : 8) {
                numericField(AppUIStrings.videoCanvasAspectWidthTitle, text: $customAspectWidthText)
                numericField(AppUIStrings.videoCanvasAspectHeightTitle, text: $customAspectHeightText)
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
                .font(.system(size: compact ? 10 : 11, weight: .bold))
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
                .font(.system(size: compact ? 11 : 12, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, compact ? 4 : 5)
    }

    private func editButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(AppUIStrings.videoCanvasEditTitle)
                .font(.system(size: compact ? 9 : 10, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, compact ? 6 : 8)
                .frame(height: compact ? 24 : 26)
                .background(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.16))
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
                        .stroke(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.66), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .accessibilityIdentifier("button.video.canvas_edit")
    }

    private func applyEditorButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(AppUIStrings.videoCanvasApplyTitle)
                .font(.system(size: compact ? 10 : 11, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
                .padding(.horizontal, compact ? 8 : 10)
                .frame(height: compact ? 25 : 27)
                .frame(maxWidth: .infinity)
                .background(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.18))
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
                        .stroke(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.72), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
    }

    private func numericField(_ title: String, text: Binding<String>, decimal: Bool = false) -> some View {
        let _ = logKeyboardLifecycleFunction()
        return VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: compact ? 8 : 9, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            TextField(title, text: text)
                .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .textFieldStyle(.plain)
                .padding(.horizontal, 5)
                .frame(height: compact ? 24 : 26)
                .background(editorInterfaceSettings.palette.chromeChipSurface(darkBlackWash: 0.34))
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
                            editorInterfaceSettings.palette.chromeControlBorder(darkBorderWash: 0.86),
                            lineWidth: 1
                        )
                )
                .accessibilityIdentifier("field.video.canvas_\(title.lowercased().replacingOccurrences(of: " ", with: "_"))")
        }
        .frame(maxWidth: .infinity)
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

    private func updateCustom(_ mutate: (inout VideoCanvasDisplaySettings) -> Void) {
        update {
            if $0.fitMethod != .fill {
                $0.fitMethod = .custom
            }
            mutate(&$0)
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
        .padding(.horizontal, 6)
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
        }
        .buttonStyle(.plain)
        .disabled(!isVideoLoaded)
        .frame(
            maxWidth: .infinity,
            minHeight: EditorCloseIndicatorVisualContract.hitTargetSize,
            maxHeight: EditorCloseIndicatorVisualContract.hitTargetSize,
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
