import Combine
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
    let onApplyAll: (VideoCanvasDisplaySettings) -> Void
    var compact = false
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Binding var isPresented: Bool
    @State private var isCanvasSizeEditorPresented = false
    @State private var isCustomAdjustEditorPresented = false
    @State private var customWidthText = ""
    @State private var customHeightText = ""
    @State private var customAspectWidthText = ""
    @State private var customAspectHeightText = ""
    @State private var linkedScaleText = ""
    @State private var scaleXText = ""
    @State private var scaleYText = ""
    @State private var positionXText = ""
    @State private var positionYText = ""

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
        .zIndex(isPresented ? 10_000 : 1)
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
        VStack(spacing: 0) {
            canvasSettingsScrollContent
            canvasSettingsFooter
        }
        .frame(width: compact ? 278 : 326, height: compact ? 430 : 510)
        .background(editorInterfaceSettings.palette.panelBackground)
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
        )
        .accessibilityIdentifier("panel.video.canvas_settings")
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
                    .overlay(
                        RoundedRectangle(cornerRadius: 0)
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
                settingsSection(AppUIStrings.videoCanvasResolutionSectionTitle) {
                    ForEach(VideoCanvasResolutionPreset.menuPresets) { preset in
                        if preset == .custom {
                            HStack(spacing: compact ? 6 : 8) {
                                settingsButton(
                                    title: preset.title,
                                    systemImage: rowIcon(preset == settings.resolutionPreset)
                                ) {
                                    update { $0.resolutionPreset = preset }
                                }
                                editButton(action: beginCanvasSizeEditor)
                            }
                        } else {
                            settingsButton(
                                title: preset.title,
                                systemImage: rowIcon(preset == settings.resolutionPreset)
                            ) {
                                update { $0.resolutionPreset = preset }
                            }
                        }
                    }
                }

                settingsSection(AppUIStrings.videoCanvasAspectSectionTitle) {
                    ForEach(VideoCanvasAspectRatioPreset.allCases) { preset in
                        if preset == .custom {
                            HStack(spacing: compact ? 6 : 8) {
                                settingsButton(
                                    title: preset.title,
                                    systemImage: rowIcon(preset == settings.aspectRatioPreset)
                                ) {
                                    update { $0.aspectRatioPreset = preset }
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
                }

                settingsSection(AppUIStrings.videoCanvasCustomAdjustSectionTitle) {
                    HStack(alignment: .center, spacing: compact ? 8 : 10) {
                        Text(customAdjustSummaryText)
                            .font(.system(size: compact ? 10 : 11, weight: .semibold, design: .monospaced))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText.opacity(0.86))
                            .lineLimit(2)
                            .minimumScaleFactor(0.78)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        editButton(action: beginCustomAdjustEditor)
                    }

                    if isCustomAdjustEditorPresented {
                        customAdjustEditor
                    }

                    settingsButton(title: AppUIStrings.videoCanvasResetTitle, systemImage: "arrow.counterclockwise") {
                        updateCustom { $0.resetCustomAdjust() }
                    }
                }
            }
            .padding(compact ? 10 : 12)
        }
    }

    private var customAdjustSummaryText: String {
        let xText = offsetText(settings.positionX)
        let yText = offsetText(settings.positionY)
        return "Scale \(scaleText(settings.linkedScale)) / X \(xText) / Y \(yText)"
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
        .background(Color.black.opacity(0.26))
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.border.opacity(0.9), lineWidth: 1)
        )
        .accessibilityIdentifier("panel.video.canvas_size_editor")
    }

    private var customAdjustEditor: some View {
        VStack(alignment: .leading, spacing: compact ? 6 : 8) {
            HStack(spacing: compact ? 6 : 8) {
                numericField(AppUIStrings.videoCanvasScaleTitle, text: $linkedScaleText, decimal: true)
                numericField(AppUIStrings.videoCanvasScaleXTitle, text: $scaleXText, decimal: true)
                numericField(AppUIStrings.videoCanvasScaleYTitle, text: $scaleYText, decimal: true)
            }

            HStack(spacing: compact ? 6 : 8) {
                numericField(AppUIStrings.videoCanvasPositionXTitle, text: $positionXText, decimal: true)
                numericField(AppUIStrings.videoCanvasPositionYTitle, text: $positionYText, decimal: true)
            }

            applyEditorButton(action: applyCustomAdjustEditor)
        }
        .padding(compact ? 7 : 8)
        .background(Color.black.opacity(0.26))
        .overlay(
            RoundedRectangle(cornerRadius: 0)
                .stroke(editorInterfaceSettings.palette.border.opacity(0.9), lineWidth: 1)
        )
        .accessibilityIdentifier("panel.video.canvas_adjust_editor")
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
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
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
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(editorInterfaceSettings.palette.accentPrimaryStroke.opacity(0.72), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
    }

    private func numericField(_ title: String, text: Binding<String>, decimal: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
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
                .background(Color.black.opacity(0.34))
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(editorInterfaceSettings.palette.border.opacity(0.86), lineWidth: 1)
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
        isCustomAdjustEditorPresented = false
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
            isCustomAdjustEditorPresented = false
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

    private func scaleText(_ value: Double) -> String {
        String(format: "%.2fx", VideoCanvasDisplaySettings.clampedScale(value))
    }

    private func offsetText(_ value: Double) -> String {
        String(format: "%.1f", VideoCanvasDisplaySettings.clampedPosition(value))
    }

    private func beginCanvasSizeEditor() {
        customWidthText = "\(settings.customWidth)"
        customHeightText = "\(settings.customHeight)"
        customAspectWidthText = "\(settings.customAspectWidth)"
        customAspectHeightText = "\(settings.customAspectHeight)"
        isCanvasSizeEditorPresented.toggle()
        isCustomAdjustEditorPresented = false
    }

    private func beginCustomAdjustEditor() {
        linkedScaleText = String(format: "%.2f", settings.linkedScale)
        scaleXText = String(format: "%.2f", settings.scaleX)
        scaleYText = String(format: "%.2f", settings.scaleY)
        positionXText = String(format: "%.1f", settings.positionX)
        positionYText = String(format: "%.1f", settings.positionY)
        isCustomAdjustEditorPresented.toggle()
        isCanvasSizeEditorPresented = false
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

    private func applyCustomAdjustEditor() {
        updateCustom {
            $0.linkedScale = VideoCanvasDisplaySettings.clampedScale(
                parsedDouble(linkedScaleText, defaultValue: settings.linkedScale)
            )
            $0.scaleX = VideoCanvasDisplaySettings.clampedScale(
                parsedDouble(scaleXText, defaultValue: settings.scaleX)
            )
            $0.scaleY = VideoCanvasDisplaySettings.clampedScale(
                parsedDouble(scaleYText, defaultValue: settings.scaleY)
            )
            $0.positionX = VideoCanvasDisplaySettings.clampedPosition(
                parsedDouble(positionXText, defaultValue: settings.positionX)
            )
            $0.positionY = VideoCanvasDisplaySettings.clampedPosition(
                parsedDouble(positionYText, defaultValue: settings.positionY)
            )
        }
    }

    private func parsedInt(_ text: String, defaultValue: Int) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return max(1, Int(trimmed) ?? defaultValue)
    }

    private func parsedDouble(_ text: String, defaultValue: Double) -> Double {
        let trimmed = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        return Double(trimmed) ?? defaultValue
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
