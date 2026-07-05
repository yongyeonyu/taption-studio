import SwiftUI
import UIKit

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

struct VideoPlayerLocalizedSubtitleOverlay: View {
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

struct VideoCanvasControlsMenuView: View {
    let settings: VideoCanvasDisplaySettings
    let onUpdate: (VideoCanvasDisplaySettings) -> Void
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Binding var isPresented: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            canvasButton
            if isPresented {
                canvasSettingsPopover
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .animation(.easeOut(duration: 0.12), value: isPresented)
        .fixedSize(horizontal: true, vertical: true)
        .allowsHitTesting(true)
        .contentShape(Rectangle())
    }

    private var canvasButton: some View {
        Button(action: {}) {
            HStack(spacing: compact ? 4 : 6) {
                Image(systemName: "rectangle.inset.filled")
                    .font(.system(size: compact ? 12 : 13, weight: .bold))
                Text(AppUIStrings.videoCanvasMenuTitle)
                    .font(.system(size: compact ? 10 : 11, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.96))
            .padding(.horizontal, compact ? 8 : 10)
            .frame(height: compact ? 30 : 34)
            .background(Color.black.opacity(0.50))
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
            )
            .frame(minWidth: compact ? 96 : 112, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(TapGesture().onEnded(togglePresented))
        .accessibilityLabel(settings.summaryText)
        .accessibilityIdentifier("button.video.canvas_settings")
        .accessibilityAction(named: Text(AppUIStrings.videoCanvasMenuTitle), togglePresented)
        .allowsHitTesting(true)
        .zIndex(1)
    }

    private var canvasSettingsPopover: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                settingsSection(AppUIStrings.videoCanvasResolutionSectionTitle) {
                    ForEach(VideoCanvasResolutionPreset.allCases) { preset in
                        settingsButton(
                            title: preset.title,
                            systemImage: rowIcon(preset == settings.resolutionPreset)
                        ) {
                            update { $0.resolutionPreset = preset }
                        }
                    }
                }

                settingsSection(AppUIStrings.videoCanvasAspectSectionTitle) {
                    ForEach(VideoCanvasAspectRatioPreset.allCases) { preset in
                        settingsButton(
                            title: preset.title,
                            systemImage: rowIcon(preset == settings.aspectRatioPreset)
                        ) {
                            update { $0.aspectRatioPreset = preset }
                        }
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
                }

                settingsSection(AppUIStrings.videoCanvasCustomAdjustSectionTitle) {
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleUpTitle) \(scaleText(settings.linkedScale + 0.05))",
                        systemImage: "plus.magnifyingglass"
                    ) {
                        updateCustom { $0.linkedScale = VideoCanvasDisplaySettings.clampedScale($0.linkedScale + 0.05) }
                    }
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleDownTitle) \(scaleText(settings.linkedScale - 0.05))",
                        systemImage: "minus.magnifyingglass"
                    ) {
                        updateCustom { $0.linkedScale = VideoCanvasDisplaySettings.clampedScale($0.linkedScale - 0.05) }
                    }
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleXUpTitle) \(scaleText(settings.scaleX + 0.05))",
                        systemImage: "arrow.left.and.right"
                    ) {
                        updateCustom { $0.scaleX = VideoCanvasDisplaySettings.clampedScale($0.scaleX + 0.05) }
                    }
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleXDownTitle) \(scaleText(settings.scaleX - 0.05))",
                        systemImage: "arrow.left.and.right"
                    ) {
                        updateCustom { $0.scaleX = VideoCanvasDisplaySettings.clampedScale($0.scaleX - 0.05) }
                    }
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleYUpTitle) \(scaleText(settings.scaleY + 0.05))",
                        systemImage: "arrow.up.and.down"
                    ) {
                        updateCustom { $0.scaleY = VideoCanvasDisplaySettings.clampedScale($0.scaleY + 0.05) }
                    }
                    settingsButton(
                        title: "\(AppUIStrings.videoCanvasScaleYDownTitle) \(scaleText(settings.scaleY - 0.05))",
                        systemImage: "arrow.up.and.down"
                    ) {
                        updateCustom { $0.scaleY = VideoCanvasDisplaySettings.clampedScale($0.scaleY - 0.05) }
                    }
                    settingsButton(title: AppUIStrings.videoCanvasMoveLeftTitle, systemImage: "arrow.left") {
                        updateCustom { $0.positionX = VideoCanvasDisplaySettings.clampedPosition($0.positionX - 12) }
                    }
                    settingsButton(title: AppUIStrings.videoCanvasMoveRightTitle, systemImage: "arrow.right") {
                        updateCustom { $0.positionX = VideoCanvasDisplaySettings.clampedPosition($0.positionX + 12) }
                    }
                    settingsButton(title: AppUIStrings.videoCanvasMoveUpTitle, systemImage: "arrow.up") {
                        updateCustom { $0.positionY = VideoCanvasDisplaySettings.clampedPosition($0.positionY - 12) }
                    }
                    settingsButton(title: AppUIStrings.videoCanvasMoveDownTitle, systemImage: "arrow.down") {
                        updateCustom { $0.positionY = VideoCanvasDisplaySettings.clampedPosition($0.positionY + 12) }
                    }
                    settingsButton(title: AppUIStrings.videoCanvasResetTitle, systemImage: "arrow.counterclockwise") {
                        updateCustom { $0.resetCustomAdjust() }
                    }
                }
            }
            .padding(compact ? 10 : 12)
        }
        .frame(width: compact ? 250 : 292, height: compact ? 420 : 480)
        .background(editorInterfaceSettings.palette.panelBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .accessibilityIdentifier("panel.video.canvas_settings")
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

    private func update(_ mutate: (inout VideoCanvasDisplaySettings) -> Void) {
        var next = settings
        mutate(&next)
        isPresented = false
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
            $0.fitMethod = .custom
            mutate(&$0)
        }
    }

    private func togglePresented() {
        isPresented.toggle()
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

    private func scaleText(_ value: Double) -> String {
        String(format: "%.2fx", VideoCanvasDisplaySettings.clampedScale(value))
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
            .shadow(
                color: Color.black.opacity(VideoSourceStatusChromePolicy.textShadowOpacity),
                radius: VideoSourceStatusChromePolicy.textShadowRadius,
                x: 0,
                y: VideoSourceStatusChromePolicy.textShadowY
            )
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
