import Foundation
import SwiftUI

private struct SettingsInfoPopupContent: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

struct EditorSettingsPopupView: View {
    let settings: EditorInterfaceSettings
    let isPremiumActive: Bool
    let showsVoiceSettings: Bool
    let showsSpeakerSettings: Bool
    let internalBuildConfiguration: InternalBuildConfiguration?
    let showsAdPrivacyOptions: Bool
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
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

    var body: some View {
        let chromeStyle = editorInterfaceSettings.palette
        let compactGridColumns = Array(repeating: GridItem(.flexible(minimum: 190), spacing: 6), count: 3)

        ZStack {
            chromeStyle.overlayScrim
                .ignoresSafeArea()
                .onTapGesture(perform: onDismiss)

            VStack(alignment: .leading, spacing: 10) {
                header
                if horizontalSizeClass == .compact {
                    VStack(alignment: .leading, spacing: 10) {
                        trackpadDirectionToggle
                        trackpadHorizontalSensitivityRow
                        trackpadToolColumnSideRow
                        playbackWidgetPositionRow
                        textSizeRow
                        diamondHandlePositionRow
                        waveformFloorRow
                        waveformHeightRow
                        waveformResolutionRow
                        if showsVoiceSettings {
                            recordingQualityRow
                            recordingFormatRow
                            voiceInputMicrophoneGainRow
                        }
                        videoExportFormatRow
                        if showsSpeakerSettings {
                            subtitleSaveFormatRow
                        }
                        temporaryStorageRow
                        if showsVoiceSettings {
                            voiceInputLocaleRow
                        }
                        if showsAdPrivacyOptions {
                            adPrivacyOptionsRow
                        }
                    }
                } else {
                    LazyVGrid(columns: compactGridColumns, alignment: .leading, spacing: 6) {
                        trackpadDirectionToggle
                        trackpadHorizontalSensitivityRow
                        trackpadToolColumnSideRow
                        playbackWidgetPositionRow
                        textSizeRow
                        diamondHandlePositionRow
                        waveformControlsRow
                        waveformResolutionRow
                        videoExportFormatRow
                        if showsVoiceSettings {
                            recordingQualityRow
                            recordingFormatRow
                            voiceInputMicrophoneGainRow
                        }
                        if showsSpeakerSettings {
                            subtitleSaveFormatRow
                        }
                        temporaryStorageRow
                        if showsVoiceSettings {
                            voiceInputLocaleRow
                        }
                        if showsAdPrivacyOptions {
                            adPrivacyOptionsRow
                        }
                    }
                }

                /*
                 CORE UX HOLD: Silence Removal is intentionally disabled for now.
                 삭제 금지: keep the full settings row commented so the feature can return intact later.
                 silenceRemovalRow
                 */
                footer
            }
            .padding(horizontalSizeClass == .compact ? 6 : 6)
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
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.settings")
        .onAppear {
            onRefreshTemporaryWorkspaceUsage()
            onRefreshUserDefault()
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var header: some View {
        HStack {
            Text(uiText(AppUIStrings.settingsPanelTitle))
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer()
        }
    }

    private var textSizeRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsTextSizeTitle),
                detail: combinedInfoDetail(
                    uiText(AppUIStrings.settingsTextSizeDetail),
                    extraDetail: uiText(AppUIStrings.settingsFooterNote)
                )
            )

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: "button.settings.text_size.decrease",
                    isEnabled: settings.displayedTextSizeStep > EditorInterfaceSettings.minimumDisplayedTextSizeStep
                ) {
                    onChange(settings.steppingDisplayedTextSize(-1))
                }

