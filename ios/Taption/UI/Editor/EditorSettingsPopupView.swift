import Foundation
import SwiftUI

private struct SettingsInfoPopupContent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

struct EditorSettingsPopupView: View {
    private enum Metrics {
        static let panelPadding: CGFloat = 8
        static let rowSpacing: CGFloat = 8
        static let titleFontSize: CGFloat = 13
        static let detailButtonSize: CGFloat = 20
        static let stepButtonWidth: CGFloat = 32
        static let stepButtonHeight: CGFloat = 30
        static let valueBadgeHeight: CGFloat = 30
        static let footerButtonHeight: CGFloat = 30
    }

    let settings: EditorInterfaceSettings
    let isPremiumActive: Bool
    let showsVoiceSettings: Bool
    let showsSpeakerSettings: Bool
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsAdPrivacyOptions: Bool
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let waveformSpeechRegionLoadState: WaveformSpeechRegionLoadState
    let onChange: (EditorInterfaceSettings) -> Void
    let onRefreshUserDefault: () -> Void
    let onLoadUserDefault: () -> Void
    let onSaveUserDefault: (EditorInterfaceSettings) -> Void
    let onUpdateInternalProductSurfaceMode: (ProductSurfaceMode) -> Void
    let onUpdateInternalAccessMode: (InternalAccessMode) -> Void
    let onResetInternalBuildConfiguration: () -> Void
    let onRequestPremiumFeature: (PremiumFeature) -> Void
    let onRefreshTemporaryWorkspaceUsage: () -> Void
    let onClearTemporaryWorkspace: () -> Void
    let onOpenAdPrivacyOptions: () -> Void
    let onDismiss: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var activeInfoPopup: SettingsInfoPopupContent?
    @State private var isInternalSettingsPresented = false
    @State private var isWaveformVADAdvancedPresented = false
    @State private var originalSettingsSnapshot: EditorInterfaceSettings?
    @State private var isSaveConfirmationPresented = false
    @State private var shouldResyncWaveformVADDraftFromSettings = false
    @State private var waveformVADDraftEnabled = EditorInterfaceSettings.defaultWaveformVADEnabled
    @State private var waveformVADDraftSelectionMode = EditorInterfaceSettings.defaultWaveformVADSelectionMode
    @State private var waveformVADDraftPresetLevel = EditorInterfaceSettings.defaultWaveformVADPresetLevel
    @State private var waveformVADDraftSettings = WaveformVADSensitivitySettings.default

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette

        ZStack {
            chromeStyle.overlayScrim
                .ignoresSafeArea()
                .onTapGesture {
                    let changed = effectiveSettingsForSave.normalized != originalSettingsSnapshot?.normalized
                    if changed {
                        isSaveConfirmationPresented = true
                    } else {
                        onDismiss()
                    }
                }

            VStack(alignment: .leading, spacing: 8) {
                header
                if horizontalSizeClass == .compact {
                    VStack(alignment: .leading, spacing: 8) {
                        trackpadDirectionToggle
                        trackpadHorizontalSensitivityRow
                        trackpadToolColumnSideRow
                        playbackWidgetPositionRow
                        timeFrameWidgetToggle
                        subtitlePreviewWidgetToggle
                        textSizeRow
                        diamondHandlePositionRow
                        waveformControlsRow
                        if showsVoiceSettings {
                            recordingQualityRow
                            recordingFormatRow
                            voiceInputMicrophoneGainRow
                        }
                        videoExportFormatRow
                        if showsSpeakerSettings {
                            subtitleSaveFormatRow
                        }
                        voiceInputLocaleRow
                        if showsAdPrivacyOptions {
                            adPrivacyOptionsRow
                        }
                        temporaryStorageRow
                    }
                } else {
                    HStack(alignment: .top, spacing: 5) {
                        VStack(alignment: .leading, spacing: 5) {
                            trackpadDirectionToggle
                            trackpadToolColumnSideRow
                            timeFrameWidgetToggle
                            textSizeRow
                            waveformControlsRow
                            if showsVoiceSettings {
                                recordingQualityRow
                                voiceInputMicrophoneGainRow
                            }
                            if showsSpeakerSettings {
                                subtitleSaveFormatRow
                            }
                            voiceInputLocaleRow
                            if showsAdPrivacyOptions {
                                adPrivacyOptionsRow
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)

                        VStack(alignment: .leading, spacing: 5) {
                            trackpadHorizontalSensitivityRow
                            playbackWidgetPositionRow
                            subtitlePreviewWidgetToggle
                            diamondHandlePositionRow
                            videoExportFormatRow
                            if showsVoiceSettings {
                                recordingFormatRow
                            }
                            temporaryStorageRow
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }

                /*
                 CORE UX HOLD: Silence Removal is intentionally disabled for now.
                 삭제 금지: keep the full settings row commented so the feature can return intact later.
                 silenceRemovalRow
                 */
                footer
            }
            .padding(5)
            .frame(maxWidth: horizontalSizeClass == .compact ? 390 : 780)
            .background(chromeStyle.popupBackground)
            .overlay(RoundedRectangle(cornerRadius: 0).stroke(chromeStyle.popupBorder, lineWidth: 1))
            .shadow(color: chromeStyle.badgeShadow, radius: 22, x: 0, y: 12)

            if let activeInfoPopup {
                infoPopupOverlay(activeInfoPopup)
            }
            if isInternalSettingsPresented, let internalBuildConfiguration {
                internalSettingsOverlay(internalBuildConfiguration)
            }
            if isWaveformVADAdvancedPresented {
                waveformVADAdvancedOverlay
            }

            if isSaveConfirmationPresented {
                ZStack {
                    Color.black.opacity(0.4)
                        .ignoresSafeArea()
                        .onTapGesture {
                            cancelAndDismiss()
                        }

                    VStack(spacing: 20) {
                        Text("Save changes?")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Color.white)

                        Button(action: {
                            commitWaveformVADDraftChanges()
                            onSaveUserDefault(effectiveSettingsForSave.normalized)
                            originalSettingsSnapshot = effectiveSettingsForSave.normalized
                            isSaveConfirmationPresented = false
                            onDismiss()
                        }) {
                            Text("Save")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Color.black)
                                .frame(maxWidth: .infinity)
                                .frame(height: 38)
                                .background(Color.cyan)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(20)
                    .frame(width: 240)
                    .background(Color(red: 0.08, green: 0.09, blue: 0.11))
                    .border(Color.white.opacity(0.12), width: 1)
                    .shadow(color: Color.black.opacity(0.5), radius: 12, x: 0, y: 6)
                }
                .zIndex(100)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
        .onAppear {
            onRefreshTemporaryWorkspaceUsage()
            onRefreshUserDefault()
            if originalSettingsSnapshot == nil {
                originalSettingsSnapshot = settings.normalized
            }
            restoreWaveformVADDraft(from: settings)
        }
        .onChange(of: settings.normalized) { _, newValue in
            guard shouldResyncWaveformVADDraftFromSettings else { return }
            restoreWaveformVADDraft(from: newValue)
            shouldResyncWaveformVADDraftFromSettings = false
        }
    }

    private var trackpadDirectionToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsInvertTrackpadDirectionTitle),
            detail: uiText(AppUIStrings.settingsInvertTrackpadDirectionDetail),
            isOn: settings.invertsTrackpadDirection,
            accessibilityID: "toggle.settings.invert_trackpad_direction"
        ) {
            onChange(settings.toggledTrackpadDirection())
        }
    }

    private var trackpadHorizontalSensitivityRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityTitle),
            detail: uiText(AppUIStrings.settingsTrackpadHorizontalSensitivityDetail),
            valueText: trackpadHorizontalSensitivityDisplayValue,
            valueMinWidth: 120,
            decreaseAccessibilityID: "button.settings.trackpad_horizontal_sensitivity.decrease",
            increaseAccessibilityID: "button.settings.trackpad_horizontal_sensitivity.increase",
            isDecreaseEnabled: settings.trackpadHorizontalSensitivityStep > EditorInterfaceSettings.minimumTrackpadHorizontalSensitivityStep,
            isIncreaseEnabled: settings.trackpadHorizontalSensitivityStep < EditorInterfaceSettings.maximumTrackpadHorizontalSensitivityStep
        ) {
            onChange(
                settings.steppingTrackpadHorizontalSensitivity(
                    -EditorInterfaceSettings.trackpadHorizontalSensitivityStepInterval
                )
            )
        } onIncrease: {
            onChange(
                settings.steppingTrackpadHorizontalSensitivity(
                    EditorInterfaceSettings.trackpadHorizontalSensitivityStepInterval
                )
            )
        }
    }

    private var trackpadToolColumnSideRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsTrackpadToolColumnSideTitle),
                detail: uiText(AppUIStrings.settingsTrackpadToolColumnSideDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsTrackpadToolColumnSideTitle),
                selection: Binding(
                    get: { settings.trackpadToolColumnSide },
                    set: { onChange(settings.updatingTrackpadToolColumnSide($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsTrackpadToolColumnSideLeftTitle))
                    .tag(EditorInterfaceSettings.TrackpadToolColumnSide.left)
                Text(uiText(AppUIStrings.settingsTrackpadToolColumnSideRightTitle))
                    .tag(EditorInterfaceSettings.TrackpadToolColumnSide.right)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.trackpad_tool_column_side")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var playbackWidgetPositionRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsPlaybackWidgetPositionTitle),
                detail: uiText(AppUIStrings.settingsPlaybackWidgetPositionDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsPlaybackWidgetPositionTitle),
                selection: Binding(
                    get: { settings.playbackWidgetPosition },
                    set: { onChange(settings.updatingPlaybackWidgetPosition($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsPlaybackWidgetPositionBottomTitle))
                    .tag(EditorInterfaceSettings.PlaybackWidgetPosition.bottomOfTouchpad)
                Text(uiText(AppUIStrings.settingsPlaybackWidgetPositionTopTitle))
                    .tag(EditorInterfaceSettings.PlaybackWidgetPosition.topOfTouchpad)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.playback_widget_position")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var header: some View {
        HStack {
            Text(uiText(AppUIStrings.settingsPanelTitle))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
        }
    }

    private func sliderValueRow(
        title: String,
        detail: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String,
        minLabel: String,
        maxLabel: String,
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 12) {
                Text(minLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Slider(value: value, in: range, step: step)
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityIdentifier(accessibilityID)

                Text(maxLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Text(valueText)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 50, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private func waveformCompactSlider(
        title: String,
        detail: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        valueText: String,
        minLabel: String,
        maxLabel: String,
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 12) {
                Text(minLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Slider(value: value, in: range, step: step)
                    .tint(editorInterfaceSettings.palette.accentPrimary)
                    .accessibilityIdentifier(accessibilityID)

                Text(maxLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                Text(valueText)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 50, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
        }
    }

    private var textSizeRow: some View {
        let textSizeBinding = Binding<Double>(
            get: { Double(settings.displayedTextSizeStep) },
            set: { newValue in
                let step = Int(newValue.rounded())
                onChange(settings.updatingDisplayedTextSizeStep(step))
            }
        )
        return sliderValueRow(
            title: uiText(AppUIStrings.settingsTextSizeTitle),
            detail: combinedInfoDetail(
                uiText(AppUIStrings.settingsTextSizeDetail),
                extraDetail: uiText(AppUIStrings.settingsFooterNote)
            ),
            value: textSizeBinding,
            range: Double(EditorInterfaceSettings.minimumDisplayedTextSizeStep)...Double(EditorInterfaceSettings.maximumDisplayedTextSizeStep),
            step: 1,
            valueText: textSizeDisplayValue,
            minLabel: "-5",
            maxLabel: "+5",
            accessibilityID: "slider.settings.text_size"
        )
    }

    private func settingToggleRow(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 10) {
            settingHeader(title: title, detail: detail)

            Spacer(minLength: 10)

            Button(action: action) {
                ZStack {
                    Capsule()
                        .fill(
                            isOn
                                ? editorInterfaceSettings.palette.accentPrimaryStrongFill
                                : editorInterfaceSettings.palette.subtleControlFill
                        )
                        .frame(width: 44, height: 24)
                    Circle()
                        .fill(
                            isOn
                                ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .frame(width: 18, height: 18)
                        .offset(x: isOn ? 9 : -9)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityHint(detail)
            .accessibilityValue(isOn ? "on" : "off")
            .accessibilityIdentifier(accessibilityID)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private func sizeStepButton(
        title: String,
        accessibilityID: String,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: Metrics.stepButtonWidth, height: Metrics.stepButtonHeight)
                .background(
                    isEnabled
                        ? editorInterfaceSettings.palette.subtleControlFill
                        : editorInterfaceSettings.palette.subtleControlFill.opacity(0.65)
                )
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border.opacity(isEnabled ? 1 : 0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityIdentifier(accessibilityID)
    }

    private func steppedValueRow(
        title: String,
        detail: String,
        valueText: String,
        valueMinWidth: CGFloat = 70,
        decreaseAccessibilityID: String,
        increaseAccessibilityID: String,
        isDecreaseEnabled: Bool,
        isIncreaseEnabled: Bool,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: valueMinWidth, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))

                sizeStepButton(
                    title: "+",
                    accessibilityID: increaseAccessibilityID,
                    isEnabled: isIncreaseEnabled,
                    action: onIncrease
                )

                Spacer(minLength: 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private func waveformCompactStepper(
        title: String,
        detail: String,
        valueText: String,
        decreaseAccessibilityID: String,
        increaseAccessibilityID: String,
        isDecreaseEnabled: Bool,
        isIncreaseEnabled: Bool,
        onDecrease: @escaping () -> Void,
        onIncrease: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Metrics.rowSpacing) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 8) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 52, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))

                sizeStepButton(
                    title: "+",
                    accessibilityID: increaseAccessibilityID,
                    isEnabled: isIncreaseEnabled,
                    action: onIncrease
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            settingsFooterButton(
                title: uiText(AppUIStrings.settingsDefaultTitle),
                accessibilityID: "button.settings.default",
                isProminent: false,
                action: {
                    shouldResyncWaveformVADDraftFromSettings = true
                    onLoadUserDefault()
                }
            )

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save_user_default",
                isProminent: true
            ) {
                commitWaveformVADDraftChanges()
                onSaveUserDefault(effectiveSettingsForSave.normalized)
                originalSettingsSnapshot = effectiveSettingsForSave.normalized
            }

            if internalBuildConfiguration != nil {
                settingsFooterButton(
                    title: uiText(AppUIStrings.internalSettingsMenuTitle),
                    accessibilityID: "button.settings.internal",
                    isProminent: false
                ) {
                    isInternalSettingsPresented = true
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func settingsFooterButton(
        title: String,
        accessibilityID: String,
        isProminent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(height: Metrics.footerButtonHeight)
                .padding(.horizontal, 8)
                .background(
                    isProminent
                        ? editorInterfaceSettings.palette.badgeBackground
                        : editorInterfaceSettings.palette.subtleControlFill
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 0)
                        .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    private func waveformVADSelectionButton(
        title: String,
        isSelected: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(
                        isSelected
                            ? editorInterfaceSettings.palette.accentPrimaryStroke
                            : editorInterfaceSettings.palette.mutedText
                    )
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
            .frame(minHeight: Metrics.footerButtonHeight, alignment: .leading)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(accessibilityID)
    }

    @ViewBuilder
    private var waveformVADAdvancedOverlay: some View {
        let modeBinding = Binding<Int>(
            get: { waveformVADDraftSettings.mode },
            set: { waveformVADDraftSettings.mode = $0 }
        )
        let frameDurationBinding = Binding<Int>(
            get: { waveformVADDraftSettings.frameDurationMilliseconds },
            set: { waveformVADDraftSettings.frameDurationMilliseconds = $0 }
        )

        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture {
                    isWaveformVADAdvancedPresented = false
                }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(uiText(AppUIStrings.settingsWaveformVADAdvancedPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        isWaveformVADAdvancedPresented = false
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.waveform_vad.advanced.close")
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        waveformVADSegmentedRow(
                            title: uiText(AppUIStrings.settingsWaveformVADModeTitle),
                            selection: modeBinding,
                            options: [0, 1, 2, 3],
                            accessibilityID: "picker.settings.waveform_vad.mode"
                        )

                        waveformVADSegmentedRow(
                            title: uiText(AppUIStrings.settingsWaveformVADFrameDurationTitle),
                            selection: frameDurationBinding,
                            options: [10, 20, 30],
                            accessibilityID: "picker.settings.waveform_vad.frame_duration"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMinimumSpeechTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.minimumSpeechDuration },
                                set: { waveformVADDraftSettings.minimumSpeechDuration = $0 }
                            ),
                            range: 0.05...0.60,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.minimum_speech"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADSilenceHoldTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.silenceHoldDuration },
                                set: { waveformVADDraftSettings.silenceHoldDuration = $0 }
                            ),
                            range: 0.0...0.40,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.silence_hold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADLeadingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.leadingPadding },
                                set: { waveformVADDraftSettings.leadingPadding = $0 }
                            ),
                            range: 0.0...0.10,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.leading_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADTrailingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.trailingPadding },
                                set: { waveformVADDraftSettings.trailingPadding = $0 }
                            ),
                            range: 0.0...0.10,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.trailing_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMergeGapTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.mergeGapTolerance },
                                set: { waveformVADDraftSettings.mergeGapTolerance = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.001,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.merge_gap"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyThresholdTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.energyThreshold) },
                                set: { waveformVADDraftSettings.energyThreshold = Float($0) }
                            ),
                            range: 0.01...0.20,
                            step: 0.005,
                            format: { String(format: "%.3f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_threshold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyMinimumSpeechTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyMinimumSpeechDuration },
                                set: { waveformVADDraftSettings.energyMinimumSpeechDuration = $0 }
                            ),
                            range: 0.02...0.40,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_minimum_speech"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergySilenceHoldTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energySilenceHoldDuration },
                                set: { waveformVADDraftSettings.energySilenceHoldDuration = $0 }
                            ),
                            range: 0.0...0.20,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_silence_hold"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyLeadingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyLeadingPadding },
                                set: { waveformVADDraftSettings.energyLeadingPadding = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_leading_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADEnergyTrailingPaddingTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.energyTrailingPadding },
                                set: { waveformVADDraftSettings.energyTrailingPadding = $0 }
                            ),
                            range: 0.0...0.05,
                            step: 0.005,
                            format: { String(format: "%.3f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.energy_trailing_padding"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADMinimumIntersectionTitle),
                            value: Binding(
                                get: { waveformVADDraftSettings.minimumIntersectionDuration },
                                set: { waveformVADDraftSettings.minimumIntersectionDuration = $0 }
                            ),
                            range: 0.0...0.20,
                            step: 0.01,
                            format: { String(format: "%.2f s", $0) },
                            accessibilityID: "slider.settings.waveform_vad.minimum_intersection"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADNoiseMultiplierTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.dynamicNoiseMultiplier) },
                                set: { waveformVADDraftSettings.dynamicNoiseMultiplier = Float($0) }
                            ),
                            range: 1.0...4.0,
                            step: 0.1,
                            format: { String(format: "%.2f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.noise_multiplier"
                        )

                        waveformVADAdvancedSliderRow(
                            title: uiText(AppUIStrings.settingsWaveformVADPeakFactorTitle),
                            value: Binding(
                                get: { Double(waveformVADDraftSettings.dynamicPeakFactor) },
                                set: { waveformVADDraftSettings.dynamicPeakFactor = Float($0) }
                            ),
                            range: 0.05...0.50,
                            step: 0.01,
                            format: { String(format: "%.2f", $0) },
                            accessibilityID: "slider.settings.waveform_vad.peak_factor"
                        )
                    }
                }
                .frame(maxHeight: min(horizontalSizeClass == .compact ? 420 : 500, 500))

                HStack(spacing: 8) {
                    settingsFooterButton(
                        title: uiText(AppUIStrings.settingsDefaultTitle),
                        accessibilityID: "button.settings.waveform_vad.advanced.default",
                        isProminent: false
                    ) {
                        waveformVADDraftSettings = .default
                    }

                    settingsFooterButton(
                        title: uiText(AppUIStrings.settingsSaveTitle),
                        accessibilityID: "button.settings.waveform_vad.advanced.save",
                        isProminent: true
                    ) {
                        waveformVADDraftSettings = waveformVADDraftSettings.normalized
                        waveformVADDraftSelectionMode = .custom
                        isWaveformVADAdvancedPresented = false
                    }

                    Spacer(minLength: 0)
                }
            }
            .padding(Metrics.panelPadding)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 340 : 520, 520), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(11)
        .accessibilityIdentifier("popup.settings.waveform_vad.advanced")
    }

    private func waveformVADSegmentedRow(
        title: String,
        selection: Binding<Int>,
        options: [Int],
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Picker(title, selection: selection) {
                ForEach(options, id: \.self) { option in
                    Text("\(option)").tag(option)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(accessibilityID)
        }
    }

    private func waveformVADAdvancedSliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        format: @escaping (Double) -> String,
        accessibilityID: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                Spacer(minLength: 8)

                Text(format(value.wrappedValue))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }

            Slider(value: value, in: range, step: step)
                .tint(editorInterfaceSettings.palette.accentPrimaryStroke)
                .accessibilityIdentifier(accessibilityID)
        }
    }

    private var adPrivacyOptionsRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsAdPrivacyOptionsTitle),
                detail: uiText(AppUIStrings.settingsAdPrivacyOptionsDetail)
            )

            Button(action: onOpenAdPrivacyOptions) {
                HStack(spacing: 10) {
                    Image(systemName: "hand.raised.square")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                    Text(uiText(AppUIStrings.settingsAdPrivacyOptionsActionTitle))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Spacer(minLength: 8)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .frame(height: 40)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("button.settings.ad_privacy_options")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var timeFrameWidgetToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsTimeFrameWidgetTitle),
            detail: uiText(AppUIStrings.settingsTimeFrameWidgetDetail),
            isOn: settings.showsTimeFrameWidget,
            accessibilityID: "toggle.settings.shows_time_frame_widget"
        ) {
            onChange(settings.updatingShowsTimeFrameWidget(!settings.showsTimeFrameWidget))
        }
    }

    private var subtitlePreviewWidgetToggle: some View {
        settingToggleRow(
            title: uiText(AppUIStrings.settingsSubtitlePreviewWidgetTitle),
            detail: uiText(AppUIStrings.settingsSubtitlePreviewWidgetDetail),
            isOn: settings.showsSubtitlePreviewWidget,
            accessibilityID: "toggle.settings.shows_subtitle_preview_widget"
        ) {
            onChange(settings.updatingShowsSubtitlePreviewWidget(!settings.showsSubtitlePreviewWidget))
        }
    }

    private func cancelAndDismiss() {
        if let original = originalSettingsSnapshot {
            onChange(original)
        }
        onDismiss()
    }

    private var textSizeDisplayValue: String {
        let displayStep = settings.displayedTextSizeStep
        if displayStep == 0 {
            return "0"
        }
        return displayStep > 0 ? "+\(displayStep)" : "\(displayStep)"
    }

    private var trackpadHorizontalSensitivityDisplayValue: String {
        let step = settings.trackpadHorizontalSensitivityStep
        let stepText = abs(step) < 0.0001
            ? "0.0"
            : String(format: "%+.1f", step)
        return "\(stepText) / \(String(format: "%.2fx", Double(settings.trackpadHorizontalSensitivityMultiplier)))"
    }

    private var microphoneGainDisplayValue: String {
        let gain = settings.voiceInputMicrophoneGainDecibels
        guard abs(gain) >= 0.0001 else { return "0 dB" }
        return "\(String(format: "%+.0f", gain)) dB"
    }

    private var waveformVADPresetDisplayValue: String {
        "\(settings.waveformVADPresetLevel)"
    }

    private var waveformControlsRow: some View {
        let floorBinding = Binding<Double>(
            get: { settings.waveformFloor },
            set: { newValue in
                var copy = settings
                copy.waveformFloor = newValue
                onChange(copy.normalized)
            }
        )
        let heightBinding = Binding<Double>(
            get: { settings.waveformHeightScale },
            set: { newValue in
                var copy = settings
                copy.waveformHeightScale = newValue
                onChange(copy.normalized)
            }
        )

        return VStack(alignment: .leading, spacing: 12) {
            waveformCompactSlider(
                title: uiText(AppUIStrings.settingsWaveformFloorTitle),
                detail: uiText(AppUIStrings.settingsWaveformFloorDetail),
                value: floorBinding,
                range: EditorInterfaceSettings.minimumWaveformFloor...EditorInterfaceSettings.maximumWaveformFloor,
                step: 0.05,
                valueText: "\(settings.waveformFloorPercent)%",
                minLabel: "0%",
                maxLabel: "90%",
                accessibilityID: "slider.settings.waveform_floor"
            )

            waveformCompactSlider(
                title: uiText(AppUIStrings.settingsWaveformHeightTitle),
                detail: uiText(AppUIStrings.settingsWaveformHeightDetail),
                value: heightBinding,
                range: EditorInterfaceSettings.minimumWaveformHeightScale...EditorInterfaceSettings.maximumWaveformHeightScale,
                step: 0.1,
                valueText: "\(settings.waveformHeightPercent)%",
                minLabel: "50%",
                maxLabel: "200%",
                accessibilityID: "slider.settings.waveform_height"
            )

            VStack(alignment: .leading, spacing: 9) {
                settingHeader(
                    title: uiText(AppUIStrings.settingsWaveformResolutionTitle),
                    detail: uiText(AppUIStrings.settingsWaveformResolutionDetail)
                )

                Picker(
                    uiText(AppUIStrings.settingsWaveformResolutionTitle),
                    selection: Binding(
                        get: { settings.waveformResolution },
                        set: { onChange(settings.updatingWaveformResolution($0)) }
                    )
                ) {
                    Text(uiText(AppUIStrings.settingsWaveformResolutionLowTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.low)
                    Text(uiText(AppUIStrings.settingsWaveformResolutionStandardTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.standard)
                    Text(uiText(AppUIStrings.settingsWaveformResolutionHighTitle))
                        .tag(EditorInterfaceSettings.WaveformResolution.high)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.settings.waveform_resolution")
            }

            waveformVADSettingsSection
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        .accessibilityIdentifier("row.settings.waveform_floor_height")
    }

    private var waveformVADSettingsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                settingHeader(
                    title: uiText(AppUIStrings.settingsWaveformVADTitle),
                    detail: uiText(AppUIStrings.settingsWaveformVADDetail)
                )

                Spacer(minLength: 8)

                Toggle(
                    "",
                    isOn: Binding(
                        get: { waveformVADDraftEnabled },
                        set: { waveformVADDraftEnabled = $0 }
                    )
                )
                .labelsHidden()
                .tint(editorInterfaceSettings.palette.accentPrimaryStroke)
                .accessibilityIdentifier("toggle.settings.waveform_vad_enabled")
            }

            Text(uiText(AppUIStrings.settingsWaveformVADPresetDetail))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)

            HStack(spacing: 10) {
                waveformVADSelectionButton(
                    title: uiText(AppUIStrings.settingsWaveformVADPresetTitle),
                    isSelected: waveformVADDraftSelectionMode == .preset,
                    accessibilityID: "button.settings.waveform_vad.preset"
                ) {
                    waveformVADDraftSelectionMode = .preset
                }

                Spacer(minLength: 8)

                sizeStepButton(
                    title: "-",
                    accessibilityID: "button.settings.waveform_vad.preset.decrease",
                    isEnabled: waveformVADDraftPresetLevel > WaveformVADSensitivitySettings.minimumPresetLevel
                ) {
                    waveformVADDraftSelectionMode = .preset
                    waveformVADDraftPresetLevel -= 1
                }

                Text("\(waveformVADDraftPresetLevel)")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 40, minHeight: Metrics.valueBadgeHeight)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))

                sizeStepButton(
                    title: "+",
                    accessibilityID: "button.settings.waveform_vad.preset.increase",
                    isEnabled: waveformVADDraftPresetLevel < WaveformVADSensitivitySettings.maximumPresetLevel
                ) {
                    waveformVADDraftSelectionMode = .preset
                    waveformVADDraftPresetLevel += 1
                }
            }

            HStack(spacing: 10) {
                waveformVADSelectionButton(
                    title: uiText(AppUIStrings.settingsWaveformVADCustomTitle),
                    isSelected: waveformVADDraftSelectionMode == .custom,
                    accessibilityID: "button.settings.waveform_vad.custom"
                ) {
                    waveformVADDraftSelectionMode = .custom
                }

                Spacer(minLength: 8)

                settingsFooterButton(
                    title: uiText(AppUIStrings.settingsWaveformVADAdvancedTitle),
                    accessibilityID: "button.settings.waveform_vad.advanced",
                    isProminent: false
                ) {
                    waveformVADDraftSettings = waveformVADDraftSettings.normalized
                    isWaveformVADAdvancedPresented = true
                }
            }
        }
    }

    private var recordingQualityRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsRecordingQualityTitle),
                detail: uiText(AppUIStrings.settingsRecordingQualityDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsRecordingQualityTitle),
                selection: Binding(
                    get: { settings.recordingQuality },
                    set: { onChange(settings.updatingRecordingQuality($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsRecordingQualityLowTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.low)
                Text(uiText(AppUIStrings.settingsRecordingQualityStandardTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.standard)
                Text(uiText(AppUIStrings.settingsRecordingQualityHighTitle))
                    .tag(EditorInterfaceSettings.RecordingQuality.high)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_quality")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var diamondHandlePositionRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsDiamondHandlePositionTitle),
                detail: uiText(AppUIStrings.settingsDiamondHandlePositionDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsDiamondHandlePositionTitle),
                selection: Binding(
                    get: { settings.diamondHandlePosition },
                    set: { onChange(settings.updatingDiamondHandlePosition($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionAboveTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.above)
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionBelowTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.below)
                Text(uiText(AppUIStrings.settingsDiamondHandlePositionBothTitle))
                    .tag(EditorInterfaceSettings.DiamondHandlePosition.both)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.diamond_handle_position")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }


    private var recordingFormatRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsRecordingFormatTitle),
                detail: uiText(AppUIStrings.settingsRecordingFormatDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsRecordingFormatTitle),
                selection: Binding(
                    get: { settings.recordingFormat },
                    set: { onChange(settings.updatingRecordingFormat($0)) }
                )
            ) {
                Text(uiText(AppUIStrings.settingsRecordingFormatM4ATitle))
                    .tag(EditorInterfaceSettings.RecordingFormat.m4a)
                Text(uiText(AppUIStrings.settingsRecordingFormatWAVTitle))
                    .tag(EditorInterfaceSettings.RecordingFormat.wav)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.settings.recording_format")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var voiceInputMicrophoneGainRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsVoiceInputMicrophoneGainTitle),
            detail: uiText(AppUIStrings.settingsVoiceInputMicrophoneGainDetail),
            valueText: microphoneGainDisplayValue,
            decreaseAccessibilityID: "button.settings.voice_input_microphone_gain.decrease",
            increaseAccessibilityID: "button.settings.voice_input_microphone_gain.increase",
            isDecreaseEnabled: settings.voiceInputMicrophoneGainDecibels > EditorInterfaceSettings.minimumVoiceInputMicrophoneGainDecibels,
            isIncreaseEnabled: settings.voiceInputMicrophoneGainDecibels < EditorInterfaceSettings.maximumVoiceInputMicrophoneGainDecibels
        ) {
            onChange(
                settings.steppingVoiceInputMicrophoneGain(
                    -EditorInterfaceSettings.voiceInputMicrophoneGainStepDecibels
                )
            )
        } onIncrease: {
            onChange(
                settings.steppingVoiceInputMicrophoneGain(
                    EditorInterfaceSettings.voiceInputMicrophoneGainStepDecibels
                )
            )
        }
    }

    private var videoExportFormatRow: some View {
        Group {
            if horizontalSizeClass == .compact {
                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
                        detail: uiText(AppUIStrings.settingsVideoExportFormatDetail)
                    )

                    videoExportFormatPicker
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    settingHeader(
                        title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
                        detail: uiText(AppUIStrings.settingsVideoExportFormatDetail)
                    )

                    videoExportFormatPicker
                        .frame(maxWidth: 172)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var videoExportFormatPicker: some View {
        Picker(
            uiText(AppUIStrings.settingsVideoExportFormatTitle),
            selection: Binding(
                get: { settings.videoExportFormat },
                set: { onChange(settings.updatingVideoExportFormat($0)) }
            )
        ) {
            Text(uiText(AppUIStrings.settingsVideoExportFormatMP4Title))
                .tag(EditorInterfaceSettings.VideoExportFormat.mp4)
            Text(uiText(AppUIStrings.settingsVideoExportFormatMOVTitle))
                .tag(EditorInterfaceSettings.VideoExportFormat.mov)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("picker.settings.video_export_format")
    }

    private var subtitleSaveFormatRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsSubtitleSaveFormatTitle),
                detail: uiText(AppUIStrings.settingsSubtitleSaveFormatDetail)
            )

            if isPremiumActive {
                Picker(
                    uiText(AppUIStrings.settingsSubtitleSaveFormatTitle),
                    selection: Binding(
                        get: { settings.subtitleSaveFormat },
                        set: { onChange(settings.updatingSubtitleSaveFormat($0)) }
                    )
                ) {
                    Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle))
                        .tag(EditorInterfaceSettings.SubtitleSaveFormat.plain)
                    Text(uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle))
                        .tag(EditorInterfaceSettings.SubtitleSaveFormat.speakerColorTags)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("picker.settings.subtitle_save_format")
            } else {
                Button {
                    onRequestPremiumFeature(.speakerSettings)
                } label: {
                    HStack(spacing: 10) {
                        Text(uiText(AppUIStrings.settingsSubtitleSaveFormatPremiumLockedTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimaryStroke)

                        Spacer(minLength: 6)

                        PremiumCrownBadgeView(compact: true)

                        Text(
                            settings.subtitleSaveFormat == .speakerColorTags
                                ? uiText(AppUIStrings.settingsSubtitleSaveFormatSpeakerColorsTitle)
                                : uiText(AppUIStrings.settingsSubtitleSaveFormatPlainTitle)
                        )
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .frame(height: 40)
                    .background(editorInterfaceSettings.palette.subtleControlFill)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.subtitle_save_format.locked")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var temporaryStorageRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsTemporaryStorageTitle),
                detail: uiText(AppUIStrings.settingsTemporaryStorageDetail)
            )

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(temporaryStorageUsageDisplayText)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(temporaryStorageFileCountText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }

                HStack(spacing: 8) {
                    Spacer(minLength: 0)

                    Button(action: onRefreshTemporaryWorkspaceUsage) {
                        Text(uiText(AppUIStrings.settingsTemporaryStorageRefreshTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 8)
                            .frame(height: Metrics.footerButtonHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.temporary_storage.refresh")

                    Button(action: onClearTemporaryWorkspace) {
                        Text(uiText(AppUIStrings.clearCacheMenuTitle))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 8)
                            .frame(height: Metrics.footerButtonHeight)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.temporary_storage.clear")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(Metrics.panelPadding)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    /*
     CORE UX HOLD: Silence Removal menu is intentionally disabled for now.
     삭제 금지: keep this full section commented instead of deleting it.
    private var silenceRemovalRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(AppUIStrings.settingsSilenceRemovalThresholdTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Text(AppUIStrings.settingsSilenceRemovalThresholdDetail)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: "button.settings.silence_threshold.decrease",
                    isEnabled: settings.silenceRemovalThreshold > EditorInterfaceSettings.minimumSilenceRemovalThreshold
                ) {
                    onChange(settings.steppingSilenceRemovalThreshold(-0.1))
                }

                Text(silenceRemovalDisplayValue)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 76, minHeight: 34)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    .accessibilityIdentifier("label.settings.silence_threshold.value")

                sizeStepButton(
                    title: "+",
                    accessibilityID: "button.settings.silence_threshold.increase",
                    isEnabled: settings.silenceRemovalThreshold < EditorInterfaceSettings.maximumSilenceRemovalThreshold
                ) {
                    onChange(settings.steppingSilenceRemovalThreshold(0.1))
                }

                Spacer(minLength: 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }
    */

    private var voiceInputLocaleRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsVoiceInputLanguageTitle),
                detail: uiText(AppUIStrings.settingsVoiceInputLanguageDetail)
            )

            Picker(
                uiText(AppUIStrings.settingsVoiceInputLanguageTitle),
                selection: Binding(
                    get: { settings.voiceInputLocaleIdentifier ?? "" },
                    set: {
                        onChange(settings.updatingVoiceInputLocaleIdentifier($0.isEmpty ? nil : $0))
                    }
                )
            ) {
                ForEach(voiceInputLocaleOptions) { option in
                    Text(option.label).tag(option.id)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("picker.settings.voice_input_locale")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var effectiveSettingsForSave: EditorInterfaceSettings {
        settingsApplyingWaveformVADDraft(to: settings)
    }

    private func restoreWaveformVADDraft(from settings: EditorInterfaceSettings) {
        waveformVADDraftEnabled = settings.waveformVADEnabled
        waveformVADDraftSelectionMode = settings.waveformVADSelectionMode
        waveformVADDraftPresetLevel = settings.waveformVADPresetLevel
        waveformVADDraftSettings = settings.waveformVADCustomSettings.normalized
    }

    private func settingsApplyingWaveformVADDraft(to settings: EditorInterfaceSettings) -> EditorInterfaceSettings {
        var copy = settings
        copy.waveformVADEnabled = waveformVADDraftEnabled
        copy.waveformVADSelectionMode = waveformVADDraftSelectionMode
        copy.waveformVADPresetLevel = waveformVADDraftPresetLevel
        copy.waveformVADCustomSettings = waveformVADDraftSettings.normalized
        return copy.normalized
    }

    private func commitWaveformVADDraftChanges() {
        let applied = settingsApplyingWaveformVADDraft(to: settings)
        guard applied.normalized != settings.normalized else { return }
        onChange(applied)
    }

    private var silenceRemovalDisplayValue: String {
        String(format: "%.1fs", settings.silenceRemovalThreshold)
    }

    private var voiceInputLocaleOptions: [VoiceInputLocaleOption] {
        [
            VoiceInputLocaleOption(
                id: "",
                label: uiText(AppUIStrings.settingsVoiceInputLanguageAutomaticTitle)
            )
        ] + VoiceInputLocaleCatalog.majorOptions
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private var temporaryStorageUsageDisplayText: String {
        ByteCountFormatter.string(
            fromByteCount: temporaryWorkspaceUsage.byteCount,
            countStyle: .file
        )
    }

    private var temporaryStorageFileCountText: String {
        appUILocalization.text(
            AppUIStrings.settingsTemporaryStorageFilesTemplate,
            replacements: ["{count}": "\(temporaryWorkspaceUsage.fileCount)"]
        )
    }

    private func combinedInfoDetail(_ detail: String, extraDetail: String? = nil) -> String {
        guard let extraDetail, !extraDetail.isEmpty else { return detail }
        return "\(detail)\n\n\(extraDetail)"
    }

    private func settingHeader(title: String, detail: String) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Text(title)
                .font(.system(size: Metrics.titleFontSize, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Button {
                activeInfoPopup = SettingsInfoPopupContent(
                    id: title,
                    title: title,
                    detail: detail
                )
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .frame(width: Metrics.detailButtonSize, height: Metrics.detailButtonSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title) info")
            .accessibilityHint(detail)
            .accessibilityIdentifier("button.settings.info.\(sanitizedAccessibilityID(from: title))")

            Spacer(minLength: 6)
        }
    }

    @ViewBuilder
    private func infoPopupOverlay(_ info: SettingsInfoPopupContent) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { activeInfoPopup = nil }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(info.title)
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        activeInfoPopup = nil
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.info.close")
                }

                Text(info.detail)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.info")
    }

    @ViewBuilder
    private func internalSettingsOverlay(_ configuration: InternalBuildConfiguration) -> some View {
        ZStack {
            editorInterfaceSettings.palette.overlayScrim.opacity(0.75)
                .ignoresSafeArea()
                .onTapGesture { isInternalSettingsPresented = false }

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text(uiText(AppUIStrings.internalSettingsPanelTitle))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Spacer()
                    Button {
                        isInternalSettingsPresented = false
                    } label: {
                        Text(uiText(AppUIStrings.helpCloseTitle))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            .padding(.horizontal, 10)
                            .frame(height: 32)
                            .background(editorInterfaceSettings.palette.subtleControlFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 0)
                                    .stroke(editorInterfaceSettings.palette.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("button.settings.internal.close")
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsProductSurfaceTitle),
                        detail: uiText(AppUIStrings.internalSettingsProductSurfaceDetail)
                    )

                    Picker(
                        uiText(AppUIStrings.internalSettingsProductSurfaceTitle),
                        selection: Binding(
                            get: { configuration.productSurfaceMode },
                            set: { onUpdateInternalProductSurfaceMode($0) }
                        )
                    ) {
                        Text(uiText(AppUIStrings.internalSettingsReleaseModeTitle))
                            .tag(ProductSurfaceMode.release)
                        Text(uiText(AppUIStrings.internalSettingsBetaModeTitle))
                            .tag(ProductSurfaceMode.beta)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("picker.settings.internal.product_surface")
                }

                VStack(alignment: .leading, spacing: 9) {
                    settingHeader(
                        title: uiText(AppUIStrings.internalSettingsAccessModeTitle),
                        detail: uiText(AppUIStrings.internalSettingsAccessModeDetail)
                    )

                    Picker(
                        uiText(AppUIStrings.internalSettingsAccessModeTitle),
                        selection: Binding(
                            get: { configuration.accessMode },
                            set: { onUpdateInternalAccessMode($0) }
                        )
                    ) {
                        Text(uiText(AppUIStrings.internalSettingsFreeModeTitle))
                            .tag(InternalAccessMode.free)
                        Text(uiText(AppUIStrings.internalSettingsPaidModeTitle))
                            .tag(InternalAccessMode.paid)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("picker.settings.internal.access_mode")
                }

                HStack {
                    settingsFooterButton(
                        title: uiText(AppUIStrings.internalSettingsResetTitle),
                        accessibilityID: "button.settings.internal.reset",
                        isProminent: false
                    ) {
                        onResetInternalBuildConfiguration()
                    }

                    Spacer()
                }
            }
            .padding(10)
            .frame(maxWidth: min(horizontalSizeClass == .compact ? 320 : 420, 420), alignment: .leading)
            .background(editorInterfaceSettings.palette.popupBackground)
            .overlay(
                RoundedRectangle(cornerRadius: 0)
                    .stroke(editorInterfaceSettings.palette.popupBorder, lineWidth: 1)
            )
            .shadow(color: editorInterfaceSettings.palette.badgeShadow, radius: 18, x: 0, y: 8)
            .padding(.horizontal, 28)
        }
        .zIndex(10)
        .accessibilityIdentifier("popup.settings.internal")
    }

    private func sanitizedAccessibilityID(from title: String) -> String {
        title
            .lowercased()
            .replacingOccurrences(of: " ", with: "_")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "-", with: "_")
    }

}