                Text(textSizeDisplayValue)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 48, minHeight: 34)
                    .background(editorInterfaceSettings.palette.badgeBackground)
                    .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                    .accessibilityIdentifier("label.settings.text_size.value")

                sizeStepButton(
                    title: "+",
                    accessibilityID: "button.settings.text_size.increase",
                    isEnabled: settings.displayedTextSizeStep < EditorInterfaceSettings.maximumDisplayedTextSizeStep
                ) {
                    onChange(settings.steppingDisplayedTextSize(1))
                }

                Spacer(minLength: 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private func settingToggleRow(
        title: String,
        detail: String,
        isOn: Bool,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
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
                        .frame(width: 48, height: 28)
                    Circle()
                        .fill(
                            isOn
                                ? editorInterfaceSettings.palette.accentOnPrimary.opacity(0.94)
                                : editorInterfaceSettings.palette.primaryText
                        )
                        .frame(width: 20, height: 20)
                        .offset(x: isOn ? 10 : -10)
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityHint(detail)
            .accessibilityValue(isOn ? "on" : "off")
            .accessibilityIdentifier(accessibilityID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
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
                .font(.system(size: 16, weight: .bold, design: .monospaced))
                .foregroundStyle(isEnabled ? editorInterfaceSettings.palette.primaryText : editorInterfaceSettings.palette.mutedText)
                .frame(width: 36, height: 34)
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
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 10) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: valueMinWidth, minHeight: 34)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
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
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(title: title, detail: detail)

            HStack(spacing: 8) {
                sizeStepButton(
                    title: "-",
                    accessibilityID: decreaseAccessibilityID,
                    isEnabled: isDecreaseEnabled,
                    action: onDecrease
                )

                Text(valueText)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .frame(minWidth: 58, minHeight: 34)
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
                action: onLoadUserDefault
            )

            settingsFooterButton(
                title: uiText(AppUIStrings.settingsSaveTitle),
                accessibilityID: "button.settings.save_user_default",
                isProminent: true
            ) {
                onSaveUserDefault(settings.normalized)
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
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .frame(height: 34)
                .padding(.horizontal, 10)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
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

    private var waveformFloorRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsWaveformFloorTitle),
            detail: uiText(AppUIStrings.settingsWaveformFloorDetail),
            valueText: "\(settings.waveformFloorPercent)%",
            decreaseAccessibilityID: "button.settings.waveform_floor.decrease",
            increaseAccessibilityID: "button.settings.waveform_floor.increase",
            isDecreaseEnabled: settings.waveformFloor > EditorInterfaceSettings.minimumWaveformFloor,
            isIncreaseEnabled: settings.waveformFloor < EditorInterfaceSettings.maximumWaveformFloor
        ) {
            onChange(settings.steppingWaveformFloor(-0.05))
        } onIncrease: {
            onChange(settings.steppingWaveformFloor(0.05))
        }
    }

    private var waveformHeightRow: some View {
        steppedValueRow(
            title: uiText(AppUIStrings.settingsWaveformHeightTitle),
            detail: uiText(AppUIStrings.settingsWaveformHeightDetail),
            valueText: "\(settings.waveformHeightPercent)%",
            decreaseAccessibilityID: "button.settings.waveform_height.decrease",
            increaseAccessibilityID: "button.settings.waveform_height.increase",
            isDecreaseEnabled: settings.waveformHeightScale > EditorInterfaceSettings.minimumWaveformHeightScale,
            isIncreaseEnabled: settings.waveformHeightScale < EditorInterfaceSettings.maximumWaveformHeightScale
        ) {
            onChange(settings.steppingWaveformHeightScale(-0.1))
        } onIncrease: {
            onChange(settings.steppingWaveformHeightScale(0.1))
        }
    }

    private var waveformControlsRow: some View {
        HStack(alignment: .top, spacing: 14) {
            waveformCompactStepper(
                title: uiText(AppUIStrings.settingsWaveformFloorTitle),
                detail: uiText(AppUIStrings.settingsWaveformFloorDetail),
                valueText: "\(settings.waveformFloorPercent)%",
                decreaseAccessibilityID: "button.settings.waveform_floor.decrease",
                increaseAccessibilityID: "button.settings.waveform_floor.increase",
                isDecreaseEnabled: settings.waveformFloor > EditorInterfaceSettings.minimumWaveformFloor,
                isIncreaseEnabled: settings.waveformFloor < EditorInterfaceSettings.maximumWaveformFloor
            ) {
                onChange(settings.steppingWaveformFloor(-0.05))
            } onIncrease: {
                onChange(settings.steppingWaveformFloor(0.05))
            }

            waveformCompactStepper(
                title: uiText(AppUIStrings.settingsWaveformHeightTitle),
                detail: uiText(AppUIStrings.settingsWaveformHeightDetail),
                valueText: "\(settings.waveformHeightPercent)%",
                decreaseAccessibilityID: "button.settings.waveform_height.decrease",
                increaseAccessibilityID: "button.settings.waveform_height.increase",
                isDecreaseEnabled: settings.waveformHeightScale > EditorInterfaceSettings.minimumWaveformHeightScale,
                isIncreaseEnabled: settings.waveformHeightScale < EditorInterfaceSettings.maximumWaveformHeightScale
            ) {
                onChange(settings.steppingWaveformHeightScale(-0.1))
            } onIncrease: {
                onChange(settings.steppingWaveformHeightScale(0.1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
        .accessibilityIdentifier("row.settings.waveform_floor_height")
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
    }

    private var waveformResolutionRow: some View {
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
        .frame(maxWidth: .infinity, alignment: .leading)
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
        VStack(alignment: .leading, spacing: 9) {
            settingHeader(
                title: uiText(AppUIStrings.settingsVideoExportFormatTitle),
                detail: uiText(AppUIStrings.settingsVideoExportFormatDetail)
            )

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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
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
        .frame(maxWidth: .infinity, alignment: .leading)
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

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(temporaryStorageUsageDisplayText)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    Text(temporaryStorageFileCountText)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                }

                Spacer(minLength: 8)

                Button(action: onRefreshTemporaryWorkspaceUsage) {
                    Text(uiText(AppUIStrings.settingsTemporaryStorageRefreshTitle))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.temporary_storage.refresh")

                Button(action: onClearTemporaryWorkspace) {
                    Text(uiText(AppUIStrings.clearCacheMenuTitle))
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(editorInterfaceSettings.palette.subtleControlFill)
                        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("button.settings.temporary_storage.clear")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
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
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(editorInterfaceSettings.palette.panelBackgroundAlt)
        .overlay(RoundedRectangle(cornerRadius: 0).stroke(editorInterfaceSettings.palette.border, lineWidth: 1))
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
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Button {
                activeInfoPopup = SettingsInfoPopupContent(
                    id: title,
                    title: title,
                    detail: detail
                )
            } label: {
                Image(systemName: "questionmark.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .frame(width: 24, height: 24)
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
